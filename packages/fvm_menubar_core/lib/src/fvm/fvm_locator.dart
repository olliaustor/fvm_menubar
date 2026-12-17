import 'dart:io';

import 'package:path/path.dart' as p;

/// Finds the fvm executable.
///
/// A menu bar app started from Finder or the Start menu does not see the
/// `PATH` of the user's shell, so besides `PATH` the usual install locations
/// of fvm (Homebrew, `dart pub global activate`, the standalone installer,
/// Chocolatey, Scoop) are searched as well.
class FvmLocator {
  /// Creates a locator. All parameters exist to make it testable.
  new({
    Map<String, String>? environment,
    String? operatingSystem,
    bool Function(String path)? fileExists,
    bool Function(String path)? directoryExists,
  }) : _environment = environment ?? Platform.environment,
       _operatingSystem = operatingSystem ?? Platform.operatingSystem,
       _fileExists = fileExists ?? ((path) => File(path).existsSync()),
       _directoryExists =
           directoryExists ?? ((path) => Directory(path).existsSync());

  final Map<String, String> _environment;
  final String _operatingSystem;
  final bool Function(String path) _fileExists;
  final bool Function(String path) _directoryExists;

  bool get _isWindows => _operatingSystem == 'windows';

  p.Context get _path => _isWindows ? p.windows : p.posix;

  /// The user's home directory.
  String? get homeDirectory => _isWindows
      ? _environment['USERPROFILE'] ?? _environment['HOME']
      : _environment['HOME'];

  /// File names fvm is installed under on this platform.
  List<String> get executableNames =>
      _isWindows ? const ['fvm.exe', 'fvm.bat', 'fvm.cmd'] : const ['fvm'];

  /// Directories searched for fvm, in order.
  List<String> get searchDirectories {
    final home = homeDirectory;
    final pathVariable = _environment['PATH'] ?? _environment['Path'] ?? '';
    final directories = <String>[
      ...pathVariable
          .split(_isWindows ? ';' : ':')
          .map((entry) => entry.trim())
          .where((entry) => entry.isNotEmpty),
      ..._pubCacheBin(home),
    ];
    if (_isWindows) {
      final programData = _environment['ProgramData'] ?? r'C:\ProgramData';
      directories.addAll([
        _path.join(programData, 'chocolatey', 'bin'),
        if (home != null) ...[
          _path.join(home, 'scoop', 'shims'),
          _path.join(home, '.fvm_flutter', 'bin'),
        ],
      ]);
    } else {
      directories.addAll([
        '/opt/homebrew/bin',
        '/usr/local/bin',
        '/opt/local/bin',
        '/usr/bin',
        if (home != null) ...[
          _path.join(home, '.fvm_flutter', 'bin'),
          _path.join(home, '.local', 'bin'),
        ],
      ]);
    }
    final seen = <String>{};
    return [
      for (final directory in directories)
        if (seen.add(directory)) directory,
    ];
  }

  List<String> _pubCacheBin(String? home) {
    final pubCache = _environment['PUB_CACHE'];
    if (pubCache != null && pubCache.isNotEmpty) {
      return [_path.join(pubCache, 'bin')];
    }
    if (_isWindows) {
      final local = _environment['LOCALAPPDATA'];
      final appData = _environment['APPDATA'];
      return [
        if (local != null) _path.join(local, 'Pub', 'Cache', 'bin'),
        if (appData != null) _path.join(appData, 'Pub', 'Cache', 'bin'),
      ];
    }
    return [if (home != null) _path.join(home, '.pub-cache', 'bin')];
  }

  /// First fvm found in [searchDirectories], or `null`.
  String? findDefault() {
    for (final directory in searchDirectories) {
      final found = _findIn(directory);
      if (found != null) return found;
    }
    return null;
  }

  /// Turns a user supplied [input] into the path of an fvm executable.
  ///
  /// [input] may be the executable itself or a directory containing it (also
  /// its `bin` subdirectory). `~` stands for the home directory. Returns
  /// `null` if no executable exists there.
  String? resolve(String input) {
    var candidate = input.trim();
    if (candidate.isEmpty) return null;
    final home = homeDirectory;
    if (home != null && (candidate == '~' || candidate.startsWith('~/'))) {
      candidate = _path.join(
        home,
        candidate.substring(candidate.length > 1 ? 2 : 1),
      );
    }
    if (_fileExists(candidate)) return candidate;
    if (_directoryExists(candidate)) {
      return _findIn(candidate) ?? _findIn(_path.join(candidate, 'bin'));
    }
    return null;
  }

  /// The fvm to use: the configured [override] if given, else the default.
  ///
  /// A configured path that does not exist yields `null` on purpose, so the
  /// user notices a stale setting instead of silently getting another fvm.
  String? locate(String? override) {
    if (override != null && override.trim().isNotEmpty) {
      return resolve(override);
    }
    return findDefault();
  }

  /// Environment for fvm child processes: the current one with the fvm
  /// directory and the global SDK in front of `PATH`, so that wrapper scripts
  /// (`dart pub global` installs) find `dart`.
  Map<String, String> processEnvironment(String executable) {
    final home = homeDirectory;
    final separator = _isWindows ? ';' : ':';
    final extra = <String>[
      _path.dirname(executable),
      if (home != null) ...[
        _path.join(home, 'fvm', 'default', 'bin'),
        _path.join(home, 'fvm', 'default', 'bin', 'cache', 'dart-sdk', 'bin'),
      ],
      ...searchDirectories,
    ];
    final current = _environment['PATH'] ?? _environment['Path'] ?? '';
    final joined = <String>{
      ...extra,
      ...current.split(separator),
    }.where((entry) => entry.isNotEmpty).join(separator);
    return {..._environment, _isWindows ? 'Path' : 'PATH': joined};
  }

  String? _findIn(String directory) {
    for (final name in executableNames) {
      final candidate = _path.join(directory, name);
      if (_fileExists(candidate)) return candidate;
    }
    return null;
  }
}
