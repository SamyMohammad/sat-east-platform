// deno test -A supabase/functions/notes/
// Every PDF here is generated in the test; none is stored in the repo.
import { assert, assertEquals, assertNotEquals, assertRejects } from 'jsr:@std/assert@1.0.19';
import {
  decodePDFRawStream,
  degrees,
  PDFArray,
  PDFDocument,
  PDFName,
  type PDFPage,
  type PDFRawStream,
  StandardFonts,
} from 'npm:@cantoo/pdf-lib@2.11.1';
import {
  cleanName,
  layoutStamp,
  normalizeRotation,
  type PageGeometry,
  stampPdf,
  StampError,
} from './stamp.ts';

type PageSpec = { size?: [number, number]; rotate?: number; crop?: [number, number, number, number]; raw?: string };

async function makePdf(pages: PageSpec[], opts: { producer?: string } = {}): Promise<Uint8Array> {
  const doc = await PDFDocument.create();
  if (opts.producer) doc.setProducer(opts.producer);
  const font = await doc.embedFont(StandardFonts.Helvetica);
  pages.forEach((spec, i) => {
    const page = doc.addPage(spec.size ?? [612, 792]);
    if (spec.rotate) page.setRotation(degrees(spec.rotate));
    if (spec.crop) page.setCropBox(...spec.crop);
    if (spec.raw !== undefined) {
      // A single raw content stream, as an exporter writes it (no q/Q around it).
      page.node.set(PDFName.of('Contents'), doc.context.register(doc.context.stream(spec.raw)));
    } else {
      page.drawText(`Original page ${i + 1}`, { x: 72, y: 700, size: 18, font });
    }
  });
  return await doc.save();
}

const latin1 = new TextDecoder('latin1');

function contentOf(doc: PDFDocument, page: PDFPage): string {
  const contents = page.node.Contents();
  const streams = contents instanceof PDFArray
    ? contents.asArray().map((ref) => doc.context.lookup(ref))
    : [contents];
  return streams.map((s) => latin1.decode(decodePDFRawStream(s as PDFRawStream).decode())).join('\n');
}

/** WinAnsi hex of a string the way the library writes it into a Tj operand (Latin-1 range only). */
function hexOf(text: string): string {
  return Array.from(text).map((ch) => ch.codePointAt(0)!.toString(16).toUpperCase().padStart(2, '0')).join('');
}

/** Product of two PDF matrices [a b c d e f]. */
function mul(m: number[], n: number[]): number[] {
  return [
    m[0] * n[0] + m[1] * n[2], m[0] * n[1] + m[1] * n[3],
    m[2] * n[0] + m[3] * n[2], m[2] * n[1] + m[3] * n[3],
    m[4] * n[0] + m[5] * n[2] + n[4], m[4] * n[1] + m[5] * n[3] + n[5],
  ];
}

/** Graphics-state CTM at the first BT, following q, Q and cm only. */
function ctmAtFirstText(content: string): number[] {
  let ctm = [1, 0, 0, 1, 0, 0];
  const stack: number[][] = [];
  const nums: number[] = [];
  for (const tok of content.split(/\s+/)) {
    if (tok === '') continue;
    if (/^-?\d*\.?\d+(e-?\d+)?$/i.test(tok)) { nums.push(Number(tok)); continue; }
    if (tok === 'q') stack.push(ctm);
    else if (tok === 'Q') ctm = stack.pop() ?? ctm;
    else if (tok === 'cm') ctm = mul(nums.slice(-6), ctm);
    else if (tok === 'BT') return ctm;
    nums.length = 0;
  }
  throw new Error('no text found');
}

const ID = 'A1B2C3';
const NAME = 'Omar Hassan';

Deno.test('SEC-12 stamp: every page carries the diagonal line and the footer', async () => {
  const src = await makePdf([{}, { size: [400, 600] }, { size: [842, 595] }]);
  const out = await PDFDocument.load(await stampPdf(src, { name: NAME, shortId: ID }));
  assertEquals(out.getPageCount(), 3);
  for (const page of out.getPages()) {
    const content = contentOf(out, page);
    assert(content.includes(hexOf(`${NAME}  \u00B7  ${ID}`)), 'diagonal text missing');
    assert(content.includes(hexOf(`Licensed to ${NAME}  \u00B7  ${ID}`)), 'footer text missing');
  }
});

Deno.test('SEC-12 stamp: the output is a full rewrite and never starts with the original bytes', async () => {
  const src = await makePdf([{}, {}]);
  const out = await stampPdf(src, { name: NAME, shortId: ID });
  assertNotEquals(out.length, src.length);
  assert(!src.every((b, i) => out[i] === b), 'output starts with the original');
  // The original page text is still drawn under the stamp, but the original file is not embedded.
  assertEquals(latin1.decode(out).includes('%%EOF\n%'), false);
  assertEquals(latin1.decode(out).split('%%EOF').length - 1, 1, 'a single trailer: no incremental section');
});

Deno.test('SEC-12 stamp: a page whose content leaves a scaled, shifted CTM still gets an unscaled stamp', async () => {
  const src = await makePdf([{ raw: '2 0 0 2 300 300 cm\n0 0 100 100 re f' }, { raw: '0.5 0 0 0.5 10 10 cm\n1 0 0 1 20 20 cm' }]);
  const out = await PDFDocument.load(await stampPdf(src, { name: NAME, shortId: ID }));
  for (const page of out.getPages()) {
    assertEquals(ctmAtFirstText(contentOf(out, page)).map((n) => Math.round(n * 1000) / 1000), [1, 0, 0, 1, 0, 0]);
  }
});

Deno.test('SEC-12 stamp: a page with an array of content streams is stamped too', async () => {
  const doc = await PDFDocument.create();
  const page = doc.addPage([300, 300]);
  const a = doc.context.register(doc.context.stream('3 0 0 3 5 5 cm'));
  const b = doc.context.register(doc.context.stream('0 0 10 10 re f'));
  page.node.set(PDFName.of('Contents'), doc.context.obj([a, b]));
  const out = await PDFDocument.load(await stampPdf(await doc.save(), { name: NAME, shortId: ID }));
  assertEquals(ctmAtFirstText(contentOf(out, out.getPage(0))).map((n) => Math.round(n * 1000) / 1000), [1, 0, 0, 1, 0, 0]);
});

Deno.test('SEC-12 stamp: a page with no content at all is stamped', async () => {
  const doc = await PDFDocument.create();
  doc.addPage([300, 300]);
  const out = await PDFDocument.load(await stampPdf(await doc.save(), { name: NAME, shortId: ID }));
  assert(contentOf(out, out.getPage(0)).includes(hexOf(`Licensed to ${NAME}  \u00B7  ${ID}`)));
});

// Placement ------------------------------------------------------------------------------------

/** Independent forward map: page user space -> displayed page (origin bottom-left, after /Rotate). */
function toDisplay(g: PageGeometry, ux: number, uy: number): [number, number] {
  const u = ux - g.box.x;
  const v = uy - g.box.y;
  const { width: w, height: h } = g.box;
  switch (g.rotation) {
    case 90: return [v, w - u];
    case 180: return [w - u, h - v];
    case 270: return [h - v, u];
    default: return [u, v];
  }
}

const near = (a: number, b: number, eps = 1e-6) => assert(Math.abs(a - b) <= eps, `${a} is not within ${eps} of ${b}`);

for (const rotation of [0, 90, 180, 270]) {
  for (const box of [{ x: 0, y: 0, width: 612, height: 792 }, { x: 36, y: -20, width: 500, height: 300 }]) {
    Deno.test(`SEC-12 stamp: layout is upright and placed as displayed (rotate ${rotation}, box ${box.x},${box.y})`, () => {
      const g: PageGeometry = { box, rotation };
      const diagW1 = 14;
      const footW1 = 17;
      const l = layoutStamp(g, diagW1, footW1);
      const quarter = rotation === 90 || rotation === 270;
      const dw = quarter ? box.height : box.width;
      const dh = quarter ? box.width : box.height;

      // Footer: 24 right and 10 up from the displayed bottom-left corner, upright.
      const [fx, fy] = toDisplay(g, l.footer.x, l.footer.y);
      near(fx, 24);
      near(fy, 10);
      near((l.footer.angle - rotation + 360) % 360, 0);
      near(l.footer.size, Math.min(8, (dw - 48) / footW1));

      // Diagonal: 36 degrees as displayed, centred, and inside the page.
      near((l.diagonal.angle - rotation + 360) % 360, 36);
      const [sx, sy] = toDisplay(g, l.diagonal.x, l.diagonal.y);
      const w = diagW1 * l.diagonal.size;
      const phi = (36 * Math.PI) / 180;
      const [ex, ey] = [sx + w * Math.cos(phi), sy + w * Math.sin(phi)];
      near((sx + ex) / 2, dw / 2, 0.4 * l.diagonal.size);
      near((sy + ey) / 2, dh / 2, 0.4 * l.diagonal.size);
      for (const [px, py] of [[sx, sy], [ex, ey]]) {
        assert(px > 0 && px < dw && py > 0 && py < dh, 'diagonal leaves the page');
      }
      assert(l.diagonal.size <= dw / 16 + 1e-9);
    });
  }
}

Deno.test('SEC-12 stamp: a long name shrinks the diagonal text until it fits the page', () => {
  const g: PageGeometry = { box: { x: 0, y: 0, width: 612, height: 792 }, rotation: 0 };
  const short = layoutStamp(g, 12, 15);
  const long = layoutStamp(g, 120, 130);
  assert(long.diagonal.size < short.diagonal.size);
  assert(long.footer.size < 8);
  const [sx, sy] = [long.diagonal.x, long.diagonal.y];
  const w = 120 * long.diagonal.size;
  const phi = (36 * Math.PI) / 180;
  assert(sx > 0 && sy > 0 && sx + w * Math.cos(phi) < 612 && sy + w * Math.sin(phi) < 792);
});

Deno.test('SEC-12 stamp: rotated and cropped pages carry the stamp in the output', async () => {
  const src = await makePdf([
    { rotate: 0 }, { rotate: 90 }, { rotate: 180 }, { rotate: 270 },
    { crop: [50, 80, 300, 400] }, { rotate: -90 }, { rotate: 450 },
  ]);
  const out = await PDFDocument.load(await stampPdf(src, { name: NAME, shortId: ID }));
  assertEquals(out.getPageCount(), 7);
  for (const page of out.getPages()) {
    assert(contentOf(out, page).includes(hexOf(`Licensed to ${NAME}  \u00B7  ${ID}`)));
  }
});

Deno.test('SEC-12 stamp: rotation values are normalised', () => {
  assertEquals([0, 90, 180, 270, 360, 450, -90, -270, 45, NaN].map(normalizeRotation), [0, 90, 180, 270, 0, 90, 270, 90, 0, 0]);
});

// Names ----------------------------------------------------------------------------------------

/** Content of every page after stamping a fixture with these pages and this name. */
async function contentWith(pages: PageSpec[], name: string): Promise<string[]> {
  const out = await PDFDocument.load(await stampPdf(await makePdf(pages), { name, shortId: ID }));
  return out.getPages().map((page) => contentOf(out, page));
}

async function footerOf(name: string | null | undefined): Promise<string> {
  const src = await makePdf([{}]);
  const out = await PDFDocument.load(await stampPdf(src, { name, shortId: ID }));
  return contentOf(out, out.getPage(0));
}

Deno.test('SEC-12 stamp: an Arabic or mixed name falls back to the short id alone', async () => {
  for (const name of ['\u0639\u0645\u0631 \u062D\u0633\u0646', 'Omar \u0639\u0645\u0631', 'Omar \u{1F600}', 'Omar\u0000Hassan', '\u6797 Lin']) {
    const content = await footerOf(name);
    assert(content.includes(hexOf(`Licensed to ${ID}`)), `id-only footer missing for ${hexOf(name.slice(0, 3))}`);
    assertEquals(content.includes(hexOf('Omar')), false, 'the name must not be printed');
  }
});

Deno.test('SEC-12 stamp: null, empty and blank names print the id alone', async () => {
  for (const name of [null, undefined, '', '   \t\n']) {
    assert((await footerOf(name)).includes(hexOf(`Licensed to ${ID}`)));
  }
});

Deno.test('SEC-12 stamp: accented Latin names are printed (WinAnsi)', async () => {
  const content = await footerOf('Jos\u00E9 N\u00FA\u00F1ez');
  assert(content.includes(hexOf(`Licensed to Jos\u00E9 N\u00FA\u00F1ez  \u00B7  ${ID}`)));
});

Deno.test('SEC-12 stamp: a decomposed accent (e + combining acute) is composed and printed', async () => {
  const content = await footerOf('Jose\u0301 Nu\u0301n\u0303ez');
  assert(content.includes(hexOf(`Licensed to Jos\u00E9 N\u00FA\u00F1ez  \u00B7  ${ID}`)));
  assertEquals(cleanName('e\u0301'), '\u00E9');
});

Deno.test('SEC-12 stamp: the name is trimmed and its whitespace collapsed', async () => {
  const content = await footerOf('  Omar \t  Hassan \n');
  assert(content.includes(hexOf(`Licensed to ${NAME}  \u00B7  ${ID}`)));
  assertEquals(cleanName('  a   b  '), 'a b');
  assertEquals(cleanName('   '), null);
});

Deno.test('SEC-12 stamp: a 120+ character name is shrunk to fit and printed on a letter page', async () => {
  const long = 'Abcdefghij '.repeat(12).trim();
  assert(long.length > 120);
  const content = await contentWith([{}], long);
  assert(content[0].includes(hexOf(`${long}  \u00B7  ${ID}`)), 'the long name must still be printed');
  // The last two Tf sizes are ours (the fixture page text comes first): diagonal, then footer.
  const sizes = [...content[0].matchAll(/\/\S+\s+([\d.]+)\s+Tf/g)].map((m) => Number(m[1])).slice(-2);
  assert(sizes[0] >= 8 && sizes[0] < 612 / 16, `diagonal size ${sizes[0]}`);
  assert(sizes[1] >= 5 && sizes[1] <= 8, `footer size ${sizes[1]}`);
});

Deno.test('SEC-12 stamp: the name is dropped per page, only where it would be unreadably small', async () => {
  const long = 'Abcdefghij '.repeat(12).trim();
  const [letter, tiny] = await contentWith([{}, { size: [200, 300] }], long);
  assert(letter.includes(hexOf(`Licensed to ${long}`)), 'the letter page keeps the name');
  assert(tiny.includes(hexOf(`Licensed to ${ID}`)) && !tiny.includes(hexOf('Abcdefghij')), 'the tiny page shows the id alone');
});

Deno.test('SEC-12 stamp: a bad short id is refused', async () => {
  const src = await makePdf([{}]);
  for (const shortId of ['', 'A1B2C', 'A1B2C3D', 'G1B2C3', '../../x']) {
    const err = await assertRejects(() => stampPdf(src, { name: NAME, shortId }), StampError);
    assertEquals(err.reason, 'invalid');
  }
});

// Bad input ------------------------------------------------------------------------------------

Deno.test('SEC-12 stamp: an encrypted file is rejected, not loaded with ignoreEncryption', async () => {
  const doc = await PDFDocument.create();
  doc.addPage([300, 300]);
  doc.encrypt({ userPassword: 'secret-user', ownerPassword: 'secret-owner', permissions: {} });
  const err = await assertRejects(async () => await stampPdf(await doc.save(), { name: NAME, shortId: ID }), StampError);
  assertEquals(err.reason, 'encrypted');
});

Deno.test('SEC-12 stamp: damaged, empty and non-PDF bytes are rejected without leaking the content', async () => {
  const good = await makePdf([{}]);
  const cases = [new Uint8Array(0), new TextEncoder().encode('not a pdf at all, my-private-file-name.pdf'), good.slice(0, 40)];
  for (const bytes of cases) {
    const err = await assertRejects(() => stampPdf(bytes, { name: NAME, shortId: ID }), StampError);
    assert(['invalid', 'empty'].includes(err.reason));
    assertEquals(err.message, 'Notes PDF cannot be stamped.');
  }
});

Deno.test('SEC-12 stamp: a PDF with zero pages is an error', async () => {
  const doc = await PDFDocument.create();
  // addDefaultPage false: the library would otherwise add a blank page on save.
  const err = await assertRejects(async () => await stampPdf(await doc.save({ addDefaultPage: false }), { name: NAME, shortId: ID }), StampError);
  assertEquals(err.reason, 'empty');
});

Deno.test('SEC-12 stamp: the file\'s own metadata is left alone', async () => {
  const src = await makePdf([{}], { producer: 'fixture-producer' });
  const out = await PDFDocument.load(await stampPdf(src, { name: NAME, shortId: ID }), { updateMetadata: false });
  assertEquals(out.getProducer(), 'fixture-producer');
});
