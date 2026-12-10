import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/exam_session_model.dart';
import '../services/exam_session_service.dart';

class ExamSessionViewModel extends ChangeNotifier {
  final ExamSessionService _service;

  ExamSessionViewModel({ExamSessionService? service})
    : _service = service ?? ExamSessionService();

  List<ExamSessionModel> _sessions = [];
  StreamSubscription<List<ExamSessionModel>>? _sessionsSubscription;
  Timer? _statusRefreshTimer;

  bool _isLoading = false;
  bool _isCreating = false;
  String? _errorMessage;
  String? _currentUid;
  String? _currentRole;

  List<ExamSessionModel> get sessions => List.unmodifiable(_sessions);

  bool get isLoading => _isLoading;
  bool get isCreating => _isCreating;
  String? get errorMessage => _errorMessage;

  List<ExamSessionModel> get scheduledSessions => _sessions
      .where((session) => session.status == ExamSessionStatus.scheduled)
      .toList();

  List<ExamSessionModel> get ongoingSessions => _sessions
      .where((session) => session.status == ExamSessionStatus.ongoing)
      .toList();

  List<ExamSessionModel> get completedSessions => _sessions
      .where((session) => session.status == ExamSessionStatus.completed)
      .toList();

  /// Starts listening to sessions based on the user's role.
  void start({required String uid, required String role}) {
    if (_currentUid == uid &&
        _currentRole == role &&
        _sessionsSubscription != null) {
      return;
    }

    stop();

    _currentUid = uid;
    _currentRole = role;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    Stream<List<ExamSessionModel>> stream;

    if (role == 'chief') {
      stream = _service.watchChiefSessions(uid);
    } else if (role == 'invigilator') {
      stream = _service.watchInvigilatorSessions(uid);
    } else {
      _isLoading = false;
      _errorMessage = 'Invalid user role.';
      notifyListeners();
      return;
    }

    // Refresh calculated session statuses every 30 seconds.
    _statusRefreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => notifyListeners(),
    );

    _sessionsSubscription = stream.listen(
      (sessions) {
        _sessions = sessions;
        _isLoading = false;
        _errorMessage = null;
        notifyListeners();
      },
      onError: (Object error) {
        _isLoading = false;
        _errorMessage = error.toString();
        notifyListeners();
      },
    );
  }

  /// Creates an exam session for the logged-in Chief.
  Future<bool> createSession({
    required String hallId,
    required String subject,
    required List<String> invigilatorUids,
    required DateTime startAt,
    required DateTime endAt,
  }) async {
    if (_currentUid == null || _currentRole != 'chief') {
      _errorMessage = 'Only a Chief Supervisor can create exam sessions.';
      notifyListeners();
      return false;
    }

    _isCreating = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _service.createSession(
        chiefUid: _currentUid!,
        hallId: hallId,
        subject: subject,
        invigilatorUids: invigilatorUids,
        startAt: startAt,
        endAt: endAt,
      );

      _isCreating = false;
      notifyListeners();
      return true;
    } catch (error) {
      _errorMessage = error.toString().replaceFirst('Exception: ', '');
      _isCreating = false;
      notifyListeners();
      return false;
    }
  }

  /// Stops listening when the user signs out or changes accounts.
  void stop() {
    _sessionsSubscription?.cancel();
    _sessionsSubscription = null;

    _statusRefreshTimer?.cancel();
    _statusRefreshTimer = null;

    _sessions = [];
    _currentUid = null;
    _currentRole = null;
    _isLoading = false;
    _isCreating = false;
    _errorMessage = null;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
