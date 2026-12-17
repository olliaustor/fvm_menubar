import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';

void main() {
  test('channels first, then numbers newest first', () {
    final names = ['3.9.0', 'stable', '3.24.1', 'beta', '3.24.0', 'v3.10.0']
      ..sort(compareSdkNames);
    expect(names, ['beta', 'stable', '3.24.1', '3.24.0', 'v3.10.0', '3.9.0']);
  });
}
