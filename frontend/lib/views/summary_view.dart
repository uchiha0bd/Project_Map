import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/hall_model.dart';
import '../models/user_model.dart';
import '../viewmodels/dashboard_viewmodel.dart';
import 'widgets/hall_filter_bar.dart';
import 'widgets/tab_app_bar.dart';

/// Summary tab: totals and averages for finished trips, plus a per-hall breakdown.
class SummaryView extends StatefulWidget {
  final UserModel user;

  const SummaryView({super.key, required this.user});

  @override
  State<SummaryView> createState() => _SummaryViewState();
}

/// Numbers for one group of finished trips.
class _Stats {
  int count = 0;
  int quick = 0; // under 3 minutes
  int normal = 0; // 3 minutes up to the limit
  int late = 0; // at or over the limit
  Duration total = Duration.zero;
  Duration longest = Duration.zero;

  Duration get average =>
      count == 0 ? Duration.zero : Duration(seconds: (total.inSeconds / count).round());
}

class _SummaryViewState extends State<SummaryView> {
  static const Duration _quickLimit = Duration(minutes: 3);

  String? _hallFilter;
  bool _filterInitialised = false;

  _Stats _statsFor(DashboardViewModel dash, String? hallId) {
    final s = _Stats();
    final now = DateTime.now();
    for (final t in dash.returnedTrips(hallId: hallId)) {
      final d = t.elapsed(now);
      s.count++;
      s.total += d;
      if (d > s.longest) s.longest = d;
      if (d >= DashboardViewModel.tripLimit) {
        s.late++;
      } else if (d >= _quickLimit) {
        s.normal++;
      } else {
        s.quick++;
      }
    }
    return s;
  }

  @override
  Widget build(BuildContext context) {
    final dash = context.watch<DashboardViewModel>();

    if (!_filterInitialised && dash.halls.isNotEmpty) {
      _filterInitialised = true;
      if (widget.user.role != 'chief') {
        _hallFilter = dash.hallById(widget.user.hallId)?.id;
      }
    }
    final filter = (_hallFilter != null && dash.hallById(_hallFilter!) != null) ? _hallFilter : null;

    final stats = _statsFor(dash, filter);
    final outNow = filter == null ? dash.totalActive : dash.activeCount(filter);
    final queued = filter == null ? dash.totalQueued : dash.queue(filter).length;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: TabAppBar(
        subtitle: widget.user.role == 'chief' ? 'CHIEF SUPERVISOR / SUMMARY' : 'EXAM SESSION / SUMMARY',
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HallFilterBar(
            halls: dash.halls,
            selectedHallId: filter,
            onChanged: (v) => setState(() => _hallFilter = v),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _tile('Completed', '${stats.count}', const Color(0xFF0F172A)),
              const SizedBox(width: 10),
              _tile('Out now', '$outNow', const Color(0xFF0F172A)),
              const SizedBox(width: 10),
              _tile('In queue', '$queued', Colors.amber[800]!),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _tile('Avg time', DashboardViewModel.formatDuration(stats.average), const Color(0xFF0F172A)),
              const SizedBox(width: 10),
              _tile('Longest', DashboardViewModel.formatDuration(stats.longest), const Color(0xFF0F172A)),
              const SizedBox(width: 10),
              _tile('Returned late', '${stats.late}', Colors.red[700]!),
            ],
          ),
          const SizedBox(height: 20),
          const Text('Trip duration', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: _cardDecoration(),
            child: Column(
              children: [
                _barRow('Under 3 min', stats.quick, stats.count, Colors.green),
                const SizedBox(height: 12),
                _barRow('3 min – ${DashboardViewModel.tripLimit.inMinutes} min', stats.normal,
                    stats.count, Colors.amber[700]!),
                const SizedBox(height: 12),
                _barRow('Over ${DashboardViewModel.tripLimit.inMinutes} min', stats.late, stats.count,
                    Colors.red),
              ],
            ),
          ),
          if (filter == null && dash.halls.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text('By hall', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            for (final hall in dash.halls) _hallCard(dash, hall),
          ],
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      );

  Widget _tile(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: _cardDecoration(),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _barRow(String label, int value, int total, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 12)),
            Text('$value', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : value / total,
            minHeight: 8,
            color: color,
            backgroundColor: const Color(0xFFE2E8F0),
          ),
        ),
      ],
    );
  }

  Widget _hallCard(DashboardViewModel dash, HallModel hall) {
    final s = _statsFor(dash, hall.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(hall.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 6),
          Text(
            '${s.count} completed · avg ${DashboardViewModel.formatDuration(s.average)} · '
            '${s.late} returned late',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 2),
          Text(
            '${dash.activeCount(hall.id)} out now · ${dash.queue(hall.id).length} in queue',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
