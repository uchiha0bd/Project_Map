import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/student_model.dart';
import '../models/trip_model.dart';
import '../services/student_service.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/dashboard_viewmodel.dart';
import '../viewmodels/exam_session_viewmodel.dart';
import 'camera_scanner_view.dart';
import 'profile_view.dart';
import 'widgets/history_sheet.dart';
import 'widgets/overdue_alert_modal.dart';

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
  String _selectedGender = 'Male';
  bool _isSearchingStudent = false;
  bool _isOverdueModalOpen = false;

  @override
  void dispose() {
    _matricController.dispose();
    super.dispose();
  }

  // Looks up the student from Cloud Firestore.
  Future<void> _lookupStudent(String rawMatric) async {
    final matric = rawMatric.trim().toUpperCase();
    if (matric.isEmpty) return;

    setState(() {
      _isSearchingStudent = true;
      _identifiedStudent = null;
    });

    final student = await _studentService.getStudentByMatric(matric);

    if (!mounted) return;

    setState(() {
      _isSearchingStudent = false;
      _identifiedStudent = student;
      if (student != null) {
        _selectedGender = DashboardViewModel.normalizeGender(student.gender);
      }
    });

    if (student == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Matric "$matric" not found in registry. '
            'Select Male/Female below before starting.',
          ),
          backgroundColor: Colors.orange[800],
        ),
      );
    }
  }

  // Opens Camera QR Scanner and auto-identifies student.
  Future<void> _openCameraScanner() async {
    final scannedCode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const CameraScannerView()),
    );

    if (scannedCode != null && scannedCode.trim().isNotEmpty) {
      _matricController.text = scannedCode.trim().toUpperCase();
      await _lookupStudent(scannedCode.trim());
    }
  }

  Future<void> _handleStart(String hallId, String? sessionId) async {
    final dash = context.read<DashboardViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final matric = DashboardViewModel.normalizeMatric(_matricController.text);

    if (!DashboardViewModel.isValidMatric(matric)) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Invalid matric number (format: B23CS1099)'),
        ),
      );
      return;
    }

    // Use the currently selected gender if verified or manually edited;
    // otherwise look up the student in Firestore first.
    String genderToUse = _selectedGender;
    StudentModel? student = _identifiedStudent;

    if (student == null || student.matricNumber.toUpperCase() != matric) {
      setState(() => _isSearchingStudent = true);
      student = await _studentService.getStudentByMatric(matric);
      if (!mounted) return;
      setState(() {
        _isSearchingStudent = false;
        _identifiedStudent = student;
        if (student != null) {
          _selectedGender = DashboardViewModel.normalizeGender(student.gender);
          genderToUse = _selectedGender;
        }
      });
    }

    final result = dash.startTrip(
      hallId,
      matric,
      gender: genderToUse,
      sessionId: sessionId,
    );

    String message;

    switch (result) {
      case StartTripResult.started:
        message =
            'Timer started for ${student?.fullName ?? matric} ($genderToUse)';
        _matricController.clear();
        setState(() => _identifiedStudent = null);
        break;

      case StartTripResult.queued:
        message =
            '$genderToUse toilet capacity full (2/2) - $matric added to $genderToUse queue';
        _matricController.clear();
        setState(() => _identifiedStudent = null);
        break;

      case StartTripResult.invalidMatric:
        message = 'Invalid matric number (format: B23CS1099)';
        break;

      case StartTripResult.duplicate:
        message = 'This student is already out or in a queue';
        break;
    }

    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  void _handleReturnTrip(TripModel trip) {
    final dash = context.read<DashboardViewModel>();
    final promoted = dash.returnTrip(trip.id);

    final message = promoted != null
        ? '✓ Marked ${trip.matric} as returned. Auto-approved next ${promoted.gender} student (${promoted.matric}) from queue!'
        : '✓ Marked ${trip.matric} as returned.';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green[700],
      ),
    );
  }

  Future<void> _showOverdueAlert(TripModel trip, String hallName) async {
    if (_isOverdueModalOpen || !mounted) return;

    _isOverdueModalOpen = true;
    final dash = context.read<DashboardViewModel>();
    final messenger = ScaffoldMessenger.of(context);

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OverdueAlertModalDialog(
        trip: trip,
        hallName: hallName,
        onMarkReturned: () => _handleReturnTrip(trip),
        onAcknowledge: () {
          dash.acknowledgeOverdueTrip(trip.id);
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'Acknowledged overdue alert for ${trip.matric}. Staff verifying.',
              ),
            ),
          );
        },
        onEscalate: () {
          dash.escalateTrip(trip.id);
        },
      ),
    );

    _isOverdueModalOpen = false;

    if (!mounted) return;

    if (result == 'auto_escalated') {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.red[700],
          content: Text(
            'Grace period expired! ${trip.matric} auto-escalated to Chief Supervisor.',
          ),
        ),
      );
    } else if (result == 'escalated') {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.red[700],
          content: Text(
            'Escalated ${trip.matric} to Chief Supervisor for intervention.',
          ),
        ),
      );
    }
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
          child: SingleChildScrollView(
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

    // Trigger Slide 8 Overdue Alert Modal automatically for unacknowledged overdue trips.
    final pendingOverdue = dash.unacknowledgedOverdueTrips(hall.id);
    if (!_isOverdueModalOpen && pendingOverdue.isNotEmpty) {
      final tripToAlert = pendingOverdue.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showOverdueAlert(tripToAlert, hall.name);
      });
    }

    final now = DateTime.now();

    final matchingSessions = sessionVM.sessions.where((session) {
      return session.hallId == hall.id &&
          user != null &&
          session.invigilatorUids.contains(user.uid) &&
          !now.isBefore(session.startAt) &&
          now.isBefore(session.endAt);
    }).toList();

    final hasMultipleSessions = matchingSessions.length > 1;
    final activeSession =
        matchingSessions.length == 1 ? matchingSessions.first : null;

    final active = dash.activeTrips(hall.id);
    final maleQueue = dash.maleQueue(hall.id);
    final femaleQueue = dash.femaleQueue(hall.id);
    final maleActive = dash.activeMaleCount(hall.id);
    final femaleActive = dash.activeFemaleCount(hall.id);
    final isMaleFull = dash.isMaleFull(hall.id);
    final isFemaleFull = dash.isFemaleFull(hall.id);

    final effectiveGender = _selectedGender;
    final isSelectedGenderFull = dash.isFullForGender(hall.id, effectiveGender);
    final selectedQueueNextNumber =
        (effectiveGender == 'Female' ? femaleQueue.length : maleQueue.length) +
        1;

    final canStartTrip = !sessionVM.isLoading && !hasMultipleSessions;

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

              // Separate Male & Female Toilet Capacity Pills.
              Row(
                children: [
                  Expanded(
                    child: _buildGenderCapacityPill(
                      icon: Icons.male,
                      label: 'Male Toilet',
                      count: maleActive,
                      limit: DashboardViewModel.genderCapacityLimit,
                      isFull: isMaleFull,
                      accentColor: const Color(0xFF1D4ED8),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildGenderCapacityPill(
                      icon: Icons.female,
                      label: 'Female Toilet',
                      count: femaleActive,
                      limit: DashboardViewModel.genderCapacityLimit,
                      isFull: isFemaleFull,
                      accentColor: const Color(0xFFBE185D),
                    ),
                  ),
                ],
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
                        onChanged: (val) {
                          if (_identifiedStudent != null &&
                              val.trim().toUpperCase() !=
                                  _identifiedStudent!.matricNumber
                                      .toUpperCase()) {
                            setState(() {
                              _identifiedStudent = null;
                            });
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

                      // Gender selector (auto-updated by Cloud Lookup, and always editable).
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Text(
                            'Gender:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF475569),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildGenderToggleChip(
                            label: 'Male',
                            icon: Icons.male,
                            selected: effectiveGender == 'Male',
                            color: const Color(0xFF1D4ED8),
                            onTap: () =>
                                setState(() => _selectedGender = 'Male'),
                          ),
                          const SizedBox(width: 8),
                          _buildGenderToggleChip(
                            label: 'Female',
                            icon: Icons.female,
                            selected: effectiveGender == 'Female',
                            color: const Color(0xFFBE185D),
                            onTap: () =>
                                setState(() => _selectedGender = 'Female'),
                          ),
                        ],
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
                                  _buildGenderBadge(_selectedGender),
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
                          onPressed: canStartTrip && !_isSearchingStudent
                              ? () => _handleStart(hall.id, activeSession?.id)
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
                                : hasMultipleSessions
                                ? 'Multiple Active Sessions Found'
                                : isSelectedGenderFull
                                ? 'Put $effectiveGender in Queue (#$selectedQueueNextNumber)'
                                : 'Start $effectiveGender Timer',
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
              const SizedBox(height: 20),

              // Active Trips Section.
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
                    onReturn: () => _handleReturnTrip(trip),
                    onInspectOverdue: dash.isOverdue(trip)
                        ? () => _showOverdueAlert(trip, hall.name)
                        : null,
                  ),
                ),

              // Separate Male & Female Waiting Queues.
              if (maleQueue.isNotEmpty) ...[
                const SizedBox(height: 16),
                _buildQueueCard(
                  context: context,
                  dash: dash,
                  title: 'Male Waiting Queue (${maleQueue.length})',
                  hallName: hall.name,
                  icon: Icons.male,
                  accentColor: const Color(0xFF1D4ED8),
                  queue: maleQueue,
                ),
              ],
              if (femaleQueue.isNotEmpty) ...[
                const SizedBox(height: 16),
                _buildQueueCard(
                  context: context,
                  dash: dash,
                  title: 'Female Waiting Queue (${femaleQueue.length})',
                  hallName: hall.name,
                  icon: Icons.female,
                  accentColor: const Color(0xFFBE185D),
                  queue: femaleQueue,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQueueCard({
    required BuildContext context,
    required DashboardViewModel dash,
    required String title,
    required String hallName,
    required IconData icon,
    required Color accentColor,
    required List<TripModel> queue,
  }) {
    return Container(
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
              Row(
                children: [
                  Icon(icon, size: 18, color: accentColor),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Text(
                'Hall: $hallName',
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
                    child: Row(
                      children: [
                        Text(
                          queue[i].matric,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildGenderBadge(queue[i].gender),
                      ],
                    ),
                  ),
                  if (i == 0 && dash.canApproveTrip(queue[i]))
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ElevatedButton(
                        onPressed: () => context
                            .read<DashboardViewModel>()
                            .approveTripById(queue[i].id),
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
    );
  }

  Widget _buildGenderCapacityPill({
    required IconData icon,
    required String label,
    required int count,
    required int limit,
    required bool isFull,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isFull ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isFull ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: isFull ? Colors.red[700] : accentColor),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[700],
                  ),
                ),
                Text(
                  isFull ? '$count / $limit (FULL)' : '$count / $limit',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isFull ? Colors.red[800] : Colors.green[800],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGenderToggleChip({
    required String label,
    required IconData icon,
    required bool selected,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.12) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? color : Colors.grey.shade300,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? color : Colors.grey),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? color : Colors.grey[700],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGenderBadge(String gender) {
    final isMale = gender.toLowerCase() == 'male';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isMale ? const Color(0xFFDBEAFE) : const Color(0xFFFCE7F3),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        isMale ? 'Male' : 'Female',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: isMale ? const Color(0xFF1E40AF) : const Color(0xFF9D174D),
        ),
      ),
    );
  }

  Widget _buildTripCard({
    required TripModel trip,
    required String time,
    required bool isOverdue,
    required VoidCallback onReturn,
    VoidCallback? onInspectOverdue,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: isOverdue ? Colors.red : const Color(0xFFE2E8F0),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      trip.matric,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildGenderBadge(trip.gender),
                  ],
                ),
                Row(
                  children: [
                    if (trip.isEscalated) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red[800],
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'ESCALATED',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isOverdue
                            ? const Color(0xFFFEE2E2)
                            : const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isOverdue ? 'OVERDUE' : 'Within limit',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color:
                              isOverdue ? Colors.red[800] : Colors.green[800],
                        ),
                      ),
                    ),
                  ],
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
                    color: isOverdue ? Colors.red : Colors.green[800],
                  ),
                ),
                Row(
                  children: [
                    if (onInspectOverdue != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: TextButton(
                          onPressed: onInspectOverdue,
                          child: const Text(
                            'Alert',
                            style: TextStyle(color: Colors.red),
                          ),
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
          ],
        ),
      ),
    );
  }
}