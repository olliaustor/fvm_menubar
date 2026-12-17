import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';

import '../../helpers/fixtures.dart';

void main() {
  late Directory tmp;
  late SettingsRepository settings;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('fvm_repo_test');
    settings = SettingsRepository(file: File('${tmp.path}/settings.json'));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  FvmRepository repo({bool found = true, List<String>? log}) => FvmRepository(
    settingsRepository: settings,
    locator: FvmLocator(
      environment: {'HOME': '/h', 'PATH': ''},
      operatingSystem: 'macos',
      fileExists: (path) => found && path == '/opt/homebrew/bin/fvm',
      directoryExists: (_) => false,
    ),
    clientFactory: (exe, env, home) => FvmClient(
      executable: exe,
      runner: (e, args, {environment, timeout}) async {
        log?.add(args.join(' '));
        return switch (args.join(' ')) {
          '--version' => ProcessResult(1, 0, '4.0.5', ''),
          'api list --skip-size-calculation' => ProcessResult(
            1,
            0,
            installedJson,
            '',
          ),
          'api context' => ProcessResult(1, 0, contextJson, ''),
          'api releases' => ProcessResult(1, 0, releasesJson, ''),
          _ => ProcessResult(1, 0, '', ''),
        };
      },
      linkReader: (_) async => '/h/fvm/versions/stable',
    ),
  );

  test('load combines version, installed list and global', () async {
    final snapshot = await repo().load(includeReleases: true);
    expect(snapshot.fvmVersion, '4.0.5');
    expect(snapshot.installed, hasLength(2));
    expect(snapshot.globalName, 'stable');
    expect(snapshot.releases, hasLength(4));
  });

  test('releases are skipped unless requested', () async {
    final log = <String>[];
    final snapshot = await repo(log: log).load();
    expect(snapshot.releases, isNull);
    expect(log, isNot(contains('api releases')));
  });

  test('throws FvmNotFoundException without fvm', () async {
    await expectLater(
      repo(found: false).load(),
      throwsA(isA<FvmNotFoundException>()),
    );
  });

  test('matchGlobal compares directories, then names', () {
    expect(
      FvmRepository.matchGlobal([sdk324, sdkStable], '/h/fvm/versions/stable'),
      'stable',
    );
    expect(
      FvmRepository.matchGlobal([sdk324], '/other/place/3.24.0'),
      '3.24.0',
    );
    expect(FvmRepository.matchGlobal([sdk324], null), isNull);
    expect(FvmRepository.matchGlobal([sdk324], '/x/unknown'), isNull);
  });
}
