import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/trip_model.dart';
import '../../viewmodels/chat_viewmodel.dart';
import '../../viewmodels/dashboard_viewmodel.dart';

class InvigilatorWidgets {
  /// Human Intervention Bottom Sheet for Active Timers
  static void showTimerInterventionSheet(BuildContext context, TripModel trip) {
    HapticFeedback.mediumImpact();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => Consumer<DashboardViewModel>(
        builder: (ctx, dash, _) {
          final allActive = dash.activeTrips(trip.hallId);
          final matching = allActive.where((t) => t.id == trip.id);
          final currentTrip = matching.isNotEmpty ? matching.first : trip;
          final elapsedText = DashboardViewModel.formatDuration(
            dash.elapsed(currentTrip),
          );
          final isActive = currentTrip.status == TripStatus.active;

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'HUMAN INTERVENTION',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Student ${currentTrip.matric}  •  Elapsed $elapsedText',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  currentTrip.isPaused
                      ? 'Timer is currently PAUSED  •  Limit: ${currentTrip.allowedTripMinutes} min'
                      : 'Permitted limit: ${currentTrip.allowedTripMinutes} min',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: currentTrip.isPaused
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: currentTrip.isPaused
                        ? Colors.amber[800]
                        : Colors.grey,
                  ),
                ),
                const SizedBox(height: 20),

                if (isActive) ...[
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        dash.togglePauseTrip(currentTrip.id);
                        Navigator.pop(sheetCtx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              currentTrip.isPaused
                                  ? 'Resumed timer for ${currentTrip.matric}.'
                                  : 'Paused timer for ${currentTrip.matric}.',
                            ),
                            backgroundColor: currentTrip.isPaused
                                ? Colors.green[700]
                                : Colors.amber[800],
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: currentTrip.isPaused
                            ? Colors.green[700]
                            : const Color(0xFFF59E0B),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: Icon(
                        currentTrip.isPaused
                            ? Icons.play_circle_outline
                            : Icons.pause_circle_outline,
                      ),
                      label: Text(
                        currentTrip.isPaused ? 'Resume Timer' : 'Pause Timer',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        dash.extendTrip(currentTrip.id, extraMinutes: 2);
                        Navigator.pop(sheetCtx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Extended ${currentTrip.matric} limit by +2 minutes.',
                            ),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F172A),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.more_time),
                      label: const Text(
                        'Extend (+2 mins)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      dash.returnTrip(currentTrip.id);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Force ended and marked ${currentTrip.matric} as returned.',
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F172A),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text(
                      'Force End & Mark Returned',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Emergency SOS Confirmation Dialog
  static Future<void> confirmSOS({
    required BuildContext context,
    required String invigilatorUid,
    required String invigilatorName,
    required String hallName,
  }) async {
    const categories = [
      'Medical emergency',
      'Student missing / unaccounted for',
      'Student washroom-trip incident',
      'Assistance required',
    ];

    String selectedCategory = categories.first;

    final category = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.sos, color: Colors.red),
                  SizedBox(width: 8),
                  Text('Emergency SOS'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Select the emergency category:'),
                  const SizedBox(height: 12),
                  ...categories.map((item) {
                    final isSelected = selectedCategory == item;
                    return InkWell(
                      onTap: () =>
                          setDialogState(() => selectedCategory = item),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Icon(
                              isSelected
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              size: 20,
                              color: isSelected ? Colors.red : Colors.grey,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () =>
                      Navigator.pop(dialogContext, selectedCategory),
                  child: const Text('Send SOS'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!context.mounted || category == null) return;

    HapticFeedback.heavyImpact();

    final chat = context.read<ChatViewModel>();
    final thread = chat.threadFor(invigilatorUid);

    if (thread == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chat is not ready. Please try again.')),
      );
      return;
    }

    final timestamp = DateTime.now().toLocal();
    final message = [
      'EMERGENCY SOS',
      'Category: $category',
      'Invigilator: $invigilatorName',
      'Hall: $hallName',
      'Time: $timestamp',
    ].join('\n');

    try {
      await chat.sendSOS(thread: thread, text: message);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Emergency SOS sent to Chief Supervisor.'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send SOS: $error'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

/// Overdue Alert Dialog Widget
class OverdueAlertDialog extends StatefulWidget {
  final TripModel trip;
  final DashboardViewModel dashboard;
  final VoidCallback onReturned;

  const OverdueAlertDialog({
    super.key,
    required this.trip,
    required this.dashboard,
    required this.onReturned,
  });

  @override
  State<OverdueAlertDialog> createState() => _OverdueAlertDialogState();
}

class _OverdueAlertDialogState extends State<OverdueAlertDialog> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _countdown(Duration duration) {
    final seconds = duration.inSeconds;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = widget.dashboard.elapsed(widget.trip);
    final remaining = widget.dashboard.graceRemaining(widget.trip);

    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      icon: const Icon(
        Icons.warning_amber_rounded,
        color: Colors.red,
        size: 48,
      ),
      title: const Text(
        'OVERDUE TRIP ALERT',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(
            child: Text(
              'A student has exceeded the allowed washroom duration.',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Student: ${widget.trip.matric}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text('Elapsed time: ${DashboardViewModel.formatDuration(elapsed)}'),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                const Text(
                  'GRACE PERIOD REMAINING',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _countdown(remaining),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Please physically check the washroom and confirm the student has returned.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Dismiss'),
        ),
        ElevatedButton(
          onPressed: widget.onReturned,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          child: const Text('Mark Returned'),
        ),
      ],
    );
  }
}
