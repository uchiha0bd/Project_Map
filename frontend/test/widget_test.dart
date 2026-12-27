import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/viewmodels/dashboard_viewmodel.dart';

void main() {
  test('formats trip duration correctly', () {
    expect(
      DashboardViewModel.formatDuration(const Duration(minutes: 6)),
      '06:00',
    );

    expect(
      DashboardViewModel.formatDuration(const Duration(minutes: 2, seconds: 9)),
      '02:09',
    );
  });
}
