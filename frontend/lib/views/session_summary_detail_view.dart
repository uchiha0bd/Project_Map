import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/exam_session_model.dart';
import '../models/trip_model.dart';
import '../models/student_model.dart';
import '../services/student_service.dart';
import '../services/session_report_pdf_service.dart';
import '../viewmodels/dashboard_viewmodel.dart';

class SessionSummaryDetailView extends StatefulWidget {
  final ExamSessionModel session;
  final String hallName;

  const SessionSummaryDetailView({
    super.key,
    required this.session,
    required this.hallName,
  });

  @override
  State<SessionSummaryDetailView> createState() =>
      _SessionSummaryDetailViewState();
}

class _SessionSummaryDetailViewState extends State<SessionSummaryDetailView> {
  static const Duration _quickLimit = Duration(minutes: 3);

  final StudentService _studentService = StudentService();
  final Map<String, Future<StudentModel?>> _studentLookups = {};

  bool _isExporting = false;

  Future<StudentModel?> _studentFor(String matric) {
    return _studentLookups.putIfAbsent(
      matric,
      () => _studentService.getStudentByMatric(matric),
    );
  }

  List<TripModel> _sessionTrips(DashboardViewModel dash) {
    return dash
        .returnedTrips()
        .where((trip) => trip.sessionId == widget.session.id)
        .toList();
  }

  Duration _duration(TripModel trip) {
    return trip.elapsed(DateTime.now());
  }

  Duration _average(List<TripModel> trips) {
    if (trips.isEmpty) return Duration.zero;

    final totalSeconds = trips.fold<int>(
      0,
      (total, trip) => total + _duration(trip).inSeconds,
    );

    return Duration(seconds: (totalSeconds / trips.length).round());
  }

  Duration _longest(List<TripModel> trips) {
    Duration longest = Duration.zero;

    for (final trip in trips) {
      final duration = _duration(trip);
      if (duration > longest) {
        longest = duration;
      }
    }

    return longest;
  }

  int _quickCount(List<TripModel> trips) {
    return trips.where((trip) => _duration(trip) < _quickLimit).length;
  }

  int _normalCount(List<TripModel> trips) {
    return trips.where((trip) {
      final duration = _duration(trip);

      return duration >= _quickLimit &&
          duration < Duration(minutes: widget.session.allowedTripMinutes);
    }).length;
  }

  int _lateCount(List<TripModel> trips) {
    return trips
        .where(
          (trip) =>
              _duration(trip) >=
              Duration(minutes: widget.session.allowedTripMinutes),
        )
        .length;
  }

  Future<void> _exportReport(List<TripModel> trips) async {
    setState(() => _isExporting = true);

    try {
      // Fetch each unique student's details before generating the PDF.
      final matricNumbers = trips.map((trip) => trip.matric).toSet();

      final studentResults = await Future.wait(matricNumbers.map(_studentFor));

      final studentsByMatric = Map<String, StudentModel?>.fromIterables(
        matricNumbers,
        studentResults,
      );

      await SessionReportPdfService().shareReport(
        session: widget.session,
        hallName: widget.hallName,
        trips: trips,
        studentsByMatric: studentsByMatric,
        quickCount: _quickCount(trips),
        normalCount: _normalCount(trips),
        lateCount: _lateCount(trips),
        averageDuration: _average(trips),
        longestDuration: _longest(trips),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to generate PDF report: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dash = context.watch<DashboardViewModel>();
    final trips = _sessionTrips(dash);

    final quick = _quickCount(trips);
    final normal = _normalCount(trips);
    final late = _lateCount(trips);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Session Report',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Export PDF report',
            onPressed: _isExporting ? null : () => _exportReport(trips),
            icon: _isExporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sessionInformation(),
          const SizedBox(height: 18),
          const Text(
            'Trip Statistics',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _statCard('Completed', '${trips.length}'),
              const SizedBox(width: 10),
              _statCard('Overdue', '$late', color: Colors.red[700]),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _statCard(
                'Average',
                DashboardViewModel.formatDuration(_average(trips)),
              ),
              const SizedBox(width: 10),
              _statCard(
                'Longest',
                DashboardViewModel.formatDuration(_longest(trips)),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Trip Duration Breakdown',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          _breakdownCard('Under 3 minutes', quick, trips.length, Colors.green),
          const SizedBox(height: 8),
          _breakdownCard(
            '3 to under ${widget.session.allowedTripMinutes} minutes',
            normal,
            trips.length,
            Colors.amber[700]!,
          ),
          const SizedBox(height: 8),
          _breakdownCard(
            '${widget.session.allowedTripMinutes} minutes or more',
            late,
            trips.length,
            Colors.red,
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Completed Trip Records',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              Text(
                '${trips.length} records',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (trips.isEmpty)
            _emptyRecords()
          else
            for (final trip in trips) _tripCard(trip),
        ],
      ),
    );
  }

  Widget _sessionInformation() {
    final session = widget.session;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            session.subject,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          _infoRow(Icons.location_on_outlined, widget.hallName),
          const SizedBox(height: 8),
          _infoRow(Icons.calendar_today_outlined, _formatDate(session.startAt)),
          const SizedBox(height: 8),
          _infoRow(
            Icons.access_time,
            '${_formatTime(session.startAt)} - ${_formatTime(session.endAt)}',
          ),
          const SizedBox(height: 8),
          _infoRow(
            Icons.timer_outlined,
            'Allowed trip duration: ${session.allowedTripMinutes} minutes',
          ),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, {Color? color}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: _cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: color ?? const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _breakdownCard(String label, int count, int total, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 13)),
              Text(
                '$count',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : count / total,
              minHeight: 7,
              color: color,
              backgroundColor: const Color(0xFFE2E8F0),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tripCard(TripModel trip) {
    final duration = _duration(trip);
    final overdue = duration >= Duration(minutes: trip.allowedTripMinutes);
    final timedOut = trip.timedOutAt != null;
    final status = timedOut
        ? (trip.returnedAt == null ? 'Timed out' : 'Returned after timeout')
        : (overdue ? 'Overdue' : 'Normal');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  trip.matric,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: overdue
                      ? Colors.red.withValues(alpha: 0.10)
                      : Colors.green.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: overdue ? Colors.red[700] : Colors.green[700],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FutureBuilder<StudentModel?>(
            future: _studentFor(trip.matric),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Text(
                  'Loading student details...',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                );
              }

              final student = snapshot.data;

              return Text(
                '${student?.fullName ?? 'Student details unavailable'}'
                ' · ${student?.gender ?? 'Unknown gender'}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
              );
            },
          ),
          const SizedBox(height: 10),
          _infoRow(
            Icons.logout,
            'Started: ${trip.startedAt == null ? '-' : _formatTime(trip.startedAt!)}',
          ),
          const SizedBox(height: 6),
          _infoRow(
            Icons.login,
            '${trip.returnedAt != null
                ? 'Returned'
                : timedOut
                ? 'Timed out'
                : 'Returned'}: ${trip.returnedAt != null
                ? _formatTime(trip.returnedAt!)
                : trip.timedOutAt == null
                ? '-'
                : _formatTime(trip.timedOutAt!)}',
          ),
          const SizedBox(height: 6),
          _infoRow(
            Icons.timer_outlined,
            'Duration: ${DashboardViewModel.formatDuration(duration)}',
          ),
        ],
      ),
    );
  }

  Widget _emptyRecords() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(),
      child: const Column(
        children: [
          Icon(Icons.receipt_long_outlined, size: 40, color: Colors.grey),
          SizedBox(height: 10),
          Text(
            'No completed trips yet',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 5),
          Text(
            'Completed trips for this exam session will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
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

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFE2E8F0)),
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
