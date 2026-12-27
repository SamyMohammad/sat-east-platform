import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// Where the reader is: a 1-based [page] out of [count].
typedef NotesPosition = ({int page, int count});

/// Page and zoom controls of the notes viewer. It wraps onto two lines on a
/// narrow screen, and is disabled while [position] is null (still loading).
class NotesToolbar extends StatefulWidget {
  const NotesToolbar({
    required this.position,
    required this.onGoToPage,
    required this.onPageEntered,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFitWidth,
    required this.onFitPage,
    super.key,
  });

  final NotesPosition? position;
  final ValueChanged<int> onGoToPage;

  /// The page field is done, valid or not: the pages take the keys again.
  final VoidCallback onPageEntered;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onFitWidth;
  final VoidCallback onFitPage;

  static const previousLabel = 'Previous page';
  static const nextLabel = 'Next page';
  static const zoomInLabel = 'Zoom in';
  static const zoomOutLabel = 'Zoom out';
  static const fitWidthLabel = 'Fit width';
  static const fitPageLabel = 'Fit page';
  static const pageLabel = 'Page';

  @override
  State<NotesToolbar> createState() => _NotesToolbarState();
}

class _NotesToolbarState extends State<NotesToolbar> {
  final _field = TextEditingController();
  final _focus = FocusNode(debugLabel: 'NotesPageField');

  static const double _fieldWidth = 64;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
    _showCurrent();
  }

  @override
  void didUpdateWidget(NotesToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Never overwrite what the reader is typing.
    if (widget.position != oldWidget.position && !_focus.hasFocus) {
      _showCurrent();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _field.dispose();
    super.dispose();
  }

  void _showCurrent() => _field.text = '${widget.position?.page ?? ''}';

  void _onFocusChange() {
    if (_focus.hasFocus) {
      _field.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _field.text.length,
      );
    } else {
      _showCurrent();
    }
  }

  void _submit(String text) {
    final position = widget.position;
    final page = int.tryParse(text.trim());
    if (position == null || page == null || page < 1 || page > position.count) {
      _showCurrent();
    } else {
      widget.onGoToPage(page);
    }
    widget.onPageEntered();
  }

  @override
  Widget build(BuildContext context) {
    final position = widget.position;
    final ready = position != null;
    final previous = position != null && position.page > 1
        ? () => widget.onGoToPage(position.page - 1)
        : null;
    final next = position != null && position.page < position.count
        ? () => widget.onGoToPage(position.page + 1)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s1),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.s2,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: NotesToolbar.previousLabel,
                  icon: const Icon(AppIcons.previous),
                  onPressed: previous,
                ),
                const Text(NotesToolbar.pageLabel),
                const SizedBox(width: AppSpace.s2),
                SizedBox(
                  width: _fieldWidth,
                  child: TextField(
                    controller: _field,
                    focusNode: _focus,
                    enabled: ready,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.go,
                    onSubmitted: _submit,
                    decoration: const InputDecoration(isDense: true),
                  ),
                ),
                const SizedBox(width: AppSpace.s2),
                Text('of ${position?.count ?? ''}'),
                IconButton(
                  tooltip: NotesToolbar.nextLabel,
                  icon: const Icon(AppIcons.next),
                  onPressed: next,
                ),
              ],
            ),
            IconButton(
              tooltip: NotesToolbar.zoomOutLabel,
              icon: const Icon(AppIcons.zoomOut),
              onPressed: ready ? widget.onZoomOut : null,
            ),
            IconButton(
              tooltip: NotesToolbar.zoomInLabel,
              icon: const Icon(AppIcons.zoomIn),
              onPressed: ready ? widget.onZoomIn : null,
            ),
            TextButton(
              onPressed: ready ? widget.onFitWidth : null,
              child: const Text(NotesToolbar.fitWidthLabel),
            ),
            TextButton(
              onPressed: ready ? widget.onFitPage : null,
              child: const Text(NotesToolbar.fitPageLabel),
            ),
          ],
        ),
      ),
    );
  }
}
