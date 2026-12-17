import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_cubit.dart';
import 'package:fvm_menubar_core/src/settings/settings_cubit.dart';
import 'package:fvm_menubar_core/src/ui/settings_page.dart';
import 'package:material_ui/material_ui.dart';

/// Root widget. It only hosts the settings page; the tray menu is native.
class FvmMenubarApp extends StatelessWidget {
  /// Creates the app around the given cubits.
  const new({
    required this.settingsCubit,
    required this.fvmCubit,
    this.onClose,
    super.key,
  });

  /// Settings, provided to the page.
  final SettingsCubit settingsCubit;

  /// fvm state, provided to the page.
  final FvmCubit fvmCubit;

  /// Called when the settings page wants to be closed (after "Save").
  final void Function()? onClose;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<SettingsCubit>.value(value: settingsCubit),
        BlocProvider<FvmCubit>.value(value: fvmCubit),
      ],
      child: MaterialApp(
        title: 'FVM Menubar',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.blue,
          brightness: Brightness.dark,
        ),
        home: SettingsPage(onClose: onClose),
      ),
    );
  }
}
