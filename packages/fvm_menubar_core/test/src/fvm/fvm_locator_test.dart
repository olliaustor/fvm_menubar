import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';

FvmLocator _mac({
  Set<String> files = const {},
  Set<String> dirs = const {},
  String path = '/usr/bin:/bin',
}) => FvmLocator(
  environment: {'HOME': '/Users/me', 'PATH': path},
  operatingSystem: 'macos',
  fileExists: files.contains,
  directoryExists: dirs.contains,
);

void main() {
  group('FvmLocator', () {
    test('finds fvm on PATH first', () {
      final locator = _mac(
        files: {'/opt/x/fvm', '/opt/homebrew/bin/fvm'},
        path: '/opt/x',
      );
      expect(locator.findDefault(), '/opt/x/fvm');
    });

    test('finds Homebrew, pub cache and standalone installs', () {
      expect(
        _mac(files: {'/opt/homebrew/bin/fvm'}).findDefault(),
        '/opt/homebrew/bin/fvm',
      );
      expect(
        _mac(files: {'/Users/me/.pub-cache/bin/fvm'}).findDefault(),
        '/Users/me/.pub-cache/bin/fvm',
      );
      expect(
        _mac(files: {'/Users/me/.fvm_flutter/bin/fvm'}).findDefault(),
        '/Users/me/.fvm_flutter/bin/fvm',
      );
    });

    test('returns null when fvm is nowhere', () {
      expect(_mac().findDefault(), isNull);
    });

    test('resolve accepts a file, a directory or its bin folder', () {
      final locator = _mac(files: {'/a/fvm', '/b/bin/fvm'}, dirs: {'/a', '/b'});
      expect(locator.resolve('/a/fvm'), '/a/fvm');
      expect(locator.resolve('/a'), '/a/fvm');
      expect(locator.resolve('/b'), '/b/bin/fvm');
      expect(locator.resolve('/missing'), isNull);
      expect(locator.resolve('   '), isNull);
    });

    test('resolve expands ~', () {
      final locator = _mac(files: {'/Users/me/tools/fvm'});
      expect(locator.resolve('~/tools/fvm'), '/Users/me/tools/fvm');
    });

    test('a stale override is not silently replaced by the default', () {
      final locator = _mac(files: {'/opt/homebrew/bin/fvm'});
      expect(locator.locate('/gone/fvm'), isNull);
      expect(locator.locate(null), '/opt/homebrew/bin/fvm');
      expect(locator.locate(''), '/opt/homebrew/bin/fvm');
    });

    test('Windows looks for fvm.exe and uses ; separators', () {
      final locator = FvmLocator(
        environment: {
          'USERPROFILE': r'C:\Users\me',
          'Path': r'C:\tools;C:\bin',
          'ProgramData': r'C:\ProgramData',
        },
        operatingSystem: 'windows',
        fileExists: {r'C:\bin\fvm.exe'}.contains,
        directoryExists: (_) => false,
      );
      expect(locator.findDefault(), r'C:\bin\fvm.exe');
      expect(
        locator.searchDirectories,
        contains(r'C:\ProgramData\chocolatey\bin'),
      );
    });

    test('processEnvironment puts the fvm directory on PATH', () {
      final env = _mac().processEnvironment('/opt/x/fvm');
      expect(env['PATH']!.split(':').first, '/opt/x');
      expect(env['HOME'], '/Users/me');
    });
  });
}
