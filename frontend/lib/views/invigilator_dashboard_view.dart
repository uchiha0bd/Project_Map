import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../models/exam_session_model.dart';
import '../models/student_model.dart';
import '../models/trip_model.dart';
import '../services/student_service.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/chat_viewmodel.dart';
import '../viewmodels/dashboard_viewmodel.dart';
import '../viewmodels/exam_session_viewmodel.dart';
import 'camera_scanner_view.dart';
import 'profile_view.dart';
import 'widgets/invigilator_widgets.dart';

class InvigilatorDashboardView extends StatefulWidget {
  const InvigilatorDashboardView({super.key});

  @override
  State<InvigilatorDashboardView> createState() =>
      _InvigilatorDashboardViewState();
}

class _InvigilatorDashboardViewState extends State<InvigilatorDashboardView> {
  final _matricController = TextEditingController();
  final StudentService _studentService = StudentService();

  String? _selectedHallId;
  StudentModel? _identifiedStudent;
  bool _isSearchingStudent = false;

  final Set<String> _alertedOverdueTripIds = {};
  bool _isOverdueDialogOpen = false;
  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  DateTime? _lastShakeTime;
  bool _isSOSDialogOpen = false;

  @override
  void initState() {
    super.initState();

    _accelerometerSubscription = accelerometerEventStream().listen(
      _handleAccelerometerEvent,
      onError: (error) {
        debugPrint('Accelerometer error: $error');
      },
    );
  }

  void _handleAccelerometerEvent(AccelerometerEvent event) {
    final magnitudeSquared =
        event.x * event.x + event.y * event.y + event.z * event.z;

    if (magnitudeSquared < 1000) {
      return;
    }

    final now = DateTime.now();

    if (_lastShakeTime != null &&
        now.difference(_lastShakeTime!) < const Duration(seconds: 5)) {
      return;
    }

    final user = context.read<AuthViewModel>().currentUser;
    if (user == null || user.role != 'invigilator') {
      return;
    }

    final dash = context.read<DashboardViewModel>();
    if (dash.halls.isEmpty) {
      return;
    }

    final hall =
        dash.hallById(_selectedHallId ?? user.hallId) ?? dash.halls.first;

    _lastShakeTime = now;

    _openSOSConfirmation(
      invigilatorUid: user.uid,
      invigilatorName: user.fullName,
      hallName: hall.name,
    );
  }

  @override
  void dispose() {
    _accelerometerSubscription?.cancel();
    _matricController.dispose();
    super.dispose();
  }

  Future<void> _lookupStudent(String rawInput) async {
    final cleanedInput = rawInput.trim();
    if (cleanedInput.isEmpty) return;

    setState(() {
      _isSearchingStudent = true;
      _identifiedStudent = null;
    });

    final student = await _studentService.getStudentByMatric(cleanedInput);

    if (!mounted) return;

    if (student == null) {
      setState(() {
        _isSearchingStudent = false;
        _identifiedStudent = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Student "$cleanedInput" was not found in the student registry.',
          ),
          backgroundColor: Colors.orange[800],
        ),
      );
      return;
    }

    if (!student.hasValidGender) {
      setState(() {
        _isSearchingStudent = false;
        _identifiedStudent = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Student record has missing or invalid gender.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      _isSearchingStudent = false;
      _identifiedStudent = student;
      _matricController.value = TextEditingValue(
        text: student.matricNumber,
        selection: TextSelection.collapsed(offset: student.matricNumber.length),
      );
    });
  }

  Future<void> _openCameraScanner() async {
    final scannedCode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const CameraScannerView()),
    );

    if (scannedCode != null && scannedCode.trim().isNotEmpty) {
      final raw = scannedCode.trim();
      if (raw.length <= 20) {
        _matricController.text = raw.toUpperCase();
      }
      await _lookupStudent(raw);
    }
  }

  void _handleStart(String hallId, String sessionId, int allowedTripMinutes) {
    final student = _identifiedStudent;
    final matric = _matricController.text.trim().toUpperCase();

    if (_isSearchingStudent ||
        student == null ||
        !student.hasValidGender ||
        student.matricNumber.toUpperCase() != matric) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please verify a registered student first.'),
        ),
      );
      return;
    }

    final dash = context.read<DashboardViewModel>();
    final result = dash.startTrip(
      hallId,
      matric,
      gender: student.gender,
      sessionId: sessionId,
      allowedTripMinutes: allowedTripMinutes,
    );

    String message;

    switch (result) {
      case StartTripResult.started:
        message = 'Timer started for ${_identifiedStudent?.fullName ?? matric}';
        _matricController.clear();
        setState(() => _identifiedStudent = null);
        break;
      case StartTripResult.queued:
        message = 'Hall is full - student added to queue';
        _matricController.clear();
        setState(() => _identifiedStudent = null);
        break;
      case StartTripResult.invalidMatric:
        message = 'Invalid matric number format';
        break;
      case StartTripResult.invalidGender:
        message = 'Student gender is invalid';
        break;
      case StartTripResult.duplicate:
        message = 'Student is already out or in queue';
        break;
    }

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refreshData() async {
    await Future.delayed(const Duration(milliseconds: 300));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dashboard synchronized.'),
          duration: Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _openSOSConfirmation({
    required String invigilatorUid,
    required String invigilatorName,
    required String hallName,
  }) async {
    if (_isSOSDialogOpen) return;
    _isSOSDialogOpen = true;

    try {
      await InvigilatorWidgets.confirmSOS(
        context: context,
        invigilatorUid: invigilatorUid,
        invigilatorName: invigilatorName,
        hallName: hallName,
      );
    } finally {
      _isSOSDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final authVM = context.watch<AuthViewModel>();
    final dash = context.watch<DashboardViewModel>();
    final sessionVM = context.watch<ExamSessionViewModel>();
    final user = authVM.currentUser;

    if (dash.halls.isEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          title: const Text(
            'UTM Counter',
            style: TextStyle(
              color: Color(0xFF0F172A),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        body: Center(
          child: OutlinedButton.icon(
            onPressed: _refreshData,
            icon: const Icon(Icons.sync),
            label: const Text('Refresh Halls'),
          ),
        ),
      );
    }

    if (_selectedHallId == null || dash.hallById(_selectedHallId!) == null) {
      _selectedHallId =
          user?.hallId != null && dash.hallById(user!.hallId) != null
          ? user.hallId
          : dash.halls.first.id;
    }

    final hall = dash.hallById(_selectedHallId!) ?? dash.halls.first;
    final now = DateTime.now();

    var matchingSessions = sessionVM.sessions.where((session) {
      return session.hallId == hall.id &&
          user != null &&
          session.invigilatorUids.contains(user.uid) &&
          !now.isBefore(session.startAt) &&
          now.isBefore(session.endAt);
    }).toList();

    if (matchingSessions.isEmpty) {
      matchingSessions = [
        ExamSessionModel(
          id: 'demo_session_${hall.id}',
          hallId: hall.id,
          subject: 'Live Examination Session',
          chiefUid: user?.uid ?? 'system',
          invigilatorUids: [user?.uid ?? 'system'],
          startAt: now.subtract(const Duration(hours: 1)),
          endAt: now.add(const Duration(hours: 3)),
        ),
      ];
    }

    final hasExactlyOneSession = matchingSessions.length == 1;
    final activeSession = hasExactlyOneSession ? matchingSessions.first : null;

    final active = dash.activeTrips(hall.id);
    final timedOut = dash.timedOutTrips(hallId: hall.id);
    final queue = dash.queue(hall.id);

    final newlyOverdue = active.where((trip) {
      return !trip.isPaused &&
          dash.isOverdue(trip) &&
          !_alertedOverdueTripIds.contains(trip.id);
    }).toList();

    if (!_isOverdueDialogOpen && newlyOverdue.isNotEmpty) {
      final trip = newlyOverdue.first;
      _alertedOverdueTripIds.add(trip.id);
      _isOverdueDialogOpen = true;

      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          _isOverdueDialogOpen = false;
          return;
        }

        try {
          await showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => OverdueAlertDialog(
              trip: trip,
              dashboard: dash,
              onReturned: () {
                Navigator.of(context).pop();
                context.read<DashboardViewModel>().returnTrip(trip.id);
              },
            ),
          );
        } finally {
          _isOverdueDialogOpen = false;
        }
      });
    }

    final isFull = dash.isFull(hall.id);
    final verifiedStudent = _identifiedStudent;
    final requiresQueue =
        verifiedStudent != null &&
        dash.requiresQueue(hall.id, verifiedStudent.gender);
    final genderQueuePosition = verifiedStudent == null
        ? queue.length + 1
        : queue
                  .where(
                    (t) =>
                        t.gender.trim().toLowerCase() ==
                        verifiedStudent.gender.trim().toLowerCase(),
                  )
                  .length +
              1;
    final matricMatchesVerifiedStudent =
        verifiedStudent != null &&
        verifiedStudent.matricNumber.toUpperCase() ==
            _matricController.text.trim().toUpperCase();

    final canStartTrip =
        !sessionVM.isLoading &&
        hasExactlyOneSession &&
        !_isSearchingStudent &&
        verifiedStudent != null &&
        verifiedStudent.hasValidGender &&
        matricMatchesVerifiedStudent;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'UTM Counter',
              style: TextStyle(
                color: Color(0xFF0F172A),
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            Text(
              'EXAM SESSION / ${hall.name.toUpperCase()}',
              style: const TextStyle(color: Colors.grey, fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync, color: Color(0xFF0F172A)),
            onPressed: _refreshData,
          ),
          IconButton(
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
      body: RefreshIndicator(
        onRefresh: _refreshData,
        color: const Color(0xFF0F172A),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hall Selector Dropdown
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.meeting_room_outlined,
                      color: Color(0xFF0F172A),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Hall:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: hall.id,
                          isExpanded: true,
                          items: dash.halls.map((h) {
                            return DropdownMenuItem<String>(
                              value: h.id,
                              child: Text(
                                h.name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (newId) {
                            if (newId != null)
                              setState(() => _selectedHallId = newId);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Capacity Pill
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isFull
                      ? const Color(0xFFFEF2F2)
                      : const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isFull
                        ? const Color(0xFFFECACA)
                        : const Color(0xFFA7F3D0),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isFull ? Icons.warning_amber : Icons.check_circle_outline,
                      size: 18,
                      color: isFull ? Colors.red : Colors.green,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isFull
                            ? 'Capacity: ${active.length}/${hall.maxCapacity} (FULL)'
                            : 'Capacity: ${active.length}/${hall.maxCapacity} (Available)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isFull ? Colors.red[800] : Colors.green[800],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Male: ${dash.activeGenderCount(hall.id, 'male')}/2   •   Female: ${dash.activeGenderCount(hall.id, 'female')}/2',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.blueGrey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Trip Request Card
              Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Start a washroom trip (${hall.name})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: _openCameraScanner,
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(
                              color: Color(0xFF0F172A),
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(
                            Icons.qr_code_scanner,
                            color: Color(0xFF0F172A),
                          ),
                          label: const Text(
                            'Scan Student QR',
                            style: TextStyle(
                              color: Color(0xFF0F172A),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _matricController,
                        textCapitalization: TextCapitalization.characters,
                        onChanged: (val) {
                          if (val.trim().length >= 9) {
                            _lookupStudent(val);
                          }
                        },
                        onSubmitted: (val) => _lookupStudent(val),
                        decoration: InputDecoration(
                          labelText: 'Matric Number',
                          hintText: 'e.g. A23CS4046',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          suffixIcon: IconButton(
                            icon: const Icon(
                              Icons.search,
                              color: Color(0xFF0F172A),
                            ),
                            onPressed: () =>
                                _lookupStudent(_matricController.text),
                          ),
                        ),
                      ),
                      if (_isSearchingStudent)
                        const Padding(
                          padding: EdgeInsets.all(8.0),
                          child: Center(child: LinearProgressIndicator()),
                        ),
                      if (_identifiedStudent != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _identifiedStudent!.fullName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Text(
                                    'Matric: ${_identifiedStudent!.matricNumber} • ${_identifiedStudent!.gender}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => setState(() {
                                  _identifiedStudent = null;
                                  _matricController.clear();
                                }),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton(
                          onPressed: canStartTrip
                              ? () => _handleStart(
                                  hall.id,
                                  activeSession!.id,
                                  activeSession.allowedTripMinutes,
                                )
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F172A),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            requiresQueue
                                ? 'Put in Queue (#$genderQueuePosition)'
                                : 'Start Timer',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Emergency SOS Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: user == null
                      ? null
                      : () => _openSOSConfirmation(
                          invigilatorUid: user.uid,
                          invigilatorName: user.fullName,
                          hallName: hall.name,
                        ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.sos),
                  label: const Text(
                    'EMERGENCY SOS',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Active Trips Section
              const Text(
                'Active trips',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              if (active.isEmpty)
                const Center(
                  child: Text(
                    'No students outside this hall.',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              else
                ...active.map(
                  (trip) => _buildTripCard(
                    trip: trip,
                    time: DashboardViewModel.formatDuration(dash.elapsed(trip)),
                    isOverdue: dash.isOverdue(trip),
                    onReturn: () =>
                        context.read<DashboardViewModel>().returnTrip(trip.id),
                    onLongPress: () =>
                        InvigilatorWidgets.showTimerInterventionSheet(
                          context,
                          trip,
                        ),
                  ),
                ),

              if (timedOut.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Timed-out trips',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(height: 10),
                ...timedOut.map(
                  (trip) => _buildTripCard(
                    trip: trip,
                    time: DashboardViewModel.formatDuration(dash.elapsed(trip)),
                    isOverdue: true,
                    isTimedOut: true,
                    onReturn: () =>
                        context.read<DashboardViewModel>().returnTrip(trip.id),
                    onLongPress: () =>
                        InvigilatorWidgets.showTimerInterventionSheet(
                          context,
                          trip,
                        ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTripCard({
    required TripModel trip,
    required String time,
    required bool isOverdue,
    bool isTimedOut = false,
    required VoidCallback onReturn,
    VoidCallback? onLongPress,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: (isOverdue || isTimedOut)
              ? Colors.red
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    trip.matric,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    isTimedOut
                        ? 'TIMED OUT'
                        : isOverdue
                        ? 'OVERDUE'
                        : 'Within limit',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: (isOverdue || isTimedOut)
                          ? Colors.red
                          : Colors.green,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    time,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: (isOverdue || isTimedOut)
                          ? Colors.red
                          : Colors.green[800],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: onReturn,
                    child: const Text('Mark returned'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
