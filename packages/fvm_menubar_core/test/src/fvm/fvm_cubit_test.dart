import 'package:flutter_test/flutter_test.dart';
import 'package:fvm_menubar_core/fvm_menubar_core.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';

class _MockRepository extends Mock implements FvmRepository;

FvmSnapshot _snapshot({String? global = 'stable'}) => FvmSnapshot(
  executablePath: '/bin/fvm',
  fvmVersion: '4.0.5',
  installed: const [sdk324, sdkStable],
  globalName: global,
  releases: const [FlutterRelease(version: '3.22.0', channel: 'stable')],
);

void main() {
  late _MockRepository repository;
  late FvmCubit cubit;

  setUp(() {
    repository = _MockRepository();
    cubit = FvmCubit(repository);
  });
  tearDown(() => cubit.close());

  test('refresh publishes the snapshot', () async {
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenAnswer((_) async => _snapshot());
    await cubit.refresh();
    expect(cubit.state.status, FvmStatus.ready);
    expect(cubit.state.globalName, 'stable');
    expect(cubit.state.globalVersion, sdkStable);
    expect(cubit.state.releases, hasLength(1));
  });

  test('missing fvm is reported and clears the data', () async {
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenAnswer((_) async => _snapshot());
    await cubit.refresh();
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenThrow(const FvmNotFoundException());
    await cubit.refresh();
    expect(cubit.state.status, FvmStatus.missing);
    expect(cubit.state.installed, isEmpty);
    expect(cubit.state.globalName, isNull);
  });

  test('a failing fvm gives the failed status', () async {
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenThrow(const FvmException('boom'));
    await cubit.refresh();
    expect(cubit.state.status, FvmStatus.failed);
    expect(cubit.state.errorMessage, 'boom');
  });

  test('setGlobal shows the activity, then reloads', () async {
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenAnswer((_) async => _snapshot());
    await cubit.refresh();
    when(() => repository.setGlobal('3.24.0')).thenAnswer((_) async {});
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenAnswer((_) async => _snapshot(global: '3.24.0'));

    final states = <FvmState>[];
    final sub = cubit.stream.listen(states.add);
    await cubit.setGlobal('3.24.0');
    await sub.cancel();

    expect(
      states.first.activity,
      const FvmActivity(FvmActivityType.switching, '3.24.0'),
    );
    expect(cubit.state.activity, isNull);
    expect(cubit.state.globalName, '3.24.0');
    verify(() => repository.setGlobal('3.24.0')).called(1);
  });

  test('install failure is kept as error message', () async {
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenAnswer((_) async => _snapshot());
    await cubit.refresh();
    when(() => repository.install('9.9.9'))
        .thenThrow(const FvmException('install failed'));
    await cubit.install('9.9.9');
    expect(cubit.state.errorMessage, 'install failed');
    expect(cubit.state.activity, isNull);
    expect(cubit.state.status, FvmStatus.ready);
  });

  test('operations are ignored while another one runs', () async {
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenAnswer((_) async => _snapshot());
    await cubit.refresh();
    final gate = Future<void>.delayed(const Duration(milliseconds: 50));
    when(() => repository.install('3.22.0')).thenAnswer((_) => gate);
    final first = cubit.install('3.22.0');
    await cubit.install('3.19.0');
    await first;
    verifyNever(() => repository.install('3.19.0'));
  });

  test('operations are ignored without fvm', () async {
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenThrow(const FvmNotFoundException());
    await cubit.refresh();
    await cubit.setGlobal('stable');
    verifyNever(() => repository.setGlobal(any()));
  });

  test('refresh calls that overlap are merged', () async {
    var calls = 0;
    when(() => repository.load(includeReleases: any(named: 'includeReleases')))
        .thenAnswer((_) async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return _snapshot();
        });
    await Future.wait([cubit.refresh(), cubit.refresh(), cubit.refresh()]);
    expect(calls, 2);
  });
}
