import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/notes/domain/repositories/notes_repository.dart';
import 'package:sat_east_client/features/notes/presentation/cubit/notes_viewer_state.dart';

class NotesViewerCubit extends Cubit<NotesViewerState> {
  NotesViewerCubit(this._repository) : super(const NotesViewerLoading());
  final NotesRepository _repository;
  final Set<String> _marked = {};
  String? _assetId;
  int _generation = 0;
  bool _loading = false;

  Future<void> load(String assetId) async {
    if (isClosed) return;
    if (_assetId == assetId && (_loading || state is NotesViewerReady)) return;
    _assetId = assetId;
    _loading = true;
    final generation = ++_generation;
    emit(const NotesViewerLoading());
    final result = await _repository.download(assetId);
    if (isClosed || generation != _generation) return;
    _loading = false;
    switch (result) {
      case Failure(:final error):
        emit(NotesViewerFailed(error));
      case Success(:final value):
        emit(NotesViewerReady(bytes: value));
        if (!_marked.add(assetId)) return;
        return _markOpened(assetId, generation);
    }
  }

  Future<void> _markOpened(String assetId, int generation) async {
    final marked = await _repository.markOpened(assetId);
    if (isClosed || generation != _generation) return;
    final current = state;
    if (marked case Failure(:final error) when current is NotesViewerReady) {
      emit(NotesViewerReady(bytes: current.bytes, markError: error));
    }
  }

  @override
  Future<void> close() {
    if (!isClosed) {
      ++_generation;
      _marked.clear();
      _assetId = null;
      emit(const NotesViewerLoading());
    }
    return super.close();
  }
}
