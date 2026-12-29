import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/exam_session_model.dart';
import '../models/hall_model.dart';
import '../utils/layout.dart';
import '../viewmodels/dashboard_viewmodel.dart';
import '../viewmodels/exam_session_viewmodel.dart';
import 'profile_view.dart';
import 'widgets/create_exam_session_dialog.dart';

class ChiefDashboardView extends StatefulWidget {
  const ChiefDashboardView({super.key});

  @override
  State<ChiefDashboardView> createState() => _ChiefDashboardViewState();
}

class _ChiefDashboardViewState extends State<ChiefDashboardView> {
  Future<void> _showCreateHallAndSessionDialog(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);

    final result = await showDialog<bool>(
      context: context,
      builder: (_) => const CreateExamSessionDialog(),
    );

    if (!mounted || result != true) return;

    messenger.showSnackBar(
      const SnackBar(
        content: Text('Hall and exam session created successfully!'),
        backgroundColor: Colors.green,
      ),
    );
  }

  /// Long-Press Action: Opens Venue Details bottom sheet with Edit & Delete controls.
  void _showVenueDetailsSheet(BuildContext context, HallModel hall) {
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
          final currentHall = dash.hallById(hall.id) ?? hall;
          final active = dash.activeTrips(currentHall.id);
          final queue = dash.queue(currentHall.id);
          final maleOut = dash.activeGenderCount(currentHall.id, 'male');
          final femaleOut = dash.activeGenderCount(currentHall.id, 'female');
          final overdue = dash.overdueCount(currentHall.id);

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                  'VENUE DETAILS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  currentHall.name,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      _detailRow(
                        'Max Capacity',
                        '${currentHall.maxCapacity} students',
                      ),
                      const Divider(height: 16),
                      _detailRow(
                        'Students Out',
                        '${active.length} / ${currentHall.maxCapacity}',
                      ),
                      const Divider(height: 16),
                      _detailRow(
                        'Gender Split',
                        'Male: $maleOut/2  •  Female: $femaleOut/2',
                      ),
                      const Divider(height: 16),
                      _detailRow('Waiting Queue', '${queue.length} student(s)'),
                      if (overdue > 0) ...[
                        const Divider(height: 16),
                        _detailRow(
                          'Overdue Alerts',
                          '$overdue overdue',
                          valueColor: Colors.red[700],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _showEditHallDialog(context, currentHall);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit Venue'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _confirmDeleteHall(context, currentHall);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red[700],
                          side: BorderSide(color: Colors.red[300]!),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Delete Venue'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _detailRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey)),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: valueColor ?? const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  void _showEditHallDialog(BuildContext context, HallModel hall) {
    final nameController = TextEditingController(text: hall.name);
    final capacityController = TextEditingController(
      text: hall.maxCapacity.toString(),
    );
    final messenger = ScaffoldMessenger.of(context);
    final dash = context.read<DashboardViewModel>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Edit Venue',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Hall Name / Venue',
                prefixIcon: Icon(Icons.meeting_room_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: capacityController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Max Capacity',
                prefixIcon: Icon(Icons.people_outline),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = nameController.text.trim();
              final capacity =
                  int.tryParse(capacityController.text.trim()) ?? 0;

              if (name.isEmpty) {
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Please enter a hall name.'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
              if (capacity <= 0) {
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Max capacity must be at least 1.'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }

              Navigator.pop(ctx);
              await dash.updateHall(
                hallId: hall.id,
                name: name,
                maxCapacity: capacity,
              );

              messenger.showSnackBar(
                SnackBar(
                  backgroundColor: Colors.green[800],
                  content: Text('Updated "$name" successfully!'),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
            ),
            child: const Text('Save Changes'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteHall(BuildContext context, HallModel hall) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text('Remove Hall?'),
        content: Text(
          'Are you sure you want to remove "${hall.name}"? '
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              final scaffoldMessenger = ScaffoldMessenger.of(context);
              final dash = context.read<DashboardViewModel>();

              Navigator.pop(ctx);
              dash.deleteHall(hall.id);

              scaffoldMessenger.showSnackBar(
                SnackBar(
                  backgroundColor: Colors.red[800],
                  content: Text('Removed "${hall.name}".'),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red[700],
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dash = context.watch<DashboardViewModel>();
    final sessionVM = context.watch<ExamSessionViewModel>();

    final halls = dash.halls;
    final sessions = sessionVM.sessions;

    // Only display upcoming and ongoing exam sessions.
    final displayedSessions = sessions
        .where((session) => session.status != ExamSessionStatus.completed)
        .toList();

    // Track which halls currently have an upcoming/ongoing session.
    final activeHallIds = displayedSessions
        .map((session) => session.hallId)
        .toSet();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'UTM Counter',
              style: TextStyle(
                color: Color(0xFF0F172A),
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            Text(
              'CHIEF SUPERVISOR / ALL VENUES',
              style: TextStyle(color: Colors.grey, fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Add Hall & Session',
            icon: const Icon(
              Icons.add_business_outlined,
              color: Color(0xFF0F172A),
            ),
            onPressed: sessionVM.isCreating
                ? null
                : () => _showCreateHallAndSessionDialog(context),
          ),
          IconButton(
            tooltip: 'My profile',
            icon: const Icon(
              Icons.account_circle_outlined,
              color: Color(0xFF0F172A),
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfileView()),
            ),
          ),
        ],
      ),
      floatingActionButton: isShortScreen(context)
          ? null
          : FloatingActionButton.extended(
              onPressed: sessionVM.isCreating
                  ? null
                  : () => _showCreateHallAndSessionDialog(context),
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Add Hall & Session'),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Dashboard statistics.
          Row(
            children: [
              _statTile('Out now', dash.totalActive, const Color(0xFF0F172A)),
              const SizedBox(width: 10),
              _statTile('In queue', dash.totalQueued, Colors.amber[800]!),
              const SizedBox(width: 10),
              _statTile('Overdue', dash.totalOverdue, Colors.red[700]!),
            ],
          ),
          const SizedBox(height: 24),

          // Chief's upcoming and ongoing exam sessions.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Upcoming & Ongoing Sessions',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: sessionVM.isCreating
                    ? null
                    : () => _showCreateHallAndSessionDialog(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Hall & Session'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (sessionVM.isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              ),
            )
          else if (sessionVM.errorMessage != null)
            Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  sessionVM.errorMessage!,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            )
          else if (displayedSessions.isEmpty)
            const Card(
              elevation: 0,
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'No upcoming or ongoing exam sessions.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ),
            )
          else
            for (final session in displayedSessions)
              _buildSessionCard(session, halls),

          const SizedBox(height: 24),

          // All Exam Halls (supports Long-Press for details, edit & delete).
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'All Exam Halls',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Text(
                '${halls.length} Total Venues',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          if (halls.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Tip: Touch & hold any hall card for details, edit, or delete.',
                style: TextStyle(fontSize: 11, color: Colors.blueGrey),
              ),
            ),
          const SizedBox(height: 12),

          if (halls.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.meeting_room_outlined,
                      size: 64,
                      color: Colors.grey[400],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No Exam Halls Yet',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Create a hall together with its exam session.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () => _showCreateHallAndSessionDialog(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('Create First Hall & Session'),
                    ),
                  ],
                ),
              ),
            )
          else
            for (final hall in halls)
              _buildHallCard(
                context,
                dash,
                hall,
                hasSession: activeHallIds.contains(hall.id),
              ),

          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildSessionCard(ExamSessionModel session, List<HallModel> halls) {
    final matchingHalls = halls.where((hall) => hall.id == session.hallId);

    final hallName = matchingHalls.isEmpty
        ? 'Unknown Hall'
        : matchingHalls.first.name;

    final status = session.status;

    final statusColor = switch (status) {
      ExamSessionStatus.scheduled => Colors.blue,
      ExamSessionStatus.ongoing => Colors.green,
      ExamSessionStatus.completed => Colors.grey,
    };

    String formatDate(DateTime date) {
      return '${date.day.toString().padLeft(2, '0')}/'
          '${date.month.toString().padLeft(2, '0')}/'
          '${date.year}';
    }

    String formatTime(DateTime date) {
      final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';

      return '$hour:$minute $period';
    }

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    session.subject,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status.name.toUpperCase(),
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(hallName, style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 6),
            Text(
              '${formatDate(session.startAt)} · '
              '${formatTime(session.startAt)} - '
              '${formatTime(session.endAt)}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 6),
            Text(
              '${session.invigilatorUids.length} assigned invigilator(s)',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statTile(String label, int value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHallCard(
    BuildContext context,
    DashboardViewModel dash,
    HallModel hall, {
    required bool hasSession,
  }) {
    final active = dash.activeCount(hall.id);
    final queued = dash.queue(hall.id).length;
    final overdue = dash.overdueCount(hall.id);
    final isFull = dash.isFull(hall.id);

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isFull ? const Color(0xFFFECACA) : const Color(0xFFE2E8F0),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onLongPress: () => _showVenueDetailsSheet(context, hall),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            hall.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: hasSession
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            hasSession ? 'In Session' : 'No Session',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: hasSession
                                  ? const Color(0xFF15803D)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove Hall',
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.redAccent,
                      size: 20,
                    ),
                    onPressed: () => _confirmDeleteHall(context, hall),
                  ),
                ],
              ),
              Text(
                'Max: ${hall.maxCapacity} Students at once',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isFull
                      ? const Color(0xFFFEF2F2)
                      : const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$active / ${hall.maxCapacity}',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: isFull
                            ? const Color(0xFFB91C1C)
                            : const Color(0xFF15803D),
                      ),
                    ),
                    Text(
                      isFull
                          ? 'FULL ($queued in Queue)'
                          : '${hall.maxCapacity - active} Available',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isFull
                            ? const Color(0xFFB91C1C)
                            : const Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ),
              if (overdue > 0) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '$overdue overdue',
                    style: TextStyle(
                      color: Colors.red[700],
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => _inspectHall(context, hall),
                  child: const Text('Inspect Hall'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _inspectHall(BuildContext context, HallModel hall) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => Consumer<DashboardViewModel>(
        builder: (context, dash, _) {
          final active = dash.activeTrips(hall.id);
          final queue = dash.queue(hall.id);

          return Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    MediaQuery.of(context).size.height *
                    (isShortScreen(context) ? 0.85 : 0.7),
              ),
              child: ListView(
                shrinkWrap: true,
                children: [
                  Text(
                    hall.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Students out (${active.length})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (active.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('None', style: TextStyle(color: Colors.grey)),
                    ),
                  ...active.map((trip) {
                    final overdue = dash.isOverdue(trip);

                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(trip.matric),
                      trailing: Text(
                        DashboardViewModel.formatDuration(dash.elapsed(trip)),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: overdue ? Colors.red : Colors.green[800],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  Text(
                    'Waiting queue (${queue.length})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (queue.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Empty',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  for (var i = 0; i < queue.length; i++)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Text(
                        '#${i + 1}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                      title: Text(queue[i].matric),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
