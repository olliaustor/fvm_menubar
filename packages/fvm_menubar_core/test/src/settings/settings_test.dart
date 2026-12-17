import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';

void main() {
  late Directory tmp;
  late File file;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('settings_test');
    file = File('${tmp.path}/nested/settings.json');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('SettingsRepository', () {
    test('defaults when there is no file', () async {
      expect(await SettingsRepository(file: file).load(), const AppSettings());
    });

    test('round trips', () async {
      final repo = SettingsRepository(file: file);
      await repo.save(const AppSettings(fvmPath: '/x/fvm'));
      expect(await repo.load(), const AppSettings(fvmPath: '/x/fvm'));
    });

    test('ignores a corrupt file', () async {
      file
        ..createSync(recursive: true)
        ..writeAsStringSync('{ nope');
      expect(await SettingsRepository(file: file).load(), const AppSettings());
    });
  });

  group('SettingsCubit', () {
    SettingsCubit cubit({String? found}) => SettingsCubit(
      repository: SettingsRepository(file: file),
      locator: FvmLocator(
        environment: {'HOME': '/h', 'PATH': ''},
        operatingSystem: 'macos',
        fileExists: (p) => found != null && p == found,
        directoryExists: (_) => false,
      ),
    );

    test('load exposes the default path', () async {
      final c = cubit(found: '/opt/homebrew/bin/fvm');
      await c.load();
      expect(c.state.loaded, isTrue);
      expect(c.state.defaultPath, '/opt/homebrew/bin/fvm');
      expect(c.state.effectivePath, '/opt/homebrew/bin/fvm');
    });

    test('save stores a custom path', () async {
      final c = cubit();
      await c.save(' /my/fvm ');
      expect(c.state.fvmPath, '/my/fvm');
      expect((await SettingsRepository(file: file).load()).fvmPath, '/my/fvm');
    });

    test('saving empty text or the default resets the setting', () async {
      final c = cubit(found: '/opt/homebrew/bin/fvm');
      await c.save('/my/fvm');
      await c.save('');
      expect(c.state.fvmPath, isNull);
      await c.save('/my/fvm');
      await c.save('/opt/homebrew/bin/fvm');
      expect(c.state.fvmPath, isNull);
    });
  });
}
