// SEC-12: stamp a student's name and short id into every page of a notes PDF.
// Pure: bytes in, bytes out. No network, no logging; errors carry a reason code and never the
// file name, path, student name or any library message.
import { degrees, EncryptedPDFError, PDFDocument, type PDFPage, rgb, StandardFonts } from 'npm:@cantoo/pdf-lib@2.11.1';

export type StampIdentity = {
  /** Printed only when the PDF font can draw every character; otherwise the id alone is printed. */
  name: string | null | undefined;
  /** First 6 hex digits of the user id, uppercase (the id shown on videos). */
  shortId: string;
};

export type StampFailure = 'encrypted' | 'invalid' | 'empty';

/** The file cannot be stamped. `reason` is for tests and routing only, never user-facing text. */
export class StampError extends Error {
  readonly reason: StampFailure;
  constructor(reason: StampFailure) {
    super('Notes PDF cannot be stamped.');
    this.name = 'StampError';
    this.reason = reason;
  }
}

/** Display rotation in degrees clockwise (0, 90, 180, 270) and the visible box in user space. */
export type PageGeometry = {
  box: { x: number; y: number; width: number; height: number };
  rotation: number;
};

/** Where one line of text starts, in page user space, and how it is rotated (degrees, CCW). */
export type Placement = { x: number; y: number; size: number; angle: number };

export type StampLayout = { diagonal: Placement; footer: Placement };

const DIAGONAL_DEG = 36;
const DIAGONAL_OPACITY = 0.2;
const DIAGONAL_GREY = 0.5;
const FOOTER_SIZE = 8;
const FOOTER_GREY = 0.4;
const FOOTER_INSET_X = 24;
const FOOTER_INSET_Y = 10;
/** Share of the page the diagonal text may fill. */
const FIT = 0.95;
/** Approximate text height as a share of the font size (ascender to descender). */
const TEXT_HEIGHT = 0.75;
/**
 * Below these sizes, on that page, a very long name is dropped and the id alone is printed. The
 * student chooses the name at sign-up, so without a floor an absurd one could shrink the id away.
 */
const MIN_DIAGONAL_SIZE = 8;
const MIN_FOOTER_SIZE = 5;
const SEPARATOR = '  \u00B7  ';

/** Normalises /Rotate (may be negative, above 360 or not a multiple of 90) to 0, 90, 180 or 270. */
export function normalizeRotation(angle: number): number {
  if (!Number.isFinite(angle) || angle % 90 !== 0) return 0;
  return ((angle % 360) + 360) % 360;
}

/** Maps a point in the displayed page (origin bottom-left, after /Rotate) to page user space. */
function toUser(g: PageGeometry, dx: number, dy: number): { x: number; y: number } {
  const { x, y, width: w, height: h } = g.box;
  switch (g.rotation) {
    case 90: return { x: x + w - dy, y: y + dx };
    case 180: return { x: x + w - dx, y: y + h - dy };
    case 270: return { x: x + dy, y: y + h - dx };
    default: return { x: x + dx, y: y + dy };
  }
}

/**
 * Places the diagonal line (centred, 36 degrees as displayed) and the footer line (24 and 10 from
 * the displayed bottom-left corner) so both are upright as the page is displayed, whatever its
 * /Rotate and crop box. `diagonalWidthAt1` and `footerWidthAt1` are the text widths at size 1.
 * The sizes are shrunk so the text fits inside the displayed page.
 */
export function layoutStamp(
  g: PageGeometry,
  diagonalWidthAt1: number,
  footerWidthAt1: number,
): StampLayout {
  const quarter = g.rotation === 90 || g.rotation === 270;
  const dw = quarter ? g.box.height : g.box.width;
  const dh = quarter ? g.box.width : g.box.height;
  const phi = (DIAGONAL_DEG * Math.PI) / 180;
  const cos = Math.cos(phi);
  const sin = Math.sin(phi);

  // Largest size whose rotated text box (width w, height TEXT_HEIGHT) fits inside the page.
  const fitW = (FIT * dw) / (diagonalWidthAt1 * cos + TEXT_HEIGHT * sin);
  const fitH = (FIT * dh) / (diagonalWidthAt1 * sin + TEXT_HEIGHT * cos);
  const diagSize = Math.min(dw / 16, fitW, fitH);
  const w = diagonalWidthAt1 * diagSize;
  // Centre the text's visual middle (about a third of the size above the baseline) on the page centre.
  const lift = 0.35 * diagSize;
  const start = toUser(
    g,
    dw / 2 - (w / 2) * cos + lift * sin,
    dh / 2 - (w / 2) * sin - lift * cos,
  );

  const footSize = Math.min(FOOTER_SIZE, (dw - 2 * FOOTER_INSET_X) / footerWidthAt1);
  const foot = toUser(g, FOOTER_INSET_X, FOOTER_INSET_Y);
  return {
    diagonal: { x: start.x, y: start.y, size: diagSize, angle: DIAGONAL_DEG + g.rotation },
    footer: { x: foot.x, y: foot.y, size: footSize, angle: g.rotation },
  };
}

/** Trim, collapse whitespace and compose accents (e + U+0301 -> e with acute); empty -> null. */
export function cleanName(name: string | null | undefined): string | null {
  if (typeof name !== 'string') return null;
  const clean = name.normalize('NFC').replace(/\s+/g, ' ').trim();
  return clean === '' ? null : clean;
}

/** The visible area: crop box clipped to the media box; the media box when that is empty. */
function visibleBox(page: PDFPage): PageGeometry['box'] {
  const media = page.getMediaBox();
  const crop = page.getCropBox();
  const x1 = Math.max(media.x, crop.x);
  const y1 = Math.max(media.y, crop.y);
  const x2 = Math.min(media.x + media.width, crop.x + crop.width);
  const y2 = Math.min(media.y + media.height, crop.y + crop.height);
  return x2 > x1 && y2 > y1 ? { x: x1, y: y1, width: x2 - x1, height: y2 - y1 } : media;
}

export async function stampPdf(bytes: Uint8Array, identity: StampIdentity): Promise<Uint8Array> {
  if (!/^[0-9A-Fa-f]{6}$/.test(identity.shortId)) throw new StampError('invalid');
  try {
    // No ignoreEncryption: an encrypted file is refused, not stamped over unreadable content.
    // No forIncrementalUpdate: that mode keeps the clean original at the start of the file.
    // updateMetadata false: the file's own producer and dates stay as they were.
    const doc = await PDFDocument.load(bytes, { updateMetadata: false });
    const pages = doc.getPages();
    if (pages.length === 0) throw new StampError('empty');

    const font = await doc.embedFont(StandardFonts.Helvetica);
    // The library silently swaps characters the font cannot draw, so check the set explicitly.
    const drawable = new Set<number>(font.getCharacterSet());
    const name = cleanName(identity.name);
    const nameOk = name !== null && Array.from(name).every((ch) => drawable.has(ch.codePointAt(0)!));

    const geometry = pages.map((page): PageGeometry => {
      const box = visibleBox(page);
      if (!(box.width > 0 && box.height > 0)) throw new StampError('invalid');
      return { box, rotation: normalizeRotation(page.getRotation().angle) };
    });

    // Per page: the name when it fits at a readable size, else the short id alone. A short page
    // can lose the name while a large page keeps it.
    const id = identity.shortId.toUpperCase();
    const full = nameOk ? `${name}${SEPARATOR}${id}` : null;
    const plans = geometry.map((g) => {
      const place = (label: string) =>
        layoutStamp(g, font.widthOfTextAtSize(label, 1), font.widthOfTextAtSize(`Licensed to ${label}`, 1));
      if (full !== null) {
        const withName = place(full);
        if (withName.diagonal.size >= MIN_DIAGONAL_SIZE && withName.footer.size >= MIN_FOOTER_SIZE) {
          return { label: full, ...withName };
        }
      }
      return { label: id, ...place(id) };
    });

    // The library wraps a page's existing content in q ... Q before the first draw, so a page that
    // leaves its graphics state modified still gets the stamp where the placement says.
    pages.forEach((page, i) => {
      const { label, diagonal, footer } = plans[i];
      page.drawText(label, {
        x: diagonal.x,
        y: diagonal.y,
        size: diagonal.size,
        font,
        color: rgb(DIAGONAL_GREY, DIAGONAL_GREY, DIAGONAL_GREY),
        opacity: DIAGONAL_OPACITY,
        rotate: degrees(diagonal.angle),
      });
      page.drawText(`Licensed to ${label}`, {
        x: footer.x,
        y: footer.y,
        size: footer.size,
        font,
        color: rgb(FOOTER_GREY, FOOTER_GREY, FOOTER_GREY),
        rotate: degrees(footer.angle),
      });
    });

    return await doc.save({ addDefaultPage: false });
  } catch (error) {
    if (error instanceof StampError) throw error;
    // The library's messages can quote file content; map to a reason and drop the text.
    throw new StampError(error instanceof EncryptedPDFError ? 'encrypted' : 'invalid');
  }
}
