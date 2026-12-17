import 'dart:math' as math;

final RegExp _numericPrefix = RegExp(r'^v?(\d+(?:\.\d+)*)');

List<int>? _parts(String name) {
  final match = _numericPrefix.firstMatch(name);
  if (match == null) return null;
  return match.group(1)!.split('.').map(int.parse).toList();
}

/// Whether [name] starts with a version number (so it is not a channel).
bool hasNumericVersion(String name) => _parts(name) != null;

/// Orders SDK names for display: channels (`stable`, `beta`, …) first and
/// alphabetically, then numbered versions with the newest first.
int compareSdkNames(String a, String b) {
  final partsA = _parts(a);
  final partsB = _parts(b);
  if (partsA == null && partsB == null) return a.compareTo(b);
  if (partsA == null) return -1;
  if (partsB == null) return 1;
  final length = math.max(partsA.length, partsB.length);
  for (var i = 0; i < length; i++) {
    final x = i < partsA.length ? partsA[i] : 0;
    final y = i < partsB.length ? partsB[i] : 0;
    if (x != y) return y.compareTo(x);
  }
  return a.compareTo(b);
}
