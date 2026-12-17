import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';

void main() {
  test('the core package is wired into the windows app', () {
    expect(runFvmMenubar, isA<Function>());
  });
}
