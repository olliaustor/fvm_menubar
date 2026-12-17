import 'dart:io';

import 'package:nativeapi/nativeapi.dart' as na;

/// Controls the single native window of the app, which hosts the settings UI.
///
/// The window exists from the start but stays hidden; the tray menu shows it.
/// Closing it only hides it again, so the app keeps running in the tray.
class SettingsWindowController {
  /// Window width in logical pixels.
  static const width = 520.0;

  /// Window height in logical pixels.
  static const height = 360.0;

  na.Window? _window;
  na.ListenerId? _closeListenerId;

  na.Window? _findWindow() =>
      na.Application.instance.getPrimaryWindow() ??
      na.WindowManager.instance.getCurrent();

  /// Prepares the window: title, size, hidden, and "close hides".
  void configure() {
    final window = _findWindow();
    if (window == null) return;
    _window = window;

    window
      ..title = 'FVM Menubar – Settings'
      ..isResizable = false
      ..setSize(const na.Size(width: width, height: height), false)
      ..hide();

    _closeListenerId = window.addListener((event) {
      if (event is na.WindowCloseRequestedEvent) {
        event.request.cancel();
        window.hide();
      }
    });

    // No Dock icon: the app lives in the menu bar only.
    if (Platform.isMacOS) na.Application.instance.setDockIconVisible(false);
  }

  /// Shows the window, centred and focused.
  void show() {
    final window = _window ?? _findWindow();
    if (window == null) return;
    na.Application.instance.show();
    window
      ..show()
      ..center()
      ..focus();
  }

  /// Hides the window.
  void hide() => _window?.hide();

  /// Stops listening for close requests.
  void dispose() {
    final listenerId = _closeListenerId;
    if (listenerId != null) _window?.removeListener(listenerId);
    _closeListenerId = null;
  }
}
