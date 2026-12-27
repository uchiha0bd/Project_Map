import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/viewmodels/dashboard_viewmodel.dart';

void main() {
  late DashboardViewModel vm;

  setUp(() {
    vm = DashboardViewModel(seedDemoData: false, enableFirestoreSync: false);
  });

  tearDown(() => vm.dispose());

  test('rejects invalid matric numbers', () {
    expect(
      vm.startTrip('hall_a', '123', gender: 'male'),
      StartTripResult.invalidMatric,
    );
  });

  test('enforces separate male and female capacities', () {
    expect(
      vm.startTrip('hall_a', 'B23CS0001', gender: 'male'),
      StartTripResult.started,
    );
    expect(
      vm.startTrip('hall_a', 'B23CS0002', gender: 'male'),
      StartTripResult.started,
    );

    expect(
      vm.startTrip('hall_a', 'B23CS0003', gender: 'male'),
      StartTripResult.queued,
    );

    expect(
      vm.startTrip('hall_a', 'B23CS0004', gender: 'female'),
      StartTripResult.started,
    );
    expect(
      vm.startTrip('hall_a', 'B23CS0005', gender: 'female'),
      StartTripResult.started,
    );
    expect(
      vm.startTrip('hall_a', 'B23CS0006', gender: 'female'),
      StartTripResult.queued,
    );

    expect(vm.activeGenderCount('hall_a', 'male'), 2);
    expect(vm.activeGenderCount('hall_a', 'female'), 2);
    expect(vm.isGenderFull('hall_a', 'male'), true);
    expect(vm.isGenderFull('hall_a', 'female'), true);
    expect(vm.queue('hall_a').length, 2);
  });

  test('blocks duplicates and approves a queued student after a return', () {
    vm.startTrip('hall_a', 'B23CS0001', gender: 'male');
    vm.startTrip('hall_a', 'B23CS0002', gender: 'male');
    vm.startTrip('hall_a', 'B23CS0003', gender: 'male');

    expect(
      vm.startTrip('hall_dsi', 'B23CS0001', gender: 'female'),
      StartTripResult.duplicate,
    );

    final queuedTrip = vm.queue('hall_a').single;
    expect(vm.approveQueuedTrip('hall_a', queuedTrip.id), false);

    vm.returnTrip(vm.activeTrips('hall_a').first.id);

    expect(vm.approveQueuedTrip('hall_a', queuedTrip.id), true);
    expect(vm.queue('hall_a'), isEmpty);
    expect(vm.historyFor('B23CS0001').length, 1);
  });

  test('lists finished trips per hall for the History and Summary tabs', () {
    vm.startTrip('hall_a', 'B23CS0001', gender: 'male');
    vm.startTrip('hall_a', 'B23CS0002', gender: 'female');

    vm.returnTrip(vm.activeTrips('hall_a').first.id);

    expect(vm.returnedTrips().length, 1);
    expect(vm.returnedTrips(hallId: 'hall_a').length, 1);
    expect(vm.returnedTrips(hallId: 'hall_dsi'), isEmpty);
    expect(vm.wasOverdue(vm.returnedTrips().first), false);
  });
}
