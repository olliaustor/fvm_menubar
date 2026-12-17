import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:fvm_menubar_core/src/fvm/fvm_cubit.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_state.dart';
import 'package:fvm_menubar_core/src/tray/mac_tray.dart';
import 'package:fvm_menubar_core/src/tray/tray_menu.dart';
import 'package:nativeapi/nativeapi.dart' as na;
import 'package:tray_manager/tray_manager.dart' show ImageAsset;

/// Asset of the Flutter logo shown while fvm is available.
const trayIconAsset = 'packages/fvm_menubar_core/assets/images/tray_icon.png';

/// Asset of the Flutter logo with a green "+": a newer release is available.
const trayIconUpdateAsset =
    'packages/fvm_menubar_core/assets/images/tray_icon_update.png';

/// Asset of the grey Flutter logo shown while fvm cannot be found.
const trayIconDisabledAsset =
    'packages/fvm_menubar_core/assets/images/tray_icon_disabled.png';

/// Shows the tray / menu bar icon and keeps its menu in sync with [FvmCubit].
class TrayController {
  /// Creates a [TrayController].
  new({
    required this._cubit,
    required this._onOpenSettings,
    required this._onQuit,
  });

  final FvmCubit _cubit;
  final void Function() _onOpenSettings;
  final void Function() _onQuit;

  MacTray? _macTray;
  na.TrayIcon? _trayIcon;
  na.Image? _activeIcon;
  na.Image? _disabledIcon;
  na.Image? _updateIcon;
  na.ListenerId? _trayListenerId;
  StreamSubscription<FvmState>? _subscription;
  _RenderedMenu? _rendered;
  String? _shownIconAsset;

  /// Creates the tray icon and starts following the cubit.
  void start() {
    // macOS: the runner owns the menu bar item and draws custom menu rows.
    if (Platform.isMacOS) {
      _macTray = MacTray(onWillOpen: () => unawaited(_cubit.refresh()));
      _subscription = _cubit.stream.listen(_render);
      _render(_cubit.state);
      return;
    }
    final trayIcon = na.TrayIcon.create();
    if (trayIcon == null) {
      developer.log('Unable to create the tray icon', name: 'fvm_menubar');
      return;
    }
    _trayIcon = trayIcon;
    _activeIcon = ImageAsset.fromAsset(trayIconAsset);
    _disabledIcon = ImageAsset.fromAsset(trayIconDisabledAsset);
    _updateIcon = ImageAsset.fromAsset(trayIconUpdateAsset);
    if (_activeIcon == null) {
      developer.log('Tray icon asset not found', name: 'fvm_menubar');
      trayIcon.setTitle('FVM');
    }

    trayIcon
      ..iconSize = const na.Size(width: 18, height: 18)
      // A click opens the menu (the default is "never").
      ..setContextMenuTrigger(na.ContextMenuTrigger.clicked)
      ..setVisible(true);

    // Opening the menu also refreshes the data for the next time it opens.
    _trayListenerId = trayIcon.addListener((event) {
      if (event is na.TrayIconClickedEvent) {
        unawaited(_cubit.refresh());
      }
    });

    _subscription = _cubit.stream.listen(_render);
    _render(_cubit.state);
  }

  /// Removes the tray icon.
  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    await _macTray?.dispose();
    _macTray = null;
    final listenerId = _trayListenerId;
    if (listenerId != null) _trayIcon?.removeListener(listenerId);
    _rendered?.dispose();
    _rendered = null;
    _trayIcon?.dispose();
    _trayIcon = null;
  }

  void _render(FvmState state) {
    final mac = _macTray;
    final trayIcon = _trayIcon;
    if (mac == null && trayIcon == null) return;

    final asset = switch (state) {
      FvmState(status: FvmStatus.missing) => trayIconDisabledAsset,
      FvmState(availableUpdate: != null) => trayIconUpdateAsset,
      _ => trayIconAsset,
    };
    if (_shownIconAsset != asset) {
      _shownIconAsset = asset;
      if (mac != null) {
        unawaited(mac.setIcon(asset, fallbackTitle: 'FVM'));
      } else if (trayIcon != null) {
        final image = switch (asset) {
          trayIconDisabledAsset => _disabledIcon,
          trayIconUpdateAsset => _updateIcon,
          _ => _activeIcon,
        };
        final icon = image ?? _activeIcon;
        if (icon != null) trayIcon.icon = icon;
      }
    }
    final tooltip = trayTooltip(state);
    if (mac != null) {
      unawaited(mac.setTooltip(tooltip));
    } else {
      trayIcon?.setTooltip(tooltip);
    }

    final entries = buildTrayMenu(
      state,
      TrayMenuActions(
        onActivate: (name) => unawaited(_cubit.setGlobal(name)),
        onInstall: (version) => unawaited(_cubit.install(version)),
        onRefresh: () => unawaited(_cubit.refresh(includeReleases: true)),
        onOpenSettings: _onOpenSettings,
        onQuit: () {
          unawaited(dispose().whenComplete(_onQuit));
        },
      ),
    );
    if (mac != null) {
      unawaited(mac.setMenu(entries));
      return;
    }
    if (trayIcon == null) return;
    final next = _RenderedMenu.build(entries);
    trayIcon.setContextMenu(next.menu);

    // The old menu may be the one whose item is being handled right now, so
    // its listeners are removed only after that handler has returned.
    final previous = _rendered;
    _rendered = next;
    if (previous != null) Timer.run(previous.dispose);
  }
}

/// A native menu plus the listeners that have to be removed with it.
class _RenderedMenu {
  new _(this.menu, this._listeners);

  factory build(List<TrayMenuEntry> entries) {
    final listeners = <(na.MenuItem, na.ListenerId)>[];
    final menu = _buildMenu(entries, listeners);
    return _RenderedMenu._(menu, listeners);
  }

  final na.Menu menu;
  final List<(na.MenuItem, na.ListenerId)> _listeners;

  void dispose() {
    for (final (item, listenerId) in _listeners) {
      item.removeListener(listenerId);
    }
    _listeners.clear();
  }

  static na.Menu _buildMenu(
    List<TrayMenuEntry> entries,
    List<(na.MenuItem, na.ListenerId)> listeners,
  ) {
    final menu = na.Menu.create();
    if (menu == null) throw StateError('Unable to create a menu');
    for (final entry in entries) {
      switch (entry) {
        case TrayMenuSeparator():
          menu.addSeparator();
        case final TrayMenuHeader header:
          menu.addItem(
            _createItem(
              header.badge == null
                  ? header.title
                  : '${header.title} · ${header.badge}',
              na.MenuItemType.normal,
            )..isEnabled = false,
          );
          if (header.subtitle case final subtitle?) {
            menu.addItem(
              _createItem(subtitle, na.MenuItemType.normal)..isEnabled = false,
            );
          }
        case final TrayMenuSection section:
          menu.addItem(
            _createItem(section.label.toUpperCase(), na.MenuItemType.normal)
              ..isEnabled = false,
          );
        case final TrayMenuItem item:
          final native =
              _createItem(
                  item.subtitle == null
                      ? item.label
                      : '${item.label} · ${item.subtitle}',
                  item.checked == null
                      ? na.MenuItemType.normal
                      : na.MenuItemType.checkbox,
                )
                ..isEnabled = item.enabled
                ..state = (item.checked ?? false)
                    ? na.MenuItemState.checked
                    : na.MenuItemState.unchecked;
          final onSelected = item.onSelected;
          if (onSelected != null) {
            final listenerId = native.addListener((event) {
              if (event is na.MenuItemClickedEvent) onSelected();
            });
            listeners.add((native, listenerId));
          }
          menu.addItem(native);
        case final TrayMenuSubmenu submenu:
          final native = _createItem(submenu.label, na.MenuItemType.submenu)
            ..isEnabled = submenu.enabled
            ..submenu = _buildMenu(submenu.entries, listeners);
          menu.addItem(native);
      }
    }
    return menu;
  }

  static na.MenuItem _createItem(String label, na.MenuItemType type) {
    final item = na.MenuItem.createWithLabelAndType(label, type);
    if (item == null) throw StateError('Unable to create the item "$label"');
    return item;
  }
}
