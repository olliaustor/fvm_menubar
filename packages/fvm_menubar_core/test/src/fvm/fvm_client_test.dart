import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';

import '../../helpers/fixtures.dart';

class _Call(final List<String> args);

FvmClient _client(
  Map<String, ProcessResult Function(List<String>)> handlers,
  List<_Call> calls, {
  String? link = '/h/fvm/versions/3.24.0',
}) {
  return FvmClient(
    executable: 'fvm',
    homeDirectory: '/h',
    runner: (exe, args, {environment, timeout}) async {
      calls.add(_Call(args));
      final handler = handlers[args.join(' ')];
      if (handler == null) return ProcessResult(1, 64, '', 'unknown $args');
      return handler(args);
    },
    linkReader: (_) async => link,
  );
}

ProcessResult _ok(String out) => ProcessResult(1, 0, out, '');

void main() {
  group('FvmClient', () {
    test('version returns the last non-empty line', () async {
      final client = _client({'--version': (_) => _ok('\n4.0.5\n\n')}, []);
      expect(await client.version(), '4.0.5');
    });

    test('listInstalled parses JSON surrounded by notices', () async {
      final client = _client({
        'api list --skip-size-calculation': (_) => _ok(installedJson),
      }, []);
      final versions = await client.listInstalled();
      expect(versions.map((v) => v.name), ['3.24.0', 'stable']);
      expect(versions.first.dartVersion, '3.5.0');
    });

    test('listInstalled retries without the flag on old fvm', () async {
      final calls = <_Call>[];
      final client = _client({'api list': (_) => _ok(installedJson)}, calls);
      expect(await client.listInstalled(), hasLength(2));
      expect(calls.map((c) => c.args.join(' ')), [
        'api list --skip-size-calculation',
        'api list',
      ]);
    });

    test('globalDirectory follows the link from fvm api context', () async {
      String? asked;
      final client = FvmClient(
        executable: 'fvm',
        runner: (e, a, {environment, timeout}) async => _ok(contextJson),
        linkReader: (path) async {
          asked = path;
          return '/h/fvm/versions/stable';
        },
      );
      expect(await client.globalDirectory(), '/h/fvm/versions/stable');
      expect(asked, '/h/fvm/default');
    });

    test('globalDirectory falls back to ~/fvm/default', () async {
      String? asked;
      final client = FvmClient(
        executable: 'fvm',
        homeDirectory: '/home/me',
        runner: (e, a, {environment, timeout}) async =>
            ProcessResult(1, 1, '', 'boom'),
        linkReader: (path) async {
          asked = path;
          return null;
        },
      );
      expect(await client.globalDirectory(), isNull);
      expect(asked, contains('fvm'));
    });

    test('releases parses the release list', () async {
      final client = _client({'api releases': (_) => _ok(releasesJson)}, []);
      final releases = await client.releases();
      expect(releases, hasLength(4));
      expect(releases.last.normalizedVersion, '1.0.0');
    });

    test('setGlobal and install run the right commands', () async {
      final calls = <_Call>[];
      final client = _client({
        'global 3.24.0': (_) => _ok(''),
        'install stable': (_) => _ok(''),
      }, calls);
      await client.setGlobal('3.24.0');
      await client.install('stable');
      expect(calls.map((c) => c.args), [
        ['global', '3.24.0'],
        ['install', 'stable'],
      ]);
    });

    test('a failing command throws an FvmException with details', () async {
      final client = _client({
        'global nope': (_) => ProcessResult(1, 1, '', 'not installed'),
      }, []);
      await expectLater(
        client.setGlobal('nope'),
        throwsA(
          isA<FvmException>().having(
            (e) => e.details,
            'details',
            'not installed',
          ),
        ),
      );
    });

    test('decodeJsonObject rejects output without JSON', () {
      expect(
        () => FvmClient.decodeJsonObject('no json here'),
        throwsA(isA<FvmException>()),
      );
    });
  });
}
