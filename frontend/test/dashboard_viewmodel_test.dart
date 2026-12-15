import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/trip_model.dart';
import 'package:frontend/viewmodels/dashboard_viewmodel.dart';

void main() {
  late DashboardViewModel vm;

  setUp(() => vm = DashboardViewModel(seedDemoData: false));
  tearDown(() => vm.dispose());

  test('rejects invalid matric numbers', () {
    expect(vm.startTrip('hall_a', '123'), StartTripResult.invalidMatric);
  });

  test('enforces independent 2 Male and 2 Female capacity limits', () {
    // Fill Male capacity (2/2)
    expect(
      vm.startTrip('hall_a', 'B23CS0001', gender: 'Male'),
      StartTripResult.started,
    );
    expect(
      vm.startTrip('hall_a', 'B23CS0002', gender: 'Male'),
      StartTripResult.started,
    );
    // 3rd Male student should be queued
    expect(
      vm.startTrip('hall_a', 'b23cs0003', gender: 'Male'),
      StartTripResult.queued,
    );

    expect(vm.isMaleFull('hall_a'), true);
    expect(vm.isFemaleFull('hall_a'), false);
    expect(vm.isFull('hall_a'), false);
    expect(vm.queue('hall_a').single.matric, 'B23CS0003');

    // Female capacity (0/2) is still free, so Female student starts immediately
    expect(
      vm.startTrip('hall_a', 'B23CS0004', gender: 'Female'),
      StartTripResult.started,
    );
    expect(vm.activeMaleCount('hall_a'), 2);
    expect(vm.activeFemaleCount('hall_a'), 1);
  });

  test('blocks duplicates and auto-approves same gender on return', () {
    vm.startTrip('hall_a', 'B23CS0001', gender: 'Male');
    vm.startTrip('hall_a', 'B23CS0002', gender: 'Male');
    vm.startTrip('hall_a', 'B23CS0003', gender: 'Female');
    vm.startTrip('hall_a', 'B23CS0004', gender: 'Female');

    // Queue 1 Male and 1 Female
    expect(
      vm.startTrip('hall_a', 'B23CS0005', gender: 'Male'),
      StartTripResult.queued,
    );
    expect(
      vm.startTrip('hall_a', 'B23CS0006', gender: 'Female'),
      StartTripResult.queued,
    );

    // Duplicate across halls is blocked
    expect(
      vm.startTrip('hall_dsi', 'B23CS0001', gender: 'Male'),
      StartTripResult.duplicate,
    );
    // Manual approveNext returns false while both Male & Female are full
    expect(vm.approveNext('hall_a'), false);

    // Returning a Female auto-approves the waiting Female (B23CS0006), not Male
    final femaleActive = vm
        .activeTrips('hall_a')
        .firstWhere((t) => t.matric == 'B23CS0003');
    final promoted = vm.returnTrip(femaleActive.id);

    expect(promoted, isNotNull);
    expect(promoted!.matric, 'B23CS0006');
    expect(promoted.gender, 'Female');
    expect(promoted.status, TripStatus.active);

    // Male student B23CS0005 remains in queue until a Male returns
    expect(vm.queue('hall_a').length, 1);
    expect(vm.queue('hall_a').single.matric, 'B23CS0005');
    expect(vm.historyFor('B23CS0003').length, 1);
  });

  test('tracks overdue acknowledgment and escalation to Chief Supervisor', () {
    vm.startTrip('hall_a', 'B23CS0010', gender: 'Male');
    final trip = vm.activeTrips('hall_a').single;

    expect(trip.isEscalated, false);
    expect(vm.escalatedTrips, isEmpty);

    vm.acknowledgeOverdueTrip(trip.id);
    expect(vm.isAcknowledged(trip.id), true);

    vm.escalateTrip(trip.id);
    expect(vm.escalatedTrips.length, 1);
    expect(vm.escalatedTrips.single.id, trip.id);
    expect(vm.escalatedTrips.single.isEscalated, true);
  });

  test('lists finished trips per hall for the History and Summary tabs', () {
    vm.startTrip('hall_a', 'B23CS0001', gender: 'Male');
    vm.startTrip('hall_a', 'B23CS0002', gender: 'Female');
    vm.returnTrip(vm.activeTrips('hall_a').first.id);

    expect(vm.returnedTrips().length, 1);
    expect(vm.returnedTrips(hallId: 'hall_a').length, 1);
    expect(vm.returnedTrips(hallId: 'hall_dsi'), isEmpty);
    expect(vm.wasOverdue(vm.returnedTrips().first), false);
  });
}