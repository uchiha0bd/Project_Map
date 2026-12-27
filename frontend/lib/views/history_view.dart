import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/trip_model.dart';
import '../models/user_model.dart';
import '../models/student_model.dart';
import '../services/student_service.dart';
import '../utils/chat_time.dart';
import '../viewmodels/dashboard_viewmodel.dart';
import 'widgets/hall_filter_bar.dart';
import 'widgets/history_sheet.dart';
import 'widgets/tab_app_bar.dart';

/// History tab: every finished washroom trip, searchable by matric number.
class HistoryView extends StatefulWidget {
  final UserModel user;

  const HistoryView({super.key, required this.user});

  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
  final _searchController = TextEditingController();
  final StudentService _studentService = StudentService();

  // Cache student lookups so each matric number is fetched only once.
  final Map<String, Future<StudentModel?>> _studentLookups = {};

  String _query = '';
  String? _hallFilter;
  bool _filterInitialised = false;

  Future<StudentModel?> _studentFor(String matric) {
    return _studentLookups.putIfAbsent(
      matric,
      () => _studentService.getStudentByMatric(matric),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dash = context.watch<DashboardViewModel>();

    // Invigilators start on their own hall; chiefs start on all halls.
    if (!_filterInitialised && dash.halls.isNotEmpty) {
      _filterInitialised = true;
      if (widget.user.role != 'chief') {
        _hallFilter = dash.hallById(widget.user.hallId)?.id;
      }
    }

    final filter = (_hallFilter != null && dash.hallById(_hallFilter!) != null)
        ? _hallFilter
        : null;

    final trips = dash
        .returnedTrips(hallId: filter)
        .where((t) => _query.isEmpty || t.matric.contains(_query))
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: TabAppBar(
        subtitle: widget.user.role == 'chief'
            ? 'CHIEF SUPERVISOR / HISTORY'
            : 'EXAM SESSION / HISTORY',
      ),
      // Header and list share one scroll view, so the header can scroll away.
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (v) =>
                      setState(() => _query = v.trim().toUpperCase()),
                  decoration: InputDecoration(
                    hintText: 'Search matric number',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          ),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                HallFilterBar(
                  halls: dash.halls,
                  selectedHallId: filter,
                  onChanged: (v) => setState(() => _hallFilter = v),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${trips.length} COMPLETED TRIP${trips.length == 1 ? '' : 'S'}',
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.grey,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
              ],
            ),
          ),
          if (trips.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _query.isEmpty
                            ? 'No completed trips yet.'
                            : 'No trips match "$_query".',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ),
                  ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              sliver: SliverList.builder(
                itemCount: trips.length,
                itemBuilder: (context, i) =>
                    _tripCard(context, dash, trips[i]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tripCard(BuildContext context, DashboardViewModel dash, TripModel t) {
    final late = dash.wasOverdue(t);
    final start = t.startedAt!;
    final end = t.returnedAt ?? t.timedOutAt;
    final hallName = dash.hallById(t.hallId)?.name ?? 'Unknown hall';

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: late ? const Color(0xFFFECACA) : const Color(0xFFE2E8F0),
        ),
      ),
      child: ListTile(
        onTap: () => showHistorySheet(context, t.matric),
        leading: Icon(
          late ? Icons.warning_amber_rounded : Icons.check_circle_outline,
          color: late ? Colors.red : Colors.green,
        ),
        title: Text(
          t.matric,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: FutureBuilder<StudentModel?>(
          future: _studentFor(t.matric),
          builder: (context, snapshot) {
            final student = snapshot.data;

            final studentName =
                snapshot.connectionState == ConnectionState.waiting
                ? 'Loading student details...'
                : student?.fullName ?? 'Student details unavailable';

            final gender = student?.gender ?? 'Unknown gender';

            return Text(
              '$studentName · $gender\n'
              '$hallName · ${formatDate(start)}\n'
              '${formatClock(start)}'
              '${end == null ? '' : ' – ${formatClock(end)}'}',
              style: const TextStyle(fontSize: 12),
            );
          },
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              DashboardViewModel.formatDuration(t.elapsed(DateTime.now())),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: late ? Colors.red : Colors.green[800],
              ),
            ),
            if (t.timedOutAt != null)
              Text(
                t.returnedAt == null ? 'TIMED OUT' : 'RETURNED AFTER TIMEOUT',
                style: const TextStyle(fontSize: 10, color: Colors.red),
              )
            else if (late)
              const Text(
                'OVERDUE',
                style: TextStyle(fontSize: 10, color: Colors.red),
              ),
          ],
        ),
      ),
    );
  }
}
