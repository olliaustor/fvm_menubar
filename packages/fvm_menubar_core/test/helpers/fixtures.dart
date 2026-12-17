import 'package:fvm_menubar_core/fvm_menubar_core.dart';

const installedJson = '''
Notice: a new fvm version is available
{
  "size": "1 GB",
  "versions": [
    {"name": "3.24.0", "directory": "/h/fvm/versions/3.24.0",
     "flutterSdkVersion": "3.24.0", "dartSdkVersion": "3.5.0",
     "releaseChannel": "stable"},
    {"name": "stable", "directory": "/h/fvm/versions/stable",
     "flutterSdkVersion": "3.50.2", "dartSdkVersion": "3.14.2",
     "releaseChannel": "stable"}
  ],
  "projects": [], "unreferencedVersions": []
}
''';

const contextJson = '''
{"context": {"globalCacheLink": "/h/fvm/default"}}
''';

const releasesJson = '''
{
  "channels": {},
  "versions": [
    {"version": "3.24.0", "channel": "stable", "release_date": "2024-08-01T00:00:00Z"},
    {"version": "3.22.0", "channel": "stable", "release_date": "2024-05-01T00:00:00Z"},
    {"version": "3.25.0-1.0.pre", "channel": "beta", "release_date": "2024-09-01T00:00:00Z"},
    {"version": "v1.0.0", "channel": "dev", "release_date": "2019-01-01T00:00:00Z"}
  ]
}
''';

const sdk324 = InstalledVersion(
  name: '3.24.0',
  directory: '/h/fvm/versions/3.24.0',
  flutterVersion: '3.24.0',
  dartVersion: '3.5.0',
);
const sdkStable = InstalledVersion(
  name: 'stable',
  directory: '/h/fvm/versions/stable',
  flutterVersion: '3.50.2',
  dartVersion: '3.14.2',
);
