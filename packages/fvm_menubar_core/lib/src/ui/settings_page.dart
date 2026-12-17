import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_cubit.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_state.dart';
import 'package:fvm_menubar_core/src/settings/settings_cubit.dart';
import 'package:material_ui/material_ui.dart';

/// The settings window: shows where fvm is expected and lets the user type a
/// different path or pick one.
class SettingsPage extends StatefulWidget {
  /// Creates a [SettingsPage].
  const new({this.onClose, super.key});

  /// Called after the settings were saved with the "Save" button.
  final void Function()? onClose;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsCubit>().state;
    _controller = TextEditingController(text: settings.effectivePath ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await context.read<SettingsCubit>().save(_controller.text);
  }

  Future<void> _saveAndClose() async {
    await _save();
    if (mounted) widget.onClose?.call();
  }

  Future<void> _useDefault() async {
    final defaultPath = context.read<SettingsCubit>().state.defaultPath;
    _controller.text = defaultPath ?? '';
    // Saving the empty field (or the default) resets the setting.
    await _save();
  }

  Future<void> _pick() async {
    final current = _controller.text.trim();
    final directory = current.isEmpty ? null : File(current).parent;
    final file = await FilePicker.pickFile(
      dialogTitle: 'Select the fvm executable',
      initialDirectory: directory != null && directory.existsSync()
          ? directory.path
          : null,
    );
    final path = file?.path;
    if (path != null && mounted) {
      setState(() => _controller.text = path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocListener<SettingsCubit, SettingsState>(
      // The stored value is read asynchronously; fill the field once it is in.
      listenWhen: (previous, current) => !previous.loaded && current.loaded,
      listener: (context, state) {
        _controller.text = state.effectivePath ?? '';
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Path to fvm', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      decoration: const InputDecoration(
                        hintText: 'Path to the fvm executable',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _saveAndClose(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Choose the fvm executable …',
                    icon: const Icon(Icons.folder_open),
                    onPressed: _pick,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              BlocBuilder<SettingsCubit, SettingsState>(
                builder: (context, state) {
                  return Text(
                    'Default: ${state.defaultPath ?? 'not found'}',
                    style: theme.textTheme.bodySmall,
                  );
                },
              ),
              const SizedBox(height: 16),
              const _StatusLine(),
              const SizedBox(height: 8),
              const _StartupSwitch(),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _useDefault,
                    child: const Text('Use default'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saveAndClose,
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Switch "Launch at login"; hidden where the system cannot do that.
class _StartupSwitch extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<SettingsCubit, SettingsState>(
      buildWhen: (previous, current) =>
          previous.startupSupported != current.startupSupported ||
          previous.launchAtStartup != current.launchAtStartup ||
          previous.startupError != current.startupError,
      builder: (context, state) {
        if (!state.startupSupported) return const SizedBox.shrink();
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Launch at startup'),
          subtitle: Text(
            state.startupError ??
                'Start FVM Menubar automatically when you log in.',
            style: state.startupError == null
                ? null
                : TextStyle(color: theme.colorScheme.error),
          ),
          value: state.launchAtStartup,
          onChanged: (value) => unawaited(
            context.read<SettingsCubit>().setLaunchAtStartup(enabled: value),
          ),
        );
      },
    );
  }
}

/// Tells whether the path in effect leads to a working fvm.
class _StatusLine extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<FvmCubit, FvmState>(
      builder: (context, state) {
        final (
          IconData icon,
          Color color,
          String text,
        ) = switch (state.status) {
          FvmStatus.checking => (
            Icons.hourglass_empty,
            theme.colorScheme.onSurfaceVariant,
            'Checking …',
          ),
          FvmStatus.ready => (
            Icons.check_circle_outline,
            Colors.green,
            'fvm ${state.fvmVersion ?? ''} found at ${state.executablePath}',
          ),
          FvmStatus.missing => (
            Icons.error_outline,
            theme.colorScheme.error,
            'fvm was not found. Enter the path to the fvm executable.',
          ),
          FvmStatus.failed => (
            Icons.warning_amber,
            theme.colorScheme.error,
            state.errorMessage ?? 'fvm failed',
          ),
        };
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
          ],
        );
      },
    );
  }
}
