/// Shared logic, cubits, tray menu and settings UI of the FVM menu bar apps.
library;

export 'src/bootstrap.dart' show AppBlocObserver, runFvmMenubar;
export 'src/fvm/fvm_client.dart';
export 'src/fvm/fvm_cubit.dart';
export 'src/fvm/fvm_locator.dart';
export 'src/fvm/fvm_repository.dart';
export 'src/fvm/fvm_state.dart';
export 'src/fvm/models.dart';
export 'src/fvm/version_compare.dart';
export 'src/settings/settings_cubit.dart';
export 'src/settings/settings_repository.dart';
export 'src/settings/startup_service.dart';
export 'src/tray/tray_controller.dart';
export 'src/tray/tray_menu.dart';
export 'src/ui/app.dart';
export 'src/ui/settings_page.dart';
export 'src/window/settings_window_controller.dart';
