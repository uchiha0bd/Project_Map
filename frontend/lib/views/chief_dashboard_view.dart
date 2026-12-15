import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/exam_session_model.dart';
import '../models/hall_model.dart';
import '../models/trip_model.dart';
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
    final escalated = dash.escalatedTrips;

    // Only display upcoming and ongoing exam sessions.
    final displayedSessions = sessions
        .where((session) => session.status != ExamSessionStatus.completed)
        .toList();

    // Only display halls associated with upcoming or ongoing sessions.
    final activeHallIds = displayedSessions
        .map((session) => session.hallId)
        .toSet();

    final displayedHalls = halls
        .where((hall) => activeHallIds.contains(hall.id))
        .toList();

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
      floatingActionButton: FloatingActionButton.extended(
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

          // Urgent Escalation Alert Banner (when grace period expires or staff escalates).
          if (escalated.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildEscalationBanner(context, dash, escalated),
          ],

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

          // Physical exam halls associated with active sessions.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Active Exam Halls',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Text(
                '${displayedHalls.length} Active Venues',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (displayedHalls.isEmpty)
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
                      'No Active Exam Halls',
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
            for (final hall in displayedHalls)
              _buildHallCard(context, dash, hall),

          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildEscalationBanner(
    BuildContext context,
    DashboardViewModel dash,
    List<TripModel> escalated,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade300, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notification_important,
                color: Colors.red.shade800,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'URGENT ESCALATION (${escalated.length})',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.red.shade900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Immediate supervisor intervention required for unresolved overdue trip(s).',
            style: TextStyle(fontSize: 12, color: Colors.red.shade800),
          ),
          const SizedBox(height: 10),
          for (final trip in escalated) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              trip.matric,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildGenderBadge(trip.gender),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${dash.hallById(trip.hallId)?.name ?? 'Unknown Hall'} · '
                          'Outside: ${DashboardViewModel.formatDuration(dash.elapsed(trip))}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.red.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      final hall = dash.hallById(trip.hallId);
                      if (hall != null) {
                        _inspectHall(context, hall);
                      }
                    },
                    child: const Text('Inspect'),
                  ),
                ],
              ),
            ),
          ],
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
    HallModel hall,
  ) {
    final maleActive = dash.activeMaleCount(hall.id);
    final femaleActive = dash.activeFemaleCount(hall.id);
    final maleQueued = dash.queuedMaleCount(hall.id);
    final femaleQueued = dash.queuedFemaleCount(hall.id);
    final isMaleFull = dash.isMaleFull(hall.id);
    final isFemaleFull = dash.isFemaleFull(hall.id);
    final overdue = dash.overdueCount(hall.id);
    final hasEscalated = dash
        .activeTrips(hall.id)
        .any((trip) => trip.isEscalated);

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: hasEscalated || (isMaleFull && isFemaleFull)
              ? const Color(0xFFFECACA)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    hall.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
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
            const Text(
              'Limit: 2 Male & 2 Female students at once',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _buildGenderBox(
                    icon: Icons.male,
                    label: 'Male Toilet',
                    active: maleActive,
                    queued: maleQueued,
                    isFull: isMaleFull,
                    accentColor: const Color(0xFF1D4ED8),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildGenderBox(
                    icon: Icons.female,
                    label: 'Female Toilet',
                    active: femaleActive,
                    queued: femaleQueued,
                    isFull: isFemaleFull,
                    accentColor: const Color(0xFFBE185D),
                  ),
                ),
              ],
            ),
            if (overdue > 0 || hasEscalated) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (hasEscalated)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red[800],
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'ESCALATED',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  if (overdue > 0)
                    Text(
                      '$overdue overdue',
                      style: TextStyle(
                        color: Colors.red[700],
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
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
    );
  }

  Widget _buildGenderBox({
    required IconData icon,
    required String label,
    required int active,
    required int queued,
    required bool isFull,
    required Color accentColor,
  }) {
    const limit = DashboardViewModel.genderCapacityLimit;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isFull ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isFull ? const Color(0xFFFECACA) : const Color(0xFFBBF7D0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: isFull ? Colors.red : accentColor),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[800],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$active / $limit',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: isFull
                  ? const Color(0xFFB91C1C)
                  : const Color(0xFF15803D),
            ),
          ),
          Text(
            isFull
                ? 'FULL ($queued queued)'
                : '${limit - active} Available'
                      '${queued > 0 ? ' · $queued queued' : ''}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isFull
                  ? const Color(0xFFB91C1C)
                  : const Color(0xFF15803D),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGenderBadge(String gender) {
    final isMale = gender.toLowerCase() == 'male';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isMale ? const Color(0xFFDBEAFE) : const Color(0xFFFCE7F3),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        isMale ? 'Male' : 'Female',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: isMale ? const Color(0xFF1E40AF) : const Color(0xFF9D174D),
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
          final maleQueue = dash.maleQueue(hall.id);
          final femaleQueue = dash.femaleQueue(hall.id);

          return Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.75,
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
                      title: Row(
                        children: [
                          Text(trip.matric),
                          const SizedBox(width: 8),
                          _buildGenderBadge(trip.gender),
                          if (trip.isEscalated) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red[800],
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Text(
                                'ESCALATED',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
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
                    'Male Waiting Queue (${maleQueue.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E40AF),
                    ),
                  ),
                  if (maleQueue.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Empty',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  for (var i = 0; i < maleQueue.length; i++)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Text(
                        '#${i + 1}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                      title: Row(
                        children: [
                          Text(maleQueue[i].matric),
                          const SizedBox(width: 8),
                          _buildGenderBadge(maleQueue[i].gender),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    'Female Waiting Queue (${femaleQueue.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF9D174D),
                    ),
                  ),
                  if (femaleQueue.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Empty',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  for (var i = 0; i < femaleQueue.length; i++)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Text(
                        '#${i + 1}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                      title: Row(
                        children: [
                          Text(femaleQueue[i].matric),
                          const SizedBox(width: 8),
                          _buildGenderBadge(femaleQueue[i].gender),
                        ],
                      ),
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