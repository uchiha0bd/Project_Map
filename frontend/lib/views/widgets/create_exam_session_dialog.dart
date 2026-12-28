import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/user_model.dart';
import '../../services/staff_directory_service.dart';
import '../../viewmodels/dashboard_viewmodel.dart';
import '../../viewmodels/exam_session_viewmodel.dart';

class CreateExamSessionDialog extends StatefulWidget {
  const CreateExamSessionDialog({super.key});

  @override
  State<CreateExamSessionDialog> createState() =>
      _CreateExamSessionDialogState();
}

class _CreateExamSessionDialogState extends State<CreateExamSessionDialog> {
  final _hallNameController = TextEditingController();
  final _capacityController = TextEditingController(text: '4');
  final _subjectController = TextEditingController();
  final _allowedTripMinutesController = TextEditingController(text: '10');
  final _staffDirectory = StaffDirectoryService();

  late DateTime _startAt;
  late DateTime _endAt;

  final Set<String> _selectedInvigilatorUids = {};

  String? _createdHallId;
  String? _errorMessage;
  bool _isSaving = false;
  bool _allowDismiss = false;

  @override
  void initState() {
    super.initState();

    _startAt = DateTime.now().add(const Duration(hours: 1));
    _endAt = _startAt.add(const Duration(hours: 1));
  }

  @override
  void dispose() {
    _hallNameController.dispose();
    _capacityController.dispose();
    _subjectController.dispose();
    _allowedTripMinutesController.dispose();
    super.dispose();
  }

  DateTime _combineDateAndTime(DateTime date, TimeOfDay time) {
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _selectDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _startAt,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (selected == null || !mounted) return;

    setState(() {
      _startAt = _combineDateAndTime(
        selected,
        TimeOfDay.fromDateTime(_startAt),
      );

      _endAt = _combineDateAndTime(selected, TimeOfDay.fromDateTime(_endAt));

      if (!_endAt.isAfter(_startAt)) {
        _endAt = _startAt.add(const Duration(hours: 1));
      }
    });
  }

  Future<void> _selectStartTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startAt),
    );

    if (selected == null || !mounted) return;

    setState(() {
      _startAt = _combineDateAndTime(_startAt, selected);

      if (!_endAt.isAfter(_startAt)) {
        _endAt = _startAt.add(const Duration(hours: 1));
      }
    });
  }

  Future<void> _selectEndTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_endAt),
    );

    if (selected == null || !mounted) return;

    setState(() {
      _endAt = _combineDateAndTime(_startAt, selected);
    });
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  String _formatTime(DateTime date) {
    return TimeOfDay.fromDateTime(date).format(context);
  }

  Future<void> _cancelCreation() async {
    if (_isSaving) return;

    if (_createdHallId != null) {
      final shouldCancel = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Cancel Exam Session?'),
          content: const Text(
            'The hall has already been saved. '
            'Cancelling will leave the hall in your hall list '
            'without an exam session.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Continue Creating'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Cancel Anyway'),
            ),
          ],
        ),
      );

      if (shouldCancel != true || !mounted) return;
    }

    setState(() {
      _allowDismiss = true;
    });

    await WidgetsBinding.instance.endOfFrame;

    if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _createHallAndSession() async {
    if (_isSaving) return;

    final hallName = _hallNameController.text.trim();
    final capacity = int.tryParse(_capacityController.text.trim()) ?? 0;
    final subject = _subjectController.text.trim();
    final allowedTripMinutes = int.tryParse(
      _allowedTripMinutesController.text.trim(),
    );

    if (_createdHallId == null && hallName.isEmpty) {
      _showMessage('Please enter the exam hall name.');
      return;
    }

    if (_createdHallId == null && capacity <= 0) {
      _showMessage('Maximum capacity must be at least 1.');
      return;
    }

    if (subject.isEmpty) {
      _showMessage('Please enter the exam subject.');
      return;
    }

    if (allowedTripMinutes == null || allowedTripMinutes <= 0) {
      _showMessage('Allowed trip duration must be a positive whole number.');
      return;
    }

    if (_selectedInvigilatorUids.isEmpty) {
      _showMessage('Please assign at least one invigilator.');
      return;
    }

    if (!_endAt.isAfter(_startAt)) {
      _showMessage('End time must be after start time.');
      return;
    }

    final dashboardVM = context.read<DashboardViewModel>();
    final sessionVM = context.read<ExamSessionViewModel>();

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      if (_createdHallId == null) {
        final hallId = await dashboardVM.addHall(
          name: hallName,
          maxCapacity: capacity,
        );

        if (!mounted) return;

        setState(() {
          _createdHallId = hallId;
        });
      }

      final success = await sessionVM.createSession(
        hallId: _createdHallId!,
        subject: subject,
        invigilatorUids: _selectedInvigilatorUids.toList(),
        startAt: _startAt,
        endAt: _endAt,
        allowedTripMinutes: allowedTripMinutes,
      );

      if (!mounted) return;

      if (success) {
        setState(() {
          _allowDismiss = true;
        });

        await WidgetsBinding.instance.endOfFrame;

        if (!mounted) return;

        Navigator.pop(context, true);
        return;
      }

      setState(() {
        _errorMessage =
            sessionVM.errorMessage ?? 'The exam session could not be created.';
        _isSaving = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString().replaceFirst('Exception: ', '');
        _isSaving = false;
      });
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final sessionVM = context.watch<ExamSessionViewModel>();
    final isBusy = _isSaving || sessionVM.isCreating;
    final hallAlreadyCreated = _createdHallId != null;

    return PopScope(
      canPop: _allowDismiss || (!hallAlreadyCreated && !isBusy),
      child: AlertDialog(
        scrollable: true,
        title: const Text(
          'Add Hall & Exam Session',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '1. Exam Hall Information',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _hallNameController,
                  enabled: !isBusy && !hallAlreadyCreated,
                  decoration: const InputDecoration(
                    labelText: 'Hall Name / Venue',
                    hintText: 'e.g. Dewan Sultan Iskandar (DSI)',
                    prefixIcon: Icon(Icons.meeting_room_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _capacityController,
                  enabled: !isBusy && !hallAlreadyCreated,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Maximum Capacity',
                    hintText: 'e.g. 2, 3, 4',
                    prefixIcon: Icon(Icons.people_outline),
                    border: OutlineInputBorder(),
                  ),
                ),
                if (hallAlreadyCreated) ...[
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      Icon(Icons.check_circle, color: Colors.green, size: 17),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Venue saved. Complete the exam session below.',
                          style: TextStyle(color: Colors.green, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 12),
                const Text(
                  '2. Exam Session Information',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _subjectController,
                  enabled: !isBusy,
                  decoration: const InputDecoration(
                    labelText: 'Exam Subject',
                    hintText: 'e.g. Software Engineering',
                    prefixIcon: Icon(Icons.menu_book_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _allowedTripMinutesController,
                  enabled: !isBusy,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Allowed Trip Duration (minutes)',
                    hintText: 'e.g. 10',
                    helperText:
                        'Applies to every student trip in this exam session.',
                    prefixIcon: Icon(Icons.timer_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Exam Date',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: isBusy ? null : _selectDate,
                    icon: const Icon(Icons.calendar_today),
                    label: Text(_formatDate(_startAt)),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Exam Time',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isBusy ? null : _selectStartTime,
                        child: Column(
                          children: [
                            const Text(
                              'Start',
                              style: TextStyle(color: Colors.grey),
                            ),
                            Text(_formatTime(_startAt)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isBusy ? null : _selectEndTime,
                        child: Column(
                          children: [
                            const Text(
                              'End',
                              style: TextStyle(color: Colors.grey),
                            ),
                            Text(_formatTime(_endAt)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 12),
                const Text(
                  '3. Assign Invigilators',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                StreamBuilder<List<UserModel>>(
                  stream: _staffDirectory.watchInvigilators(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: CircularProgressIndicator(),
                        ),
                      );
                    }

                    if (snapshot.hasError) {
                      return const Text(
                        'Unable to load invigilators.',
                        style: TextStyle(color: Colors.red),
                      );
                    }

                    final invigilators = snapshot.data ?? [];

                    if (invigilators.isEmpty) {
                      return const Text(
                        'No registered invigilators found.',
                        style: TextStyle(color: Colors.grey),
                      );
                    }

                    return Container(
                      constraints: const BoxConstraints(maxHeight: 200),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: invigilators.map((staff) {
                            final selected = _selectedInvigilatorUids.contains(
                              staff.uid,
                            );

                            return CheckboxListTile(
                              dense: true,
                              value: selected,
                              title: Text(staff.fullName),
                              subtitle: Text('Staff ID: ${staff.staffId}'),
                              onChanged: isBusy
                                  ? null
                                  : (checked) {
                                      setState(() {
                                        if (checked == true) {
                                          _selectedInvigilatorUids.add(
                                            staff.uid,
                                          );
                                        } else {
                                          _selectedInvigilatorUids.remove(
                                            staff.uid,
                                          );
                                        }
                                      });
                                    },
                            );
                          }).toList(),
                        ),
                      ),
                    );
                  },
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(
                        color: Colors.red.shade800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: isBusy ? null : _cancelCreation,
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: isBusy ? null : _createHallAndSession,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
            ),
            child: isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Create Hall & Session'),
          ),
        ],
      ),
    );
  }
}
