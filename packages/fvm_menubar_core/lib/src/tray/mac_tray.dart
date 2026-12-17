import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:fvm_menubar_core/src/tray/tray_menu.dart';

/// Client of the native `TrayBridge` of the macOS runner: it owns the menu bar
/// item and draws the menu rows (title, subtitle, badge) as custom views.
class MacTray {
  /// Creates a [MacTray]; the callback runs whenever the menu opens.
  new({required this._onWillOpen}) {
    _channel.setMethodCallHandler(_handleCall);
  }

  static const _channel = MethodChannel('fvm_menubar/tray');

  final void Function() _onWillOpen;
  Map<int, void Function()> _handlers = {};

  Future<dynamic> _handleCall(MethodCall call) async {
    switch (call.method) {
      case 'select':
        _handlers[call.arguments as int]?.call();
      case 'willOpen':
        _onWillOpen();
    }
  }

  /// Shows the PNG at [assetPath] as the icon, or [fallbackTitle] if missing.
  Future<void> setIcon(
    String assetPath, {
    required String fallbackTitle,
  }) async {
    try {
      final data = await rootBundle.load(assetPath);
      await _channel.invokeMethod<void>(
        'setIcon',
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      // A missing asset is reported as a FlutterError; show a title instead.
      // ignore: avoid_catching_errors
    } on FlutterError {
      await _channel.invokeMethod<void>('setTitle', fallbackTitle);
    }
  }

  /// Sets the tooltip of the menu bar item.
  Future<void> setTooltip(String tooltip) =>
      _channel.invokeMethod<void>('setTooltip', tooltip);

  /// Replaces the menu.
  Future<void> setMenu(List<TrayMenuEntry> entries) {
    final handlers = <int, void Function()>{};
    final encoded = _encode(entries, handlers);
    _handlers = handlers;
    return _channel.invokeMethod<void>('setMenu', encoded);
  }

  /// Removes the menu bar item.
  Future<void> dispose() async {
    _handlers = {};
    await _channel.invokeMethod<void>('dispose');
  }

  static int _register(Map<int, void Function()> handlers, void Function() f) {
    final id = handlers.length;
    handlers[id] = f;
    return id;
  }

  static List<Map<String, Object?>> _encode(
    List<TrayMenuEntry> entries,
    Map<int, void Function()> handlers,
  ) {
    return [
      for (final entry in entries)
        switch (entry) {
          TrayMenuSeparator() => {'type': 'separator'},
          TrayMenuHeader() => {
            'type': 'header',
            'title': entry.title,
            'subtitle': entry.subtitle,
            'badge': entry.badge,
            'accent': entry.badge != null,
          },
          TrayMenuSection() => {'type': 'section', 'title': entry.label},
          TrayMenuItem() => {
            'type': 'item',
            'title': entry.label,
            'subtitle': entry.subtitle,
            'badge': entry.badge,
            'checked': entry.checked,
            'enabled': entry.enabled && entry.onSelected != null,
            if (entry.onSelected case final onSelected?)
              'id': _register(handlers, onSelected),
          },
          TrayMenuSubmenu() => {
            'type': 'submenu',
            'title': entry.label,
            'enabled': entry.enabled,
            'entries': _encode(entry.entries, handlers),
          },
        },
    ];
  }
}
