import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:path/path.dart' as p;

/// User settings, persisted as JSON.
class AppSettings extends Equatable {
  /// Creates [AppSettings].
  const new({this.fvmPath});

  /// Reads settings from decoded JSON; unknown or malformed values are ignored.
  factory fromJson(Map<String, dynamic> json) {
    final path = json['fvmPath'];
    return AppSettings(
      fvmPath: path is String && path.trim().isNotEmpty ? path.trim() : null,
    );
  }

  /// Path to the fvm executable (or its directory). `null` means "use the
  /// default location".
  final String? fvmPath;

  /// Settings as JSON.
  Map<String, dynamic> toJson() => {'fvmPath': fvmPath};

  @override
  List<Object?> get props => [fvmPath];
}

/// Stores [AppSettings] in `~/.fvm_menubar/settings.json`.
class SettingsRepository {
  /// Creates a repository. Pass [file] to store somewhere else.
  new({File? file, Map<String, String>? environment})
    : _file = file ?? _defaultFile(environment ?? Platform.environment);

  final File _file;

  static File _defaultFile(Map<String, String> environment) {
    final home = environment['HOME'] ?? environment['USERPROFILE'] ?? '.';
    return File(p.join(home, '.fvm_menubar', 'settings.json'));
  }

  /// Loads the settings, falling back to defaults if there are none yet or the
  /// file cannot be read.
  Future<AppSettings> load() async {
    try {
      if (!_file.existsSync()) return const AppSettings();
      final decoded = jsonDecode(await _file.readAsString());
      if (decoded is Map<String, dynamic>) return AppSettings.fromJson(decoded);
    } on FormatException {
      // Corrupt file: start over with defaults.
    } on FileSystemException {
      // Unreadable file: start over with defaults.
    }
    return const AppSettings();
  }

  /// Writes [settings].
  Future<void> save(AppSettings settings) async {
    await _file.parent.create(recursive: true);
    await _file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(settings.toJson()),
    );
  }
}
