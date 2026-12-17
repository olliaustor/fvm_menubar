import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_cubit.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_locator.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_repository.dart';
import 'package:fvm_menubar_core/src/settings/settings_cubit.dart';
import 'package:fvm_menubar_core/src/settings/settings_repository.dart';
import 'package:fvm_menubar_core/src/settings/startup_service.dart';
import 'package:fvm_menubar_core/src/tray/tray_controller.dart';
import 'package:fvm_menubar_core/src/ui/app.dart';
import 'package:fvm_menubar_core/src/window/settings_window_controller.dart';

/// Logs every state change of every cubit.
class AppBlocObserver extends BlocObserver {
  /// Creates an [AppBlocObserver].
  const new();

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    super.onChange(bloc, change);
    developer.log('onChange(${bloc.runtimeType})', name: 'fvm_menubar');
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    developer.log(
      'onError(${bloc.runtimeType}, $error)',
      name: 'fvm_menubar',
      stackTrace: stackTrace,
    );
    super.onError(bloc, error, stackTrace);
  }
}

/// Starts the whole app: tray icon with menu, hidden settings window, state.
///
/// Both the macOS and the Windows app call this from their `main`.
Future<void> runFvmMenubar() async {
  WidgetsFlutterBinding.ensureInitialized();
  Bloc.observer = const AppBlocObserver();
  FlutterError.onError = (details) {
    developer.log(
      details.exceptionAsString(),
      name: 'fvm_menubar',
      stackTrace: details.stack,
    );
  };

  // The app is not sandboxed, so the picker needs no entitlement checks.
  if (Platform.isMacOS) await FilePicker.skipEntitlementsChecks();

  final locator = FvmLocator();
  final settingsRepository = SettingsRepository();
  final settingsCubit = SettingsCubit(
    repository: settingsRepository,
    locator: locator,
    startup: platformStartupService(),
  );
  await settingsCubit.load();

  final fvmCubit = FvmCubit(
    FvmRepository(settingsRepository: settingsRepository, locator: locator),
  );

  // A new fvm path takes effect immediately.
  unawaited(
    settingsCubit.stream
        .map((state) => state.fvmPath)
        .distinct()
        .forEach((_) => unawaited(fvmCubit.refresh(includeReleases: true))),
  );

  final window = SettingsWindowController()..configure();
  final tray = TrayController(
    cubit: fvmCubit,
    onOpenSettings: window.show,
    onQuit: () => exit(0),
  )..start();
  // Keep a reference for the lifetime of the app.
  _keepAlive.add(tray);

  fvmCubit.start();

  runApp(
    FvmMenubarApp(
      settingsCubit: settingsCubit,
      fvmCubit: fvmCubit,
      onClose: window.hide,
    ),
  );
}

final List<Object> _keepAlive = [];
