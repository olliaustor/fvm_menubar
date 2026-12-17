import 'package:equatable/equatable.dart';

/// A Flutter SDK that is installed in the local FVM cache.
class InstalledVersion extends Equatable {
  /// Creates an [InstalledVersion].
  const new({
    required this.name,
    required this.directory,
    this.flutterVersion,
    this.dartVersion,
    this.channel,
  });

  /// Parses one entry of `fvm api list` (`versions[]`).
  factory fromJson(Map<String, dynamic> json) {
    return InstalledVersion(
      name: json['name'] as String,
      directory: json['directory'] as String? ?? '',
      flutterVersion: json['flutterSdkVersion'] as String?,
      dartVersion: json['dartSdkVersion'] as String?,
      channel: json['releaseChannel'] as String?,
    );
  }

  /// The name FVM knows this SDK by, e.g. `3.24.0` or `stable`.
  final String name;

  /// Absolute directory of the SDK inside the FVM cache.
  final String directory;

  /// Flutter version contained in the SDK, if FVM reports one.
  final String? flutterVersion;

  /// Dart version contained in the SDK, if FVM reports one.
  final String? dartVersion;

  /// Release channel of the SDK, if FVM reports one.
  final String? channel;

  @override
  List<Object?> get props => [
    name,
    directory,
    flutterVersion,
    dartVersion,
    channel,
  ];
}

/// A Flutter release that FVM can download.
class FlutterRelease extends Equatable {
  /// Creates a [FlutterRelease].
  const new({
    required this.version,
    required this.channel,
    this.releaseDate,
    this.dartVersion,
  });

  /// Parses one entry of `fvm api releases` (`versions[]`).
  factory fromJson(Map<String, dynamic> json) {
    return FlutterRelease(
      version: json['version'] as String,
      channel: json['channel'] as String? ?? 'stable',
      releaseDate: DateTime.tryParse(json['release_date'] as String? ?? ''),
      dartVersion: json['dart_sdk_version'] as String?,
    );
  }

  /// Version string, e.g. `3.24.0`.
  final String version;

  /// Channel the release was published on: `stable`, `beta` or `dev`.
  final String channel;

  /// Publication date, if known.
  final DateTime? releaseDate;

  /// Dart version that ships with the release, if known.
  final String? dartVersion;

  /// [version] without a leading `v`, which is how FVM names installed SDKs.
  String get normalizedVersion =>
      version.startsWith('v') ? version.substring(1) : version;

  @override
  List<Object?> get props => [version, channel, releaseDate, dartVersion];
}
