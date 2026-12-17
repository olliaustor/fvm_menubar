import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';

class _FakeStartup implements StartupService {
  new({this.supported = true, this.fail = false});

  final bool supported;
  final bool fail;
  bool enabled = false;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<void> setEnabled({required bool enabled}) async {
    if (fail) throw Exception('denied');
    this.enabled = enabled;
  }
}

SettingsCubit _cubit(StartupService startup, Directory dir) => SettingsCubit(
  repository: SettingsRepository(file: File('${dir.path}/settings.json')),
  locator: FvmLocator(
    environment: {'HOME': '/h', 'PATH': ''},
    operatingSystem: 'macos',
    fileExists: (_) => false,
    directoryExists: (_) => false,
  ),
  startup: startup,
);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('startup'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('SettingsCubit launch at startup', () {
    test('load reads the state from the system', () async {
      final cubit = _cubit(_FakeStartup()..enabled = true, dir);
      await cubit.load();
      expect(cubit.state.startupSupported, isTrue);
      expect(cubit.state.launchAtStartup, isTrue);
    });

    test('is unsupported without a startup service', () async {
      final cubit = _cubit(_FakeStartup(supported: false), dir);
      await cubit.load();
      expect(cubit.state.startupSupported, isFalse);
    });

    test('setLaunchAtStartup toggles and keeps the other settings', () async {
      final startup = _FakeStartup();
      final cubit = _cubit(startup, dir);
      await cubit.load();
      await cubit.setLaunchAtStartup(enabled: true);
      expect(startup.enabled, isTrue);
      expect(cubit.state.launchAtStartup, isTrue);
      expect(cubit.state.startupSupported, isTrue);
      await cubit.save('/x/fvm');
      expect(cubit.state.launchAtStartup, isTrue);
    });

    test('a failure is reported and the switch shows the real state', () async {
      final cubit = _cubit(_FakeStartup(fail: true), dir);
      await cubit.load();
      await cubit.setLaunchAtStartup(enabled: true);
      expect(cubit.state.launchAtStartup, isFalse);
      expect(cubit.state.startupError, contains('denied'));
    });
  });

  group('WindowsStartupService', () {
    test('registers the executable in the Run key', () async {
      final calls = <List<String>>[];
      final service = WindowsStartupService(
        executable: r'C:\Apps\fvm menubar.exe',
        reg: (args) async {
          calls.add(args);
          return ProcessResult(0, 0, '', '');
        },
      );
      await service.setEnabled(enabled: true);
      expect(calls.single, [
        'add',
        r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
        '/v',
        'FvmMenubar',
        '/t',
        'REG_SZ',
        '/d',
        r'"C:\Apps\fvm menubar.exe"',
        '/f',
      ]);
    });

    test('isEnabled follows the exit code of reg query', () async {
      var exitCode = 0;
      final service = WindowsStartupService(
        executable: 'x.exe',
        reg: (_) async => ProcessResult(0, exitCode, '', ''),
      );
      expect(await service.isEnabled(), isTrue);
      exitCode = 1;
      expect(await service.isEnabled(), isFalse);
    });

    test('deleting a value that is already gone is fine', () async {
      final service = WindowsStartupService(
        executable: 'x.exe',
        reg: (_) async => ProcessResult(0, 1, '', 'not found'),
      );
      await service.setEnabled(enabled: false);
    });
  });
}
