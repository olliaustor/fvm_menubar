import 'package:equatable/equatable.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_client.dart';
import 'package:fvm_menubar_core/src/fvm/fvm_locator.dart';
import 'package:fvm_menubar_core/src/fvm/models.dart';
import 'package:fvm_menubar_core/src/settings/settings_repository.dart';
import 'package:path/path.dart' as p;

/// fvm could not be found at the configured or the default locations.
class FvmNotFoundException implements Exception {
  /// Creates an [FvmNotFoundException].
  const new([this.configuredPath]);

  /// The path from the settings that did not lead to an executable, if any.
  final String? configuredPath;

  @override
  String toString() => configuredPath == null
      ? 'fvm was not found'
      : 'fvm was not found at $configuredPath';
}

/// Everything the menu needs to know about the local fvm.
class FvmSnapshot extends Equatable {
  /// Creates an [FvmSnapshot].
  const new({
    required this.executablePath,
    required this.fvmVersion,
    required this.installed,
    required this.globalName,
    this.releases,
  });

  /// The fvm executable that was used.
  final String executablePath;

  /// Version of fvm itself.
  final String fvmVersion;

  /// SDKs in the local cache.
  final List<InstalledVersion> installed;

  /// Name of the SDK set with `fvm global`, or `null`.
  final String? globalName;

  /// Downloadable releases; `null` if they were not fetched or fetching failed.
  final List<FlutterRelease>? releases;

  @override
  List<Object?> get props => [
    executablePath,
    fvmVersion,
    installed,
    globalName,
    releases,
  ];
}

/// Creates the client for a located fvm.
typedef FvmClientFactory = FvmClient Function(
  String executable,
  Map<String, String> environment,
  String? homeDirectory,
);

/// Locates fvm (honouring the settings) and runs the operations the menu
/// offers.
class FvmRepository {
  /// Creates an [FvmRepository].
  new({
    required SettingsRepository settingsRepository,
    FvmLocator? locator,
    FvmClientFactory? clientFactory,
  }) : _settings = settingsRepository,
       _locator = locator ?? FvmLocator(),
       _clientFactory = clientFactory ?? _defaultClient;

  final SettingsRepository _settings;
  final FvmLocator _locator;
  final FvmClientFactory _clientFactory;

  static FvmClient _defaultClient(
    String executable,
    Map<String, String> environment,
    String? homeDirectory,
  ) => FvmClient(
    executable: executable,
    environment: environment,
    homeDirectory: homeDirectory,
  );

  Future<(FvmClient, String)> _client() async {
    final settings = await _settings.load();
    final executable = _locator.locate(settings.fvmPath);
    if (executable == null) throw FvmNotFoundException(settings.fvmPath);
    final client = _clientFactory(
      executable,
      _locator.processEnvironment(executable),
      _locator.homeDirectory,
    );
    return (client, executable);
  }

  /// Reads the current state of fvm.
  ///
  /// Throws [FvmNotFoundException] if fvm cannot be located and
  /// [FvmException] if it fails. A failure to fetch the release list only
  /// leaves [FvmSnapshot.releases] `null`.
  Future<FvmSnapshot> load({bool includeReleases = false}) async {
    final (client, executable) = await _client();
    final (version, installed, globalDirectory) = await (
      client.version(),
      client.listInstalled(),
      client.globalDirectory(),
    ).wait;

    List<FlutterRelease>? releases;
    if (includeReleases) {
      try {
        releases = await client.releases();
      } on FvmException {
        releases = null;
      }
    }

    return FvmSnapshot(
      executablePath: executable,
      fvmVersion: version,
      installed: installed,
      globalName: matchGlobal(installed, globalDirectory),
      releases: releases,
    );
  }

  /// `fvm global <name>`.
  Future<void> setGlobal(String name) async {
    final (client, _) = await _client();
    await client.setGlobal(name);
  }

  /// `fvm install <name>`.
  Future<void> install(String name) async {
    final (client, _) = await _client();
    await client.install(name);
  }

  /// The installed SDK the global link [globalDirectory] points to.
  static String? matchGlobal(
    List<InstalledVersion> installed,
    String? globalDirectory,
  ) {
    if (globalDirectory == null || globalDirectory.isEmpty) return null;
    String normalize(String path) => p.normalize(path).toLowerCase();
    final target = normalize(globalDirectory);
    for (final version in installed) {
      if (version.directory.isNotEmpty &&
          normalize(version.directory) == target) {
        return version.name;
      }
    }
    final base = p.basename(globalDirectory);
    for (final version in installed) {
      if (version.name == base) return version.name;
    }
    return null;
  }
}
