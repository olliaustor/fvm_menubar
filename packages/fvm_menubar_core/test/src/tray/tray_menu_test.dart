import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';

import '../../helpers/fixtures.dart';

const _noop = TrayMenuActions(
  onActivate: _ignore,
  onInstall: _ignore,
  onRefresh: _ignoreVoid,
  onOpenSettings: _ignoreVoid,
  onQuit: _ignoreVoid,
);
void _ignore(String _) {}
void _ignoreVoid() {}

FvmState _state({
  String? global = '3.24.0',
  FvmActivity? activity,
  String? error,
  FvmStatus status = FvmStatus.ready,
}) => FvmState(
  status: status,
  installed: const [sdk324, sdkStable],
  globalName: global,
  activity: activity,
  errorMessage: error,
  releases: [
    FlutterRelease(
      version: '3.24.0',
      channel: 'stable',
      releaseDate: DateTime(2024, 8),
    ),
    FlutterRelease(
      version: '3.22.0',
      channel: 'stable',
      releaseDate: DateTime(2024, 5),
      dartVersion: '3.4.0',
    ),
    FlutterRelease(
      version: '3.20.0',
      channel: 'stable',
      releaseDate: DateTime(2024, 2),
    ),
    FlutterRelease(
      version: '3.25.0-1.0.pre',
      channel: 'beta',
      releaseDate: DateTime(2024, 9),
    ),
  ],
);

TrayMenuSubmenu _submenu(List<TrayMenuEntry> menu, String label) =>
    menu.whereType<TrayMenuSubmenu>().firstWhere((s) => s.label == label);

/// The version entries between the section header and the next separator.
List<TrayMenuItem> _installed(List<TrayMenuEntry> menu) {
  final start = menu.indexWhere((e) => e is TrayMenuSection) + 1;
  return menu
      .skip(start)
      .takeWhile((e) => e is TrayMenuItem)
      .cast<TrayMenuItem>()
      .toList();
}

void main() {
  group('buildTrayMenu layout', () {
    test('follows the requested order and separators', () {
      final menu = buildTrayMenu(_state(), _noop);
      expect(menu.map((e) => e.runtimeType), [
        TrayMenuHeader, // Flutter + Dart version
        TrayMenuSeparator,
        TrayMenuSection, // Installed versions
        TrayMenuItem, // stable
        TrayMenuItem, // 3.24.0
        TrayMenuSeparator,
        TrayMenuSubmenu, // Install Version
        TrayMenuSeparator,
        TrayMenuItem, // Refresh
        TrayMenuItem, // Settings…
        TrayMenuItem, // Quit FVM Menubar
      ]);
      expect((menu[0] as TrayMenuHeader).title, 'Flutter 3.24.0');
      expect((menu[0] as TrayMenuHeader).subtitle, 'Dart 3.5.0');
      expect((menu[2] as TrayMenuSection).label, installedHeader);
      expect((menu[6] as TrayMenuSubmenu).label, 'Install Version');
      expect((menu[9] as TrayMenuItem).label, 'Settings…');
      expect((menu[10] as TrayMenuItem).label, 'Quit FVM Menubar');
    });

    test('shows a status line while busy or after an error', () {
      final busy = buildTrayMenu(
        _state(
          activity: const FvmActivity(FvmActivityType.installing, '3.22.0'),
        ),
        _noop,
      );
      expect((busy[1] as TrayMenuItem).label, 'Installing 3.22.0 …');
      final failed = buildTrayMenu(_state(error: 'boom\nmore'), _noop);
      expect((failed[1] as TrayMenuItem).label, 'Error: boom');
    });

    test('shows hints when there is no global version or no fvm', () {
      expect(
        (buildTrayMenu(_state(global: null), _noop).first as TrayMenuHeader)
            .title,
        'No global version set',
      );
      final missing = buildTrayMenu(_state(status: FvmStatus.missing), _noop);
      expect((missing.first as TrayMenuHeader).title, 'fvm not found');
      expect(_submenu(missing, 'Install Version').enabled, isFalse);
    });
  });

  group('Installed', () {
    test('lists every installed SDK and marks only the global one', () {
      final items = _installed(buildTrayMenu(_state(), _noop));
      expect(items.map((i) => i.label), ['stable', '3.24.0']);
      expect(items.map((i) => i.subtitle), [
        'Flutter 3.50.2 · Dart 3.14.2',
        'Flutter 3.24.0 · Dart 3.5.0',
      ]);
      expect(items.map((i) => i.checked), [false, true]);
      expect(items.map((i) => i.badge), [null, 'Active']);
    });

    test('clicking activates that version', () {
      String? activated;
      final menu = buildTrayMenu(
        _state(),
        TrayMenuActions(
          onActivate: (n) => activated = n,
          onInstall: _ignore,
          onRefresh: _ignoreVoid,
          onOpenSettings: _ignoreVoid,
          onQuit: _ignoreVoid,
        ),
      );
      _installed(menu).last.onSelected!();
      expect(activated, '3.24.0');
    });

    test('entries are disabled while busy', () {
      final menu = buildTrayMenu(
        _state(activity: const FvmActivity(FvmActivityType.switching, 'x')),
        _noop,
      );
      expect(_installed(menu).every((i) => !i.enabled), isTrue);
    });
  });

  group('Install Version', () {
    test('only offers what is not installed', () {
      final entries = _submenu(
        buildTrayMenu(_state(), _noop),
        'Install Version',
      ).entries;
      final channels = entries.whereType<TrayMenuItem>().map((i) => i.label);
      // `stable` is installed, `beta` and `master` are not.
      expect(channels, ['beta', 'master']);
      final stable = entries.whereType<TrayMenuSubmenu>().firstWhere(
        (s) => s.label == 'Stable releases',
      );
      // 3.24.0 is installed and therefore missing here.
      expect(stable.entries.cast<TrayMenuItem>().map((i) => i.label), [
        '3.22.0',
        '3.20.0',
      ]);
      final beta = entries.whereType<TrayMenuSubmenu>().firstWhere(
        (s) => s.label == 'Beta releases',
      );
      expect(beta.entries.cast<TrayMenuItem>().map((i) => i.label), [
        '3.25.0-1.0.pre',
      ]);
    });

    test('releases show their Dart version as second line', () {
      final stable = _submenu(buildTrayMenu(_state(), _noop), 'Install Version')
          .entries
          .whereType<TrayMenuSubmenu>()
          .firstWhere((s) => s.label == 'Stable releases');
      expect(stable.entries.cast<TrayMenuItem>().map((i) => i.subtitle), [
        'Dart 3.4.0',
        null,
      ]);
    });

    test('clicking installs that version', () {
      final installed = <String>[];
      final menu = buildTrayMenu(
        _state(),
        TrayMenuActions(
          onActivate: _ignore,
          onInstall: installed.add,
          onRefresh: _ignoreVoid,
          onOpenSettings: _ignoreVoid,
          onQuit: _ignoreVoid,
        ),
      );
      final stable = _submenu(menu, 'Install Version').entries
          .whereType<TrayMenuSubmenu>()
          .firstWhere((s) => s.label == 'Stable releases');
      (stable.entries.first as TrayMenuItem).onSelected!();
      expect(installed, ['3.22.0']);
    });

    test('long release lists are grouped by minor version', () {
      final releases = [
        for (var minor = 0; minor < 3; minor++)
          for (var patch = 0; patch < 12; patch++)
            FlutterRelease(
              version: '3.$minor.$patch',
              channel: 'stable',
              releaseDate: DateTime(2020, minor + 1, patch + 1),
            ),
      ];
      final menu = buildTrayMenu(
        const FvmState(status: FvmStatus.ready).copyWith(releases: releases),
        _noop,
      );
      final stable = _submenu(
        menu,
        'Install Version',
      ).entries.whereType<TrayMenuSubmenu>().single;
      expect(stable.entries.cast<TrayMenuSubmenu>().map((e) => e.label), [
        '3.2.x',
        '3.1.x',
        '3.0.x',
      ]);
      final first = stable.entries.first as TrayMenuSubmenu;
      expect((first.entries.first as TrayMenuItem).label, '3.2.11');
      expect(first.entries, hasLength(12));
    });

    test('says so when the release list is missing', () {
      final menu = buildTrayMenu(
        _state().copyWith(
          releases: const [],
          installed: const [sdk324, sdkStable],
        ),
        _noop,
      );
      final labels = _submenu(
        menu,
        'Install Version',
      ).entries.whereType<TrayMenuItem>().map((i) => i.label);
      expect(labels, ['beta', 'master']);
    });
  });

  group('update available', () {
    final withUpdate = _state().copyWith(
      releases: [
        const FlutterRelease(version: '3.99.0', channel: 'stable'),
        const FlutterRelease(version: '3.24.0', channel: 'stable'),
      ],
    );

    test('the header gets a green badge with the new version', () {
      final header = buildTrayMenu(withUpdate, _noop).first as TrayMenuHeader;
      expect(header.badge, '3.99.0 available');
      expect(
        (buildTrayMenu(_state(), _noop).first as TrayMenuHeader).badge,
        isNull,
      );
    });

    test('the tooltip mentions the update', () {
      expect(trayTooltip(withUpdate), contains('Update available: 3.99.0'));
    });
  });

  test('tooltip mentions the global version', () {
    expect(trayTooltip(_state()), contains('Flutter 3.24.0'));
  });
}
