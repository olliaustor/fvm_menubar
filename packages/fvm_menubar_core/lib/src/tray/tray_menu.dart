import 'package:fvm_menubar_core/src/fvm/fvm_state.dart';
import 'package:fvm_menubar_core/src/fvm/models.dart';
import 'package:fvm_menubar_core/src/fvm/version_compare.dart';

/// Platform independent description of the tray menu. [buildTrayMenu] creates
/// it from the state, the tray controller turns it into a native menu.
sealed class TrayMenuEntry {
  const new();
}

/// A clickable (or purely informational, if disabled) entry.
class TrayMenuItem extends TrayMenuEntry {
  /// Creates a [TrayMenuItem]. A non-null [checked] makes it a check item.
  const new({
    required this.label,
    this.subtitle,
    this.badge,
    this.onSelected,
    this.checked,
    this.enabled = true,
  });

  /// Text of the entry.
  final String label;

  /// Second, smaller line below [label].
  final String? subtitle;

  /// Short text shown as a pill at the right edge.
  final String? badge;

  /// Called when the entry is clicked.
  final void Function()? onSelected;

  /// Check mark state, or `null` for an entry without check mark.
  final bool? checked;

  /// Whether the entry can be clicked.
  final bool enabled;
}

/// The two-line heading at the top of the menu.
class TrayMenuHeader extends TrayMenuEntry {
  /// Creates a [TrayMenuHeader].
  const new({required this.title, this.subtitle, this.badge});

  /// First line.
  final String title;

  /// Second line.
  final String? subtitle;

  /// Green pill at the right edge, e.g. "3.51.0 available".
  final String? badge;
}

/// A small caption above a group of entries.
class TrayMenuSection extends TrayMenuEntry {
  /// Creates a [TrayMenuSection].
  const new(this.label);

  /// Text of the caption.
  final String label;
}

/// A horizontal line.
class TrayMenuSeparator extends TrayMenuEntry {
  /// Creates a [TrayMenuSeparator].
  const new();
}

/// An entry that opens a submenu.
class TrayMenuSubmenu extends TrayMenuEntry {
  /// Creates a [TrayMenuSubmenu].
  const new({required this.label, required this.entries, this.enabled = true});

  /// Text of the entry.
  final String label;

  /// The entries of the submenu.
  final List<TrayMenuEntry> entries;

  /// Whether the submenu can be opened.
  final bool enabled;
}

/// What the menu entries do.
class TrayMenuActions {
  /// Creates [TrayMenuActions].
  const new({
    required this.onActivate,
    required this.onInstall,
    required this.onRefresh,
    required this.onOpenSettings,
    required this.onQuit,
  });

  /// Make an installed SDK the global one.
  final void Function(String name) onActivate;

  /// Download an SDK.
  final void Function(String version) onInstall;

  /// Query fvm again.
  final void Function() onRefresh;

  /// Open the settings window.
  final void Function() onOpenSettings;

  /// Quit the app.
  final void Function() onQuit;
}

/// Channels that can be installed by name, in display order.
const installableChannels = ['stable', 'beta', 'master'];

/// Release lists longer than this are grouped by minor version.
const maxFlatReleases = 25;

/// Channels whose numbered releases are listed under "Available".
const releaseChannels = ['stable', 'beta', 'dev'];

/// Builds the tray menu for [state]:
///
/// ```text
/// Flutter 3.24.0                   (global version, title)
/// Dart 3.5.0                       (subtitle)
/// ─────────────
/// INSTALLED VERSIONS               (section header)
/// ✓ 3.24.0           [Active]      (second line: Flutter · Dart)
///   stable
/// ─────────────
/// Install Version ▸  stable, beta, master, Stable releases ▸ …
/// ─────────────
/// Refresh
/// Settings…
/// Quit FVM Menubar
/// ```
///
/// While an operation runs, or after one failed, one disabled status line is
/// added below the header.
List<TrayMenuEntry> buildTrayMenu(FvmState state, TrayMenuActions actions) {
  final usable = state.status == FvmStatus.ready;
  final status = _statusLine(state);
  final (title, subtitle) = _header(state);
  final update = state.availableUpdate;
  return [
    TrayMenuHeader(
      title: title,
      subtitle: subtitle,
      badge: update == null ? null : '$update available',
    ),
    if (status != null) TrayMenuItem(label: status, enabled: false),
    const TrayMenuSeparator(),
    const TrayMenuSection(installedHeader),
    ..._installedEntries(state, actions),
    const TrayMenuSeparator(),
    TrayMenuSubmenu(
      label: 'Install Version',
      enabled: usable,
      entries: _availableEntries(state, actions),
    ),
    const TrayMenuSeparator(),
    TrayMenuItem(label: 'Refresh', onSelected: actions.onRefresh),
    TrayMenuItem(label: 'Settings…', onSelected: actions.onOpenSettings),
    TrayMenuItem(label: 'Quit FVM Menubar', onSelected: actions.onQuit),
  ];
}

/// Label of the section that lists the installed SDKs.
const installedHeader = 'Installed versions';

/// Title and optional subtitle (the Dart version) of the menu header.
(String, String?) _header(FvmState state) {
  final global = state.globalVersion;
  if (state.status == FvmStatus.ready && global != null ||
      state.status == FvmStatus.failed && global != null) {
    final dart = global.dartVersion;
    return (
      'Flutter ${global.flutterVersion ?? global.name}',
      dart == null ? null : 'Dart $dart',
    );
  }
  return (_globalLabel(state), null);
}

/// Tooltip of the tray icon.
String trayTooltip(FvmState state) {
  final status = _statusLine(state);
  final update = state.availableUpdate;
  return [
    'FVM · ${_globalLabel(state)}',
    if (update != null) 'Update available: $update',
    ?status,
  ].join('\n');
}

String _globalLabel(FvmState state) {
  switch (state.status) {
    case FvmStatus.checking:
      return 'Checking fvm …';
    case FvmStatus.missing:
      return 'fvm not found';
    case FvmStatus.failed:
      final global = state.globalVersion;
      return global == null ? 'fvm failed' : _describe(global);
    case FvmStatus.ready:
      final global = state.globalVersion;
      return global == null ? 'No global version set' : _describe(global);
  }
}

String _describe(InstalledVersion version) {
  final flutter = version.flutterVersion ?? version.name;
  final dart = version.dartVersion;
  return dart == null ? 'Flutter $flutter' : 'Flutter $flutter · Dart $dart';
}

String? _statusLine(FvmState state) {
  final activity = state.activity;
  if (activity != null) {
    return switch (activity.type) {
      FvmActivityType.installing => 'Installing ${activity.version} …',
      FvmActivityType.switching => 'Switching to ${activity.version} …',
    };
  }
  final error = state.errorMessage;
  if (error != null && error.isNotEmpty) {
    final firstLine = error.split('\n').first;
    final short = firstLine.length > 70
        ? '${firstLine.substring(0, 69)}…'
        : firstLine;
    return 'Error: $short';
  }
  return null;
}

List<TrayMenuEntry> _installedEntries(FvmState state, TrayMenuActions actions) {
  if (state.installed.isEmpty) {
    return const [TrayMenuItem(label: 'No versions installed', enabled: false)];
  }
  final sorted = [...state.installed]
    ..sort((a, b) => compareSdkNames(a.name, b.name));
  return [
    for (final version in sorted)
      TrayMenuItem(
        label: version.name,
        subtitle: _installedSubtitle(version),
        badge: version.name == state.globalName ? 'Active' : null,
        // Every entry is a check item so the labels line up; only the global
        // version carries a check mark.
        checked: version.name == state.globalName,
        enabled: state.status == FvmStatus.ready && !state.isBusy,
        onSelected: () => actions.onActivate(version.name),
      ),
  ];
}

String? _installedSubtitle(InstalledVersion version) {
  final flutter = version.flutterVersion;
  final dart = version.dartVersion;
  return [
    if (flutter != null) 'Flutter $flutter',
    if (dart != null) 'Dart $dart',
  ].join(' · ').nullIfEmpty;
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

List<TrayMenuEntry> _availableEntries(FvmState state, TrayMenuActions actions) {
  final enabled = !state.isBusy;
  final installedNames = {for (final v in state.installed) v.name};
  final installedVersions = {
    for (final v in state.installed) _baseVersion(v.name),
  };

  final channels = [
    for (final channel in installableChannels)
      if (!installedNames.contains(channel))
        TrayMenuItem(
          label: channel,
          enabled: enabled,
          onSelected: () => actions.onInstall(channel),
        ),
  ];

  final byChannel = <String, List<FlutterRelease>>{};
  for (final release in state.releases) {
    if (installedVersions.contains(release.normalizedVersion)) continue;
    byChannel.putIfAbsent(release.channel, () => []).add(release);
  }
  final groups = <TrayMenuEntry>[];
  for (final channel in releaseChannels) {
    final releases = byChannel[channel];
    if (releases == null || releases.isEmpty) continue;
    releases.sort(_newestFirst);
    TrayMenuItem toItem(FlutterRelease release) => TrayMenuItem(
      label: release.normalizedVersion,
      subtitle: release.dartVersion == null
          ? null
          : 'Dart ${release.dartVersion}',
      enabled: enabled,
      onSelected: () => actions.onInstall(release.normalizedVersion),
    );
    // Hundreds of releases would make an unusable menu, so long lists are
    // grouped by minor version ("3.24.x").
    final List<TrayMenuEntry> children;
    if (releases.length <= maxFlatReleases) {
      children = [for (final release in releases) toItem(release)];
    } else {
      final byMinor = <String, List<FlutterRelease>>{};
      for (final release in releases) {
        byMinor.putIfAbsent(_minorKey(release), () => []).add(release);
      }
      children = [
        for (final entry in byMinor.entries)
          TrayMenuSubmenu(
            label: entry.key,
            entries: [for (final release in entry.value) toItem(release)],
          ),
      ];
    }
    groups.add(
      TrayMenuSubmenu(
        label: '${channel[0].toUpperCase()}${channel.substring(1)} releases',
        entries: children,
      ),
    );
  }

  final entries = <TrayMenuEntry>[
    ...channels,
    if (channels.isNotEmpty && groups.isNotEmpty) const TrayMenuSeparator(),
    ...groups,
  ];
  if (entries.isNotEmpty) return entries;
  return [
    TrayMenuItem(
      label: state.releases.isEmpty
          ? 'Release list not loaded'
          : 'Everything is installed',
      enabled: false,
    ),
  ];
}

String _minorKey(FlutterRelease release) {
  final parts = release.normalizedVersion.split(RegExp('[.-]'));
  return parts.length < 2
      ? release.normalizedVersion
      : '${parts[0]}.${parts[1]}.x';
}

String _baseVersion(String name) {
  final base = name.split('@').first;
  return base.startsWith('v') ? base.substring(1) : base;
}

int _newestFirst(FlutterRelease a, FlutterRelease b) {
  final dateA = a.releaseDate;
  final dateB = b.releaseDate;
  if (dateA != null && dateB != null) {
    final byDate = dateB.compareTo(dateA);
    if (byDate != 0) return byDate;
  }
  if (dateA == null && dateB != null) return 1;
  if (dateA != null && dateB == null) return -1;
  return compareSdkNames(a.version, b.version);
}
