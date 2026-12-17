import 'package:equatable/equatable.dart';
import 'package:fvm_menubar_core/src/fvm/models.dart';
import 'package:fvm_menubar_core/src/fvm/version_compare.dart';

/// Whether fvm could be located and queried.
enum FvmStatus {
  /// The first query is still running.
  checking,

  /// fvm answered.
  ready,

  /// No fvm executable was found.
  missing,

  /// fvm was found but a query failed.
  failed,
}

/// What kind of long running operation is in progress.
enum FvmActivityType {
  /// `fvm install`.
  installing,

  /// `fvm global`.
  switching,
}

/// A running operation, shown in the menu while it lasts.
class FvmActivity extends Equatable {
  /// Creates an [FvmActivity].
  const new(this.type, this.version);

  /// The kind of operation.
  final FvmActivityType type;

  /// The SDK it works on.
  final String version;

  @override
  List<Object?> get props => [type, version];
}

/// State of the FVM cubit.
class FvmState extends Equatable {
  /// Creates an [FvmState].
  const new({
    this.status = FvmStatus.checking,
    this.installed = const [],
    this.releases = const [],
    this.globalName,
    this.executablePath,
    this.fvmVersion,
    this.activity,
    this.errorMessage,
  });

  /// Whether fvm could be located and queried.
  final FvmStatus status;

  /// SDKs in the local cache.
  final List<InstalledVersion> installed;

  /// Every release fvm can download, including ones that are installed.
  final List<FlutterRelease> releases;

  /// Name of the global SDK, or `null` if none is set.
  final String? globalName;

  /// The fvm executable in use.
  final String? executablePath;

  /// Version of fvm itself.
  final String? fvmVersion;

  /// The operation in progress, if any.
  final FvmActivity? activity;

  /// The last error, if any.
  final String? errorMessage;

  /// Whether an install or switch is running.
  bool get isBusy => activity != null;

  /// The installed SDK that is global, or `null`.
  InstalledVersion? get globalVersion {
    final name = globalName;
    if (name == null) return null;
    for (final version in installed) {
      if (version.name == name) return version;
    }
    return null;
  }

  /// The newest stable release that is newer than the global SDK and not in
  /// the local cache, or `null` if there is none (or nothing to compare with).
  String? get availableUpdate {
    final global = globalVersion;
    final current = global?.flutterVersion ?? global?.name;
    if (current == null || !hasNumericVersion(current)) return null;
    final have = {
      for (final v in installed) ...[v.name, ?v.flutterVersion],
    };
    String? best;
    for (final release in releases) {
      if (release.channel != 'stable') continue;
      final version = release.normalizedVersion;
      if (!hasNumericVersion(version) || have.contains(version)) continue;
      // `compareSdkNames` puts the newer version first.
      if (compareSdkNames(version, current) >= 0) continue;
      if (best == null || compareSdkNames(version, best) < 0) best = version;
    }
    return best;
  }

  /// Copy with changes. The `clear…` flags reset the nullable field.
  FvmState copyWith({
    FvmStatus? status,
    List<InstalledVersion>? installed,
    List<FlutterRelease>? releases,
    String? globalName,
    bool clearGlobalName = false,
    String? executablePath,
    bool clearExecutablePath = false,
    String? fvmVersion,
    bool clearFvmVersion = false,
    FvmActivity? activity,
    bool clearActivity = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return FvmState(
      status: status ?? this.status,
      installed: installed ?? this.installed,
      releases: releases ?? this.releases,
      globalName: clearGlobalName ? null : globalName ?? this.globalName,
      executablePath: clearExecutablePath
          ? null
          : executablePath ?? this.executablePath,
      fvmVersion: clearFvmVersion ? null : fvmVersion ?? this.fvmVersion,
      activity: clearActivity ? null : activity ?? this.activity,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }

  @override
  List<Object?> get props => [
    status,
    installed,
    releases,
    globalName,
    executablePath,
    fvmVersion,
    activity,
    errorMessage,
  ];
}
