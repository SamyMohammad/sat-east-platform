import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/questions/domain/repositories/question_editor_repository.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_editor_state.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_state.dart';

/// GRD-04: reads what a corrected key would change and regrades on request.
/// It follows [QuestionEditorState] through [sync] and never reads while the
/// question is new, loading, saving, edited or in conflict.
class QuestionRegradeCubit extends Cubit<QuestionRegradeState> {
  QuestionRegradeCubit(this._repository) : super(const RegradeHidden());
  final QuestionEditorRepository _repository;
  var _generation = 0;
  String? _id;
  int? _version;

  /// The state to show while the editor is clean; kept while it is hidden so
  /// discarding edits brings it back without a new request.
  QuestionRegradeState _held = const RegradeHidden();
  var _visible = false;
  var _settled = false;

  void sync(QuestionEditorState editor) {
    if (isClosed) return;
    final draft = editor.draft;
    final id = draft?.id;
    final version = draft?.version;
    if (id == null || version == null || editor.loading || editor.saving) {
      _reset();
      return;
    }
    if (editor.isDirty || editor.conflict) {
      _visible = false;
      if (_held is RegradeLoading) {
        // A preview still in flight is dropped; discarding asks again.
        _generation++;
        _settled = false;
      }
      _show();
      return;
    }
    _visible = true;
    if (id != _id || version != _version) {
      _id = id;
      _version = version;
      unawaited(_read());
    } else if (!_settled) {
      unawaited(_read());
    } else {
      _show();
    }
  }

  /// Reads a fresh preview; the retry after any failure.
  Future<void> refresh() async {
    if (isClosed || _id == null || state is RegradeRunning) return;
    await _read();
  }

  Future<void> regrade() async {
    final current = state;
    final id = _id;
    if (isClosed || current is! RegradeReady || id == null) return;
    final generation = ++_generation;
    _set(RegradeRunning(current.preview));
    final result = await _repository.regrade(id, current.preview.version);
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(:final value):
        _set(RegradeDone(value));
      case Failure(:final error):
        _set(
          error.code == ErrorCodes.versionConflict
              ? const RegradeFailed(RegradeFailure.changed)
              : RegradeFailed(RegradeFailure.regrade, error),
        );
    }
  }

  Future<void> _read() async {
    final id = _id;
    final version = _version;
    if (id == null || version == null) return;
    final generation = ++_generation;
    _set(const RegradeLoading());
    final result = await _repository.regradePreview(id);
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(:final value):
        if (value.version != version) {
          _set(const RegradeFailed(RegradeFailure.changed));
        } else {
          _set(
            value.attempts == 0 ? const RegradeHidden() : RegradeReady(value),
          );
        }
      case Failure(:final error):
        _set(RegradeFailed(RegradeFailure.preview, error));
    }
  }

  void _set(QuestionRegradeState next) {
    _held = next;
    _settled = next is! RegradeLoading;
    _show();
  }

  void _show() {
    final next = _visible ? _held : const RegradeHidden();
    if (next != state) emit(next);
  }

  void _reset() {
    _generation++;
    _id = null;
    _version = null;
    _held = const RegradeHidden();
    _settled = false;
    _visible = false;
    _show();
  }

  @override
  Future<void> close() {
    _generation++;
    return super.close();
  }
}
