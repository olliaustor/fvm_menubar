import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';

import '../../helpers/fixtures.dart';

FlutterRelease _release(String version, {String channel = 'stable'}) =>
    FlutterRelease(version: version, channel: channel);

FvmState _state({
  String? global = '3.24.0',
  List<InstalledVersion> installed = const [sdk324, sdkStable],
  List<FlutterRelease> releases = const [],
}) => FvmState(
  status: FvmStatus.ready,
  installed: installed,
  globalName: global,
  releases: releases,
);

void main() {
  group('FvmState.availableUpdate', () {
    test('is the newest stable release that is not installed', () {
      final state = _state(
        releases: [
          _release('3.26.0'),
          _release('3.25.0'),
          _release('3.24.0'),
          _release('3.27.0-0.1.pre', channel: 'beta'),
        ],
      );
      expect(state.availableUpdate, '3.26.0');
    });

    test('is null when the global SDK is the newest', () {
      expect(
        _state(releases: [_release('3.24.0'), _release('3.22.0')])
            .availableUpdate,
        isNull,
      );
    });

    test('ignores newer releases that are already downloaded', () {
      // `stable` is installed as Flutter 3.50.2.
      expect(
        _state(releases: [_release('3.50.2'), _release('3.24.0')])
            .availableUpdate,
        isNull,
      );
    });

    test('compares the Flutter version of a channel', () {
      // Global `stable` is Flutter 3.50.2; 3.50.3 is newer, 3.50.1 is not.
      expect(
        _state(
          global: 'stable',
          releases: [_release('3.50.3')],
        ).availableUpdate,
        '3.50.3',
      );
      expect(
        _state(
          global: 'stable',
          releases: [_release('3.50.1')],
        ).availableUpdate,
        isNull,
      );
    });

    test('is null without a global SDK or without releases', () {
      expect(
        _state(global: null, releases: [_release('9.0.0')]).availableUpdate,
        isNull,
      );
      expect(_state().availableUpdate, isNull);
    });
  });
}
