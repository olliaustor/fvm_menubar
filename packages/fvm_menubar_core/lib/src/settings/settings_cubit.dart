import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:fvm_menubar_core/src/fvm/fvm_locator.dart';
import 'package:fvm_menubar_core/src/settings/settings_repository.dart';
import 'package:fvm_menubar_core/src/settings/startup_service.dart';

/// State of [SettingsCubit].
class SettingsState extends Equatable {
  /// Creates a [SettingsState].
  const new({
    this.loaded = false,
    this.fvmPath,
    this.defaultPath,
    this.startupSupported = false,
    this.launchAtStartup = false,
    this.startupError,
  });

  /// Whether the stored settings have been read.
  final bool loaded;

  /// The configured fvm path, or `null` for the default.
  final String? fvmPath;

  /// The fvm found at the default locations, or `null` if there is none.
  final String? defaultPath;

  /// Whether the app can be registered to start at login on this system.
  final bool startupSupported;

  /// Whether the app is registered to start at login.
  final bool launchAtStartup;

  /// Why the last attempt to change [launchAtStartup] failed, if it did.
  final String? startupError;

  /// The path that is in effect: the configured one, else the default.
  String? get effectivePath => fvmPath ?? defaultPath;

  @override
  List<Object?> get props => [
    loaded,
    fvmPath,
    defaultPath,
    startupSupported,
    launchAtStartup,
    startupError,
  ];
}

/// Reads and writes the user settings.
class SettingsCubit extends Cubit<SettingsState> {
  /// Creates a [SettingsCubit].
  new({
    required this._repository,
    required this._locator,
    this._startup = const NoStartupService(),
  }) : super(const SettingsState());

  final SettingsRepository _repository;
  final FvmLocator _locator;
  final StartupService _startup;

  /// Reads the stored settings and looks for the default fvm.
  Future<void> load() async {
    final settings = await _repository.load();
    final (supported, enabled) = await _readStartup();
    if (isClosed) return;
    emit(
      SettingsState(
        loaded: true,
        fvmPath: settings.fvmPath,
        defaultPath: _locator.findDefault(),
        startupSupported: supported,
        launchAtStartup: enabled,
      ),
    );
  }

  Future<(bool, bool)> _readStartup() async {
    try {
      if (!await _startup.isSupported()) return (false, false);
      return (true, await _startup.isEnabled());
    } on Exception {
      // No channel / no reg.exe: behave as if the feature does not exist.
      return (false, false);
    }
  }

  /// Registers or unregisters the app to start at login. The switch always
  /// shows what the system reports afterwards.
  Future<void> setLaunchAtStartup({required bool enabled}) async {
    String? error;
    try {
      await _startup.setEnabled(enabled: enabled);
    } on Exception catch (e) {
      error = e is PlatformException ? (e.message ?? '$e') : '$e';
    }
    final (_, actual) = await _readStartup();
    if (isClosed) return;
    emit(
      SettingsState(
        loaded: true,
        fvmPath: state.fvmPath,
        defaultPath: state.defaultPath,
        startupSupported: state.startupSupported,
        launchAtStartup: actual,
        startupError: error,
      ),
    );
  }

  /// Stores [path] as the fvm location. An empty path, or one equal to the
  /// default, resets the setting to "use the default".
  Future<void> save(String? path) async {
    final trimmed = path?.trim();
    final defaultPath = _locator.findDefault();
    final configured =
        trimmed == null || trimmed.isEmpty || trimmed == defaultPath
        ? null
        : trimmed;
    await _repository.save(AppSettings(fvmPath: configured));
    if (isClosed) return;
    emit(
      SettingsState(
        loaded: true,
        fvmPath: configured,
        defaultPath: defaultPath,
        startupSupported: state.startupSupported,
        launchAtStartup: state.launchAtStartup,
      ),
    );
  }
}
