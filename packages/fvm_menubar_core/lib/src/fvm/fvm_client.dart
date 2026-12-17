import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fvm_menubar_core/src/fvm/models.dart';
import 'package:path/path.dart' as p;

/// Something went wrong while talking to fvm.
class FvmException implements Exception {
  /// Creates an [FvmException].
  const new(this.message, {this.details});

  /// Short, user-presentable description.
  final String message;

  /// Further output of the failed command, if any.
  final String? details;

  @override
  String toString() =>
      details == null || details!.isEmpty ? message : '$message\n$details';
}

/// Runs an executable. Injectable so the client can be tested without fvm.
typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
  Duration? timeout,
});

/// Reads the target of a symbolic link, or `null` if there is none.
typedef LinkReader = Future<String?> Function(String linkPath);

/// [ProcessRunner] backed by `dart:io`. Stdin is closed so that fvm can never
/// block on a prompt, and the process is killed once [timeout] has passed.
Future<ProcessResult> runProcess(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
  Duration? timeout,
}) async {
  final Process process;
  try {
    process = await Process.start(
      executable,
      arguments,
      environment: environment,
      runInShell: Platform.isWindows,
    );
  } on ProcessException catch (error) {
    throw FvmException('Could not start fvm', details: error.message);
  }
  unawaited(process.stdin.close().catchError((Object _) {}));
  final stdout = process.stdout.transform(utf8.decoder).join();
  final stderr = process.stderr.transform(utf8.decoder).join();
  try {
    final exitCode = await process.exitCode.timeout(
      timeout ?? const Duration(minutes: 2),
    );
    return ProcessResult(process.pid, exitCode, await stdout, await stderr);
  } on TimeoutException {
    process.kill();
    throw FvmException(
      'fvm did not finish in time',
      details: '${p.basename(executable)} ${arguments.join(' ')}',
    );
  }
}

Future<String?> _readLinkTarget(String linkPath) async {
  try {
    return await Link(linkPath).target();
  } on FileSystemException {
    return null;
  }
}

/// Thin wrapper around the fvm command line.
class FvmClient {
  /// Creates a client for the fvm at [executable].
  new({
    required this.executable,
    this.environment,
    this.homeDirectory,
    ProcessRunner? runner,
    LinkReader? linkReader,
  }) : _runner = runner ?? runProcess,
       _readLink = linkReader ?? _readLinkTarget;

  /// Path of the fvm executable.
  final String executable;

  /// Environment for the child process (a GUI app has hardly any `PATH`).
  final Map<String, String>? environment;

  /// Used to guess the location of the global link if fvm cannot tell.
  final String? homeDirectory;

  final ProcessRunner _runner;
  final LinkReader _readLink;

  /// How long `fvm install` may take.
  static const installTimeout = Duration(minutes: 60);

  /// Output of `fvm --version`.
  Future<String> version() async {
    final output = await _runChecked(['--version']);
    final lines = output
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    if (lines.isEmpty) throw const FvmException('fvm printed no version');
    return lines.last;
  }

  /// SDKs in the local cache (`fvm api list`).
  Future<List<InstalledVersion>> listInstalled() async {
    Map<String, dynamic> json;
    try {
      json = await _runJson(['api', 'list', '--skip-size-calculation']);
    } on FvmException {
      // Older fvm releases do not know the flag.
      json = await _runJson(['api', 'list']);
    }
    final versions = json['versions'] as List<dynamic>? ?? const <dynamic>[];
    return [
      for (final version in versions)
        InstalledVersion.fromJson(version as Map<String, dynamic>),
    ];
  }

  /// Directory the global SDK link points to, or `null` if none is set.
  Future<String?> globalDirectory() async {
    String? linkPath;
    try {
      final json = await _runJson(['api', 'context']);
      final context = json['context'] as Map<String, dynamic>?;
      linkPath = context?['globalCacheLink'] as String?;
    } on FvmException {
      linkPath = null;
    }
    if (linkPath == null) {
      final home = homeDirectory;
      if (home == null) return null;
      linkPath = p.join(home, 'fvm', 'default');
    }
    return await _readLink(linkPath);
  }

  /// Releases that can be installed (`fvm api releases`).
  Future<List<FlutterRelease>> releases() async {
    final json = await _runJson(['api', 'releases']);
    final versions = json['versions'] as List<dynamic>? ?? const <dynamic>[];
    return [
      for (final version in versions)
        FlutterRelease.fromJson(version as Map<String, dynamic>),
    ];
  }

  /// `fvm global <name>`.
  Future<void> setGlobal(String name) async {
    await _runChecked(['global', name]);
  }

  /// `fvm install <name>`.
  Future<void> install(String name) async {
    await _runChecked(['install', name], timeout: installTimeout);
  }

  Future<String> _runChecked(
    List<String> arguments, {
    Duration? timeout,
  }) async {
    final ProcessResult result;
    try {
      result = await _runner(
        executable,
        arguments,
        environment: environment,
        timeout: timeout,
      );
    } on ProcessException catch (error) {
      throw FvmException('Could not run fvm', details: error.message);
    }
    final stdout = '${result.stdout}';
    if (result.exitCode != 0) {
      final stderr = '${result.stderr}'.trim();
      throw FvmException(
        'fvm ${arguments.join(' ')} failed (exit code ${result.exitCode})',
        details: _tail(stderr.isEmpty ? stdout.trim() : stderr),
      );
    }
    return stdout;
  }

  Future<Map<String, dynamic>> _runJson(List<String> arguments) async {
    return decodeJsonObject(await _runChecked(arguments));
  }

  /// Extracts the JSON object from fvm output that may carry notices around it.
  static Map<String, dynamic> decodeJsonObject(String output) {
    final start = output.indexOf('{');
    final end = output.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const FvmException('fvm returned no JSON');
    }
    try {
      final decoded = jsonDecode(output.substring(start, end + 1));
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException catch (error) {
      throw FvmException('fvm returned invalid JSON', details: error.message);
    }
    throw const FvmException('fvm returned unexpected JSON');
  }

  static String _tail(String text, {int maxLines = 6}) {
    final lines = text.split('\n');
    if (lines.length <= maxLines) return text;
    return lines.sublist(lines.length - maxLines).join('\n');
  }
}
