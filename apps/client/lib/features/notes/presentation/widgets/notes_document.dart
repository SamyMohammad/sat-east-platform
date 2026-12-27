import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/notes/presentation/widgets/notes_geometry.dart';
import 'package:sat_east_client/features/notes/presentation/widgets/notes_toolbar.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';

typedef NotesDocumentBuilder =
    Widget Function(BuildContext context, Uint8List bytes);

/// Space around and between pages.
const double _pageMargin = AppSpace.s4;

/// The toolbar over the PDF viewer (LRN-02). Nothing here can select, copy,
/// print or save the file.
class NotesDocument extends StatefulWidget {
  const NotesDocument({
    required this.bytes,
    required this.sourceName,
    super.key,
  });

  final Uint8List bytes;
  final String sourceName;

  @override
  State<NotesDocument> createState() => _NotesDocumentState();
}

class _NotesDocumentState extends State<NotesDocument> {
  final _controller = PdfViewerController();
  final _viewerFocus = FocusNode(debugLabel: 'NotesViewer');
  final _position = ValueNotifier<NotesPosition?>(null);

  static const _moveDuration = Duration(milliseconds: 200);
  static const _keyDuration = Duration(milliseconds: 100);

  @override
  void dispose() {
    _viewerFocus.dispose();
    _position.dispose();
    super.dispose();
  }

  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    if (!mounted) return;
    _position.value = (
      page: controller.pageNumber ?? 1,
      count: document.pages.length,
    );
    _viewerFocus.requestFocus();
  }

  void _onPageChanged(int? page) {
    final current = _position.value;
    if (!mounted || page == null || current == null) return;
    _position.value = (page: page, count: current.count);
  }

  /// Keeps the current zoom: the package's own page jump would shrink a
  /// zoomed page back to fit.
  void _goToPage(int page) {
    if (!_controller.isReady) return;
    final rect = _controller.layout.pageLayouts[page - 1];
    unawaited(
      _controller.goToPosition(
        documentOffset: Offset(
          _controller.visibleRect.left,
          rect.top - _pageMargin,
        ),
        duration: _moveDuration,
      ),
    );
  }

  void _zoom({required bool zoomIn}) {
    if (!_controller.isReady) return;
    unawaited(
      _controller.setZoom(
        _controller.centerPosition,
        notesSteppedZoom(
          current: _controller.currentZoom,
          zoomIn: zoomIn,
          min: _controller.minScale,
          max: _controller.maxScale,
        ),
      ),
    );
  }

  Rect? get _currentPageRect {
    if (!_controller.isReady) return null;
    final page = _controller.pageNumber ?? 1;
    return _controller.layout.pageLayouts[page - 1];
  }

  void _fitWidth() {
    final rect = _currentPageRect;
    if (rect == null) return;
    final view = _controller.viewSize;
    final zoom = notesFitWidthZoom(
      viewWidth: view.width,
      pageWidth: rect.width,
      margin: _pageMargin,
    );
    // Centred so the top of the current page is at the top of the view.
    unawaited(
      _controller.setZoom(
        Offset(rect.center.dx, rect.top - _pageMargin + view.height / 2 / zoom),
        zoom,
      ),
    );
  }

  void _fitPage() {
    final rect = _currentPageRect;
    if (rect == null) return;
    final view = _controller.viewSize;
    unawaited(
      _controller.setZoom(
        rect.center,
        notesFitPageZoom(
          viewWidth: view.width,
          viewHeight: view.height,
          pageWidth: rect.width,
          pageHeight: rect.height,
          margin: _pageMargin,
        ),
      ),
    );
  }

  /// Runs before the package's own keys; null leaves the key to it.
  bool? _onKey(
    PdfViewerKeyHandlerParams params,
    LogicalKeyboardKey key,
    bool isRealKeyPress,
  ) {
    final keyboard = HardwareKeyboard.instance;
    if (notesBlocksKey(
      key,
      command: keyboard.isControlPressed || keyboard.isMetaPressed,
    )) {
      return true;
    }
    final direction = notesPageKeyDirection(
      key,
      shift: keyboard.isShiftPressed,
    );
    if (direction == null) return null;
    if (_controller.isReady) {
      final step = notesScrollStep(_controller.visibleRect.height);
      unawaited(
        _controller.goTo(
          _controller.value.clone()
            ..translateByDouble(0, -direction * step, 0, 1),
          duration: _keyDuration,
        ),
      );
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final document = Column(
      children: [
        ValueListenableBuilder<NotesPosition?>(
          valueListenable: _position,
          builder: (context, position, _) => NotesToolbar(
            position: position,
            onGoToPage: _goToPage,
            onPageEntered: _viewerFocus.requestFocus,
            onZoomIn: () => _zoom(zoomIn: true),
            onZoomOut: () => _zoom(zoomIn: false),
            onFitWidth: _fitWidth,
            onFitPage: _fitPage,
          ),
        ),
        Expanded(
          child: buildNotesDocument(
            context,
            widget.bytes,
            sourceName: widget.sourceName,
            controller: _controller,
            focusNode: _viewerFocus,
            onViewerReady: _onViewerReady,
            onPageChanged: _onPageChanged,
            onKey: _onKey,
          ),
        ),
      ],
    );
    final secure = SecureScreenScope.maybeOf(context);
    if (secure == null) return document;
    // Focus asked for under the cover is dropped (SEC-13): ask again once the
    // pages show, after ProtectedContent has picked its own first target.
    return BlocListener<SecureScreenCubit, SecureScreenState>(
      bloc: secure,
      listenWhen: (previous, next) =>
          previous.contentBlocked && !next.contentBlocked,
      listener: (_, _) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _viewerFocus.requestFocus();
      }),
      child: document,
    );
  }
}

/// -1 up, 1 down, null when [key] does not move by a screen.
int? notesPageKeyDirection(LogicalKeyboardKey key, {required bool shift}) {
  if (key == LogicalKeyboardKey.pageDown) return 1;
  if (key == LogicalKeyboardKey.pageUp) return -1;
  if (key == LogicalKeyboardKey.space) return shift ? -1 : 1;
  return null;
}

/// Select all and copy are swallowed: the notes are not copyable.
bool notesBlocksKey(LogicalKeyboardKey key, {required bool command}) =>
    command &&
    (key == LogicalKeyboardKey.keyA || key == LogicalKeyboardKey.keyC);

/// The opening zoom: fit width, capped on wide windows.
double notesInitialZoom(
  PdfDocument document,
  PdfViewerController controller,
  double fitZoom,
  double coverZoom,
) => notesOpeningZoom(
  viewWidth: controller.viewSize.width,
  pageWidth: controller.layout.pageLayouts.first.width,
  margin: _pageMargin,
);

/// The student's identity is stamped into the PDF by the server (SEC-12), so
/// nothing is drawn over the pages here except the page number.
Widget buildNotesDocument(
  BuildContext context,
  Uint8List bytes, {
  required String sourceName,
  PdfViewerController? controller,
  FocusNode? focusNode,
  PdfViewerReadyCallback? onViewerReady,
  PdfPageChangedCallback? onPageChanged,
  PdfViewerOnKeyCallback? onKey,
}) => PdfViewer.data(
  bytes,
  sourceName: sourceName,
  controller: controller,
  params: PdfViewerParams(
    margin: _pageMargin,
    // A top-level function keeps the provider equal across rebuilds.
    sizeDelegateProvider: const PdfViewerSizeDelegateProviderLegacy(
      calculateInitialZoom: notesInitialZoom,
    ),
    // The package default moves a fifth of a wheel notch.
    scrollByMouseWheel: 1,
    keyHandlerParams: PdfViewerKeyHandlerParams(
      autofocus: true,
      focusNode: focusNode,
    ),
    onViewerReady: onViewerReady,
    onPageChanged: onPageChanged,
    onKey: onKey,
    backgroundColor: context.appColors.background,
    pageDropShadow: null,
    pagePaintCallbacks: [
      (canvas, rect, page) {
        final frame = RRect.fromRectAndRadius(
          rect,
          const Radius.circular(AppRadius.card),
        );
        final corners = Path.combine(
          PathOperation.difference,
          Path()..addRect(rect),
          Path()..addRRect(frame),
        );
        canvas
          ..drawPath(corners, Paint()..color = context.appColors.background)
          ..drawRRect(
            frame,
            Paint()
              ..color = context.appColors.line
              ..style = PaintingStyle.stroke
              ..strokeWidth = AppStroke.thin,
          );
      },
    ],
    loadingBannerBuilder: (context, downloaded, total) => const Padding(
      padding: EdgeInsets.all(AppSpace.s4),
      child: AppSkeleton(),
    ),
    textSelectionParams: const PdfTextSelectionParams(enabled: false),
    pageOverlaysBuilder: (context, pageRect, page) => [
      Positioned(
        right: AppSpace.s3,
        bottom: AppSpace.s3,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.appColors.surface,
              border: Border.all(color: context.appColors.line),
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s3,
                vertical: AppSpace.s1,
              ),
              child: Text(
                '${page.pageNumber}',
                style: AppType.count.copyWith(color: context.appColors.ink),
              ),
            ),
          ),
        ),
      ),
    ],
    errorBannerBuilder: (context, error, stackTrace, ref) =>
        const Center(child: Text("Couldn't load this page.")),
  ),
);
