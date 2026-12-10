import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/exam_session_model.dart';
import '../models/user_model.dart';
import '../viewmodels/dashboard_viewmodel.dart';
import '../viewmodels/exam_session_viewmodel.dart';
import 'session_summary_detail_view.dart';
import 'widgets/tab_app_bar.dart';

class SummaryView extends StatelessWidget {
  final UserModel user;

  const SummaryView({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    // Additional role protection, even if this screen is opened directly.
    if (user.role != 'chief') {
      return const Scaffold(
        body: Center(child: Text('Access denied. Chief Supervisor only.')),
      );
    }

    final sessionVM = context.watch<ExamSessionViewModel>();
    final dashboardVM = context.watch<DashboardViewModel>();

    final sessions = [...sessionVM.sessions]
      ..sort((a, b) => b.startAt.compareTo(a.startAt));

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: const TabAppBar(subtitle: 'CHIEF SUPERVISOR / SESSION SUMMARY'),
      body: _buildBody(context, sessionVM, dashboardVM, sessions),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ExamSessionViewModel sessionVM,
    DashboardViewModel dashboardVM,
    List<ExamSessionModel> sessions,
  ) {
    if (sessionVM.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (sessionVM.errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 40),
              const SizedBox(height: 12),
              const Text(
                'Unable to load exam sessions.',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(sessionVM.errorMessage!, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    if (sessions.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.event_note_outlined, size: 48, color: Colors.grey),
              SizedBox(height: 12),
              Text(
                'No exam sessions found',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                'Your exam sessions will appear here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Exam Session Reports',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Select an exam session to view its trip summary and export a report.',
          style: TextStyle(fontSize: 13, color: Colors.grey),
        ),
        const SizedBox(height: 16),

        for (final session in sessions)
          _sessionCard(context, dashboardVM, session),
      ],
    );
  }

  Widget _sessionCard(
    BuildContext context,
    DashboardViewModel dashboardVM,
    ExamSessionModel session,
  ) {
    final hall = dashboardVM.hallById(session.hallId);
    final hallName = hall?.name ?? 'Unknown Hall';

    final status = session.status;
    final statusLabel = switch (status) {
      ExamSessionStatus.scheduled => 'Scheduled',
      ExamSessionStatus.ongoing => 'Ongoing',
      ExamSessionStatus.completed => 'Completed',
    };

    final statusColor = switch (status) {
      ExamSessionStatus.scheduled => Colors.blue,
      ExamSessionStatus.ongoing => Colors.green,
      ExamSessionStatus.completed => Colors.grey,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => SessionSummaryDetailView(
                session: session,
                hallName: hallName,
              ),
            ),
          );
        },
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
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _infoRow(Icons.location_on_outlined, hallName),
              const SizedBox(height: 7),
              _infoRow(
                Icons.calendar_today_outlined,
                _formatDate(session.startAt),
              ),
              const SizedBox(height: 7),
              _infoRow(
                Icons.access_time,
                '${_formatTime(session.startAt)} – ${_formatTime(session.endAt)}',
              ),
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 10),
              const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'View session report',
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: 5),
                  Icon(
                    Icons.arrow_forward_ios,
                    size: 12,
                    color: Color(0xFF0F172A),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String _formatTime(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }
}
