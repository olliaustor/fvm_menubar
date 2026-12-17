import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_client.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_repository.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_state.dart';

/// Holds what fvm reports and runs the operations the menu offers.
class FvmCubit extends Cubit<FvmState> {
  /// Creates an [FvmCubit].
  new(
    this._repository, {
    this.releaseRefreshInterval = const Duration(hours: 6),
  }) : super(const FvmState());

  final FvmRepository _repository;

  /// How often the list of downloadable releases is fetched again.
  final Duration releaseRefreshInterval;

  Timer? _timer;
  bool _refreshing = false;
  bool _refreshAgain = false;
  bool _refreshAgainWithReleases = false;

  /// Loads everything once and then refreshes the release list periodically.
  void start() {
    _timer?.cancel();
    unawaited(refresh(includeReleases: true));
    _timer = Timer.periodic(
      releaseRefreshInterval,
      (_) => unawaited(refresh(includeReleases: true)),
    );
  }

  /// Queries fvm again. Calls that arrive while a query is running are merged
  /// into one follow-up query.
  Future<void> refresh({bool includeReleases = false}) async {
    if (_refreshing) {
      _refreshAgain = true;
      _refreshAgainWithReleases = _refreshAgainWithReleases || includeReleases;
      return;
    }
    _refreshing = true;
    try {
      final snapshot = await _repository.load(
        includeReleases: includeReleases || state.releases.isEmpty,
      );
      if (isClosed) return;
      emit(
        state.copyWith(
          status: FvmStatus.ready,
          installed: snapshot.installed,
          releases: snapshot.releases,
          globalName: snapshot.globalName,
          clearGlobalName: snapshot.globalName == null,
          executablePath: snapshot.executablePath,
          fvmVersion: snapshot.fvmVersion,
        ),
      );
    } on FvmNotFoundException {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: FvmStatus.missing,
          installed: const [],
          clearGlobalName: true,
          clearExecutablePath: true,
          clearFvmVersion: true,
          clearActivity: true,
          clearError: true,
        ),
      );
    } on FvmException catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(status: FvmStatus.failed, errorMessage: error.message),
      );
    } finally {
      _refreshing = false;
    }
    if (_refreshAgain && !isClosed) {
      final withReleases = _refreshAgainWithReleases;
      _refreshAgain = false;
      _refreshAgainWithReleases = false;
      await refresh(includeReleases: withReleases);
    }
  }

  /// `fvm install <version>`, then refreshes.
  Future<void> install(String version) {
    return _perform(
      FvmActivity(FvmActivityType.installing, version),
      () => _repository.install(version),
    );
  }

  /// `fvm global <name>`, then refreshes.
  Future<void> setGlobal(String name) {
    return _perform(
      FvmActivity(FvmActivityType.switching, name),
      () => _repository.setGlobal(name),
    );
  }

  Future<void> _perform(
    FvmActivity activity,
    Future<void> Function() action,
  ) async {
    if (state.isBusy || state.status == FvmStatus.missing) return;
    emit(state.copyWith(activity: activity, clearError: true));
    String? error;
    try {
      await action();
    } on FvmNotFoundException catch (exception) {
      error = exception.toString();
    } on FvmException catch (exception) {
      error = exception.message;
    }
    await refresh();
    if (isClosed) return;
    emit(
      state.copyWith(
        clearActivity: true,
        errorMessage: error,
        clearError: error == null,
      ),
    );
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
