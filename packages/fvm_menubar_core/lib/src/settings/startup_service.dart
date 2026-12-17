import 'dart:io';

import 'package:flutter/services.dart';

/// Registers the app to be started when the user logs in.
///
/// The operating system is the source of truth: nothing is stored in the
/// settings file, so the switch always shows what really happens at login.
abstract interface class StartupService {
  /// Whether this platform (and OS version) can launch the app at login.
  Future<bool> isSupported();

  /// Whether the app is currently registered to start at login.
  Future<bool> isEnabled();

  /// Registers or unregisters the app.
  Future<void> setEnabled({required bool enabled});
}

/// The service for the current platform; unsupported platforms get a service
/// whose [StartupService.isSupported] is `false`.
StartupService platformStartupService() {
  if (Platform.isMacOS) return const MacStartupService();
  if (Platform.isWindows) return WindowsStartupService();
  return const NoStartupService();
}

/// Does nothing; used where launching at login is not available.
class NoStartupService implements StartupService {
  /// Creates a [NoStartupService].
  const new();

  @override
  Future<bool> isSupported() async => false;

  @override
  Future<bool> isEnabled() async => false;

  @override
  Future<void> setEnabled({required bool enabled}) async {}
}

/// macOS: `SMAppService.mainApp` of the runner (macOS 13 and later).
class MacStartupService implements StartupService {
  /// Creates a [MacStartupService].
  const new();

  static const _channel = MethodChannel('fvm_menubar/startup');

  @override
  Future<bool> isSupported() async =>
      await _channel.invokeMethod<bool>('isSupported') ?? false;

  @override
  Future<bool> isEnabled() async =>
      await _channel.invokeMethod<bool>('isEnabled') ?? false;

  @override
  Future<void> setEnabled({required bool enabled}) =>
      _channel.invokeMethod<void>('setEnabled', enabled);
}

/// Runs `reg.exe`; replaceable in tests.
typedef RegRunner = Future<ProcessResult> Function(List<String> arguments);

/// Windows: a value in `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`.
class WindowsStartupService implements StartupService {
  /// Creates a [WindowsStartupService]. [executable] is the file that is
  /// started at login, by default the running app.
  new({String? executable, RegRunner? reg})
    : _executable = executable ?? Platform.resolvedExecutable,
      _reg = reg ?? ((arguments) => Process.run('reg', arguments));

  static const _key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _name = 'FvmMenubar';

  final String _executable;
  final RegRunner _reg;

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<bool> isEnabled() async {
    final result = await _reg(['query', _key, '/v', _name]);
    return result.exitCode == 0;
  }

  @override
  Future<void> setEnabled({required bool enabled}) async {
    final result = await _reg(
      enabled
          ? [
              'add',
              _key,
              '/v',
              _name,
              '/t',
              'REG_SZ',
              '/d',
              '"$_executable"',
              '/f',
            ]
          : ['delete', _key, '/v', _name, '/f'],
    );
    // Deleting a value that does not exist is fine.
    if (result.exitCode != 0 && (enabled || await isEnabled())) {
      throw ProcessException(
        'reg',
        const [],
        '${result.stderr}'.trim(),
        result.exitCode,
      );
    }
  }
}
