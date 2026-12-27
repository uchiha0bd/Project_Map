import 'package:flutter/material.dart';

import '../../models/trip_model.dart';
import '../../utils/layout.dart';

class OverdueAlertModalDialog extends StatelessWidget {
  final TripModel trip;
  final String hallName;
  final VoidCallback onMarkReturned;
  final VoidCallback onAcknowledge;
  final VoidCallback onEscalate;

  const OverdueAlertModalDialog({
    super.key,
    required this.trip,
    required this.hallName,
    required this.onMarkReturned,
    required this.onAcknowledge,
    required this.onEscalate,
  });

  @override
  Widget build(BuildContext context) {
    final elapsed = trip.elapsed(DateTime.now());
    final minutes = elapsed.inMinutes;
    final seconds = elapsed.inSeconds % 60;

    // In landscape: drop the large icon and put the buttons side by side.
    final short = isShortScreen(context);

    return AlertDialog(
      scrollable: true,
      insetPadding: EdgeInsets.symmetric(
        horizontal: 40,
        vertical: short ? 12 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      icon: short
          ? null
          : const Icon(
              Icons.warning_amber_rounded,
              color: Colors.red,
              size: 42,
            ),
      title: const Text(
        'Overdue Student Alert',
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'A student has exceeded the allowed washroom trip duration.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          _detailRow('Student ID', trip.matric),
          _detailRow('Hall', hallName),
          _detailRow(
            'Time Elapsed',
            '${minutes}m ${seconds}s',
          ),
          const SizedBox(height: 12),
          const Text(
            'Please verify the student’s status.',
            style: TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        SizedBox(
          width: short ? null : double.infinity,
          child: ElevatedButton.icon(
            onPressed: () {
              onMarkReturned();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Mark as Returned'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
          ),
        ),
        SizedBox(
          width: short ? null : double.infinity,
          child: OutlinedButton(
            onPressed: () {
              onAcknowledge();
              Navigator.of(context).pop();
            },
            child: const Text('Acknowledge Alert'),
          ),
        ),
        SizedBox(
          width: short ? null : double.infinity,
          child: ElevatedButton.icon(
            onPressed: () {
              onEscalate();
              Navigator.of(context).pop('escalated');
            },
            icon: const Icon(Icons.priority_high),
            label: const Text('Escalate to Chief Supervisor'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.grey),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
