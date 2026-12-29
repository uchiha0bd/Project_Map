import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../models/student_model.dart';
import '../models/trip_model.dart';
import '../services/student_service.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/chat_viewmodel.dart';
import '../viewmodels/dashboard_viewmodel.dart';
import '../viewmodels/exam_session_viewmodel.dart';
import 'camera_scanner_view.dart';
import 'profile_view.dart';
import 'widgets/history_sheet.dart';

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
    // Detect a strong shake (magnitude squared threshold: 1000).
    final magnitudeSquared =
        event.x * event.x + event.y * event.y + event.z * event.z;

    if (magnitudeSquared < 1000) return;

    // Prevent repeated triggers within 5 seconds.
    final now = DateTime.now();

    if (_lastShakeTime != null &&
        now.difference(_lastShakeTime!) < const Duration(seconds: 5)) {
      return;
    }

    final user = context.read<AuthViewModel>().currentUser;

    if (user == null || user.role != 'invigilator') return;

    final dash = context.read<DashboardViewModel>();

    if (dash.halls.isEmpty) return;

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

  // Looks up and verifies the student from Cloud Firestore (supports both Matric & encrypted QR).
  // Looks up and verifies the student from Cloud Firestore (supports both Matric & encrypted QR).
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
            'Student "$cleanedInput" was not found in the student registry. '
            'A verified student is required.',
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
          content: Text(
            'Student record has missing or invalid gender. '
            'Please contact the administrator.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      _isSearchingStudent = false;
      _identifiedStudent = student;
      // Cleanly set the textbox and cursor to the Matric ID (never the raw QR string)
      _matricController.value = TextEditingValue(
        text: student.matricNumber,
        selection: TextSelection.collapsed(offset: student.matricNumber.length),
      );
    });
  }

  // Opens Camera QR Scanner and auto-identifies student.
  Future<void> _openCameraScanner() async {
    final scannedCode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const CameraScannerView()),
    );

    if (scannedCode != null && scannedCode.trim().isNotEmpty) {
      final raw = scannedCode.trim();
      // Only show short matric codes directly; wait for Firestore lookup if it's an encrypted QR token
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
          content: Text(
            'Please verify a registered student with valid gender first.',
          ),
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
        message = 'Hall is full - student added to the queue';
        _matricController.clear();
        setState(() => _identifiedStudent = null);
        break;

      case StartTripResult.invalidMatric:
        message = 'Invalid matric number (format: B23CS1099)';
        break;

      case StartTripResult.invalidGender:
        message =
            'Student gender is invalid. Please contact the administrator.';
        break;

      case StartTripResult.duplicate:
        message = 'This student is already out or in a queue';
        break;
    }

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Long-Press Action: Opens Human Intervention bottom sheet for an active timer.
  void _showTimerInterventionSheet(TripModel trip) {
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

                // 1. Pause / Resume Timer Button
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

                  // 2. Extend (+2 mins) Button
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

                // 3. Force End & Mark Returned Button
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
    if (_isSOSDialogOpen) {
      return;
    }

    _isSOSDialogOpen = true;

    try {
      await _confirmSOS(
        invigilatorUid: invigilatorUid,
        invigilatorName: invigilatorName,
        hallName: hallName,
      );
    } finally {
      _isSOSDialogOpen = false;
    }
  }

  Future<void> _confirmSOS({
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
                      onTap: () {
                        setDialogState(() {
                          selectedCategory = item;
                        });
                      },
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

    if (!mounted || category == null) return;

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

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Emergency SOS sent to Chief Supervisor.'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send SOS: $error'),
          backgroundColor: Colors.red,
        ),
      );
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
              fontSize: 18,
            ),
          ),
          actions: [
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
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.meeting_room_outlined,
                  size: 72,
                  color: Colors.grey[400],
                ),
                const SizedBox(height: 16),
                const Text(
                  'No Exam Halls Available',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Please ask the Chief Invigilator to add an exam '
                  'venue to begin recording student trips.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Colors.grey),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: _refreshData,
                  icon: const Icon(Icons.sync),
                  label: const Text('Refresh'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_selectedHallId == null || dash.hallById(_selectedHallId!) == null) {
      if (user?.hallId != null && dash.hallById(user!.hallId) != null) {
        _selectedHallId = user.hallId;
      } else {
        _selectedHallId = dash.halls.first.id;
      }
    }

    final hall = dash.hallById(_selectedHallId!) ?? dash.halls.first;

    final now = DateTime.now();

    final matchingSessions = sessionVM.sessions.where((session) {
      return session.hallId == hall.id &&
          user != null &&
          session.invigilatorUids.contains(user.uid) &&
          !now.isBefore(session.startAt) &&
          now.isBefore(session.endAt);
    }).toList();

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
            builder: (_) => _OverdueAlertDialog(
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
                    (trip) =>
                        trip.gender.trim().toLowerCase() ==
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
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sync Data',
            icon: const Icon(Icons.sync, color: Color(0xFF0F172A)),
            onPressed: _refreshData,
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
      body: RefreshIndicator(
        onRefresh: _refreshData,
        color: const Color(0xFF0F172A),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hall Selector Dropdown.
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
                          icon: const Icon(
                            Icons.arrow_drop_down,
                            color: Color(0xFF0F172A),
                          ),
                          items: dash.halls.map((h) {
                            return DropdownMenuItem<String>(
                              value: h.id,
                              child: Text(
                                h.name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (newHallId) {
                            if (newHallId != null &&
                                newHallId != _selectedHallId) {
                              setState(() {
                                _selectedHallId = newHallId;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Capacity Pill.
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
                            ? 'Capacity: ${active.length}/${hall.maxCapacity} '
                                  '(HALL FULL - Trips will queue)'
                            : 'Capacity: ${active.length}/${hall.maxCapacity} '
                                  '(${hall.maxCapacity - active.length} slot available)',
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
                  'Male: ${dash.activeGenderCount(hall.id, 'male')}/2'
                  '   •   Female: ${dash.activeGenderCount(hall.id, 'female')}/2',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.blueGrey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Trip Request Card.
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
                      const SizedBox(height: 4),
                      const Text(
                        'Scan student QR or enter a matric number.',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 14),

                      // Scan Student QR Button.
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
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Matric Number Input Field.
                      TextField(
                        controller: _matricController,
                        textCapitalization: TextCapitalization.characters,
                        onChanged: (value) {
                          final student = _identifiedStudent;
                          if (student != null &&
                              student.matricNumber.toUpperCase() !=
                                  value.trim().toUpperCase()) {
                            setState(() => _identifiedStudent = null);
                          }
                        },
                        onSubmitted: (val) => _lookupStudent(val),
                        decoration: InputDecoration(
                          labelText: 'Matric Number',
                          hintText: 'e.g. B23CS1001',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Verify from Cloud Registry',
                                icon: const Icon(
                                  Icons.search,
                                  color: Color(0xFF0F172A),
                                ),
                                onPressed: () =>
                                    _lookupStudent(_matricController.text),
                              ),
                              IconButton(
                                tooltip: 'Student History',
                                icon: const Icon(
                                  Icons.history,
                                  color: Colors.grey,
                                ),
                                onPressed: () => showHistorySheet(
                                  context,
                                  _matricController.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Live Search Indicator.
                      if (_isSearchingStudent)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Verifying student from Cloud Registry...',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // Student Identification Preview Card.
                      if (_identifiedStudent != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(
                                        Icons.check_circle,
                                        size: 16,
                                        color: Color(0xFF16A34A),
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Verified Student',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF16A34A),
                                        ),
                                      ),
                                    ],
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.close,
                                      size: 16,
                                      color: Colors.grey,
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () {
                                      setState(() {
                                        _identifiedStudent = null;
                                        _matricController.clear();
                                      });
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _identifiedStudent!.fullName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Text(
                                    'Matric: ${_identifiedStudent!.matricNumber}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _identifiedStudent!.isMale
                                          ? const Color(0xFFDBEAFE)
                                          : const Color(0xFFFCE7F3),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      _identifiedStudent!.gender,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: _identifiedStudent!.isMale
                                            ? const Color(0xFF1E40AF)
                                            : const Color(0xFF9D174D),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 14),

                      // Submit Action Button.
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
                            sessionVM.isLoading
                                ? 'Loading Exam Session...'
                                : !hasExactlyOneSession
                                ? matchingSessions.isEmpty
                                      ? 'No Active Exam Session'
                                      : 'Multiple Active Sessions Found'
                                : requiresQueue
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

              // Emergency SOS Button.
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
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.sos),
                  label: const Text(
                    'EMERGENCY SOS',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Active Trips Section (supports Long-Press Human Intervention).
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Active trips',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${active.length} students out',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
              if (active.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Text(
                    'Tip: Touch & hold any active timer for human intervention.',
                    style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                  ),
                ),
              const SizedBox(height: 10),

              if (active.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'No students outside this hall.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              else
                ...active.map(
                  (trip) => _buildTripCard(
                    trip: trip,
                    time: DashboardViewModel.formatDuration(dash.elapsed(trip)),
                    isOverdue: dash.isOverdue(trip),
                    isTimedOut: false,
                    onReturn: () =>
                        context.read<DashboardViewModel>().returnTrip(trip.id),
                    onLongPress: () => _showTimerInterventionSheet(trip),
                  ),
                ),

              // Timed-out Trips Section.
              if (timedOut.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Timed-out trips',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                    ),
                    Text(
                      '${timedOut.length} awaiting confirmation',
                      style: const TextStyle(fontSize: 12, color: Colors.red),
                    ),
                  ],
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
                    onLongPress: () => _showTimerInterventionSheet(trip),
                  ),
                ),
              ],

              // Queue Section.
              if (queue.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Waiting queue (${queue.length})',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Hall: ${hall.name}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < queue.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 12,
                                backgroundColor: const Color(0xFFFEF3C7),
                                child: Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.amber[900],
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${queue[i].matric}  •  ${queue[i].gender.isEmpty ? 'Gender unknown' : queue[i].gender}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (context
                                  .read<DashboardViewModel>()
                                  .canApproveQueuedTrip(hall.id, queue[i].id))
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ElevatedButton(
                                    onPressed: () => context
                                        .read<DashboardViewModel>()
                                        .approveQueuedTrip(
                                          hall.id,
                                          queue[i].id,
                                        ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green[700],
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 0,
                                      ),
                                      minimumSize: const Size(60, 28),
                                    ),
                                    child: const Text(
                                      'Approve',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                              IconButton(
                                tooltip: 'Remove from queue',
                                icon: const Icon(
                                  Icons.close,
                                  size: 18,
                                  color: Colors.grey,
                                ),
                                onPressed: () => context
                                    .read<DashboardViewModel>()
                                    .cancelQueued(queue[i].id),
                              ),
                            ],
                          ),
                        ),
                    ],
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
    final isPaused = trip.isPaused;
    final borderColor = isPaused
        ? Colors.amber
        : (isOverdue || isTimedOut)
        ? Colors.red
        : const Color(0xFFE2E8F0);
    final badgeBg = isPaused
        ? const Color(0xFFFEF3C7)
        : (isOverdue || isTimedOut)
        ? const Color(0xFFFEE2E2)
        : const Color(0xFFDCFCE7);
    final badgeText = isPaused
        ? 'PAUSED'
        : isTimedOut
        ? 'TIMED OUT'
        : isOverdue
        ? 'OVERDUE'
        : 'Within limit';
    final statusColor = isPaused
        ? Colors.amber[900]!
        : (isOverdue || isTimedOut)
        ? Colors.red[800]!
        : Colors.green[800]!;

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: borderColor),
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
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    time,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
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

class _OverdueAlertDialog extends StatefulWidget {
  final TripModel trip;
  final DashboardViewModel dashboard;
  final VoidCallback onReturned;

  const _OverdueAlertDialog({
    required this.trip,
    required this.dashboard,
    required this.onReturned,
  });

  @override
  State<_OverdueAlertDialog> createState() => _OverdueAlertDialogState();
}

class _OverdueAlertDialogState extends State<_OverdueAlertDialog> {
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
