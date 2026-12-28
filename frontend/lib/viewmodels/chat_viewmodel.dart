import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/foundation.dart';

import '../models/chat_models.dart';
import '../models/hall_model.dart';
import '../models/trip_model.dart';
import '../models/user_model.dart';
import '../services/chat_service.dart';
import 'dashboard_viewmodel.dart';

/// Live state for the Chief Supervisor <-> Invigilator messaging feature.
///
/// Chief: sees one conversation per invigilator.
/// Invigilator: sees a single conversation with the chief supervisors.
class ChatViewModel extends ChangeNotifier {
  static const String overdueAlertText =
      'Please locate the student and confirm their return immediately.';

  final ChatService _service;

  ChatViewModel({ChatService? service}) : _service = service ?? ChatService();

  UserModel? _user;
  List<ChatThread> _threads = [];
  List<UserModel> _invigilators = [];
  StreamSubscription<Object?>? _threadsSub;
  StreamSubscription<Object?>? _invigilatorsSub;
  String? _error;

  String? get error => _error;
  bool get isChief => _user?.role == 'chief';

  // ---------- Session ----------

  /// Starts listening for the signed-in user. Safe to call again for the same user.
  void start(UserModel user) {
    if (_user?.uid == user.uid &&
        _user?.role == user.role &&
        _threadsSub != null)
      return;
    stop();
    _user = user;

    if (user.role == 'chief') {
      _threadsSub = _service.watchAllThreads().listen((threads) {
        _threads = threads;
        notifyListeners();
      }, onError: _onError);
      _invigilatorsSub = _service.watchInvigilators().listen((users) {
        _invigilators = users;
        notifyListeners();
      }, onError: _onError);
    } else {
      _threadsSub = _service.watchThread(user.uid).listen((thread) {
        _threads = thread == null ? [] : [thread];
        notifyListeners();
      }, onError: _onError);
    }
    notifyListeners();
  }

  /// Stops listening (on sign out). Does not notify, so it is safe inside dispose().
  void stop() {
    _threadsSub?.cancel();
    _invigilatorsSub?.cancel();
    _threadsSub = null;
    _invigilatorsSub = null;
    _user = null;
    _threads = [];
    _invigilators = [];
    _error = null;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  void _onError(Object err) {
    debugPrint('Chat listener error: $err');
    _error = err.toString();
    notifyListeners();
  }

  // ---------- Queries ----------

  /// Conversations to show, most urgent first.
  List<ChatThread> get conversations {
    final user = _user;
    if (user == null) return [];

    if (!isChief) {
      return [
        _threads.isNotEmpty
            ? _threads.first
            : ChatThread.empty(
                chatId: user.uid,
                invigilatorName: user.fullName,
                hallId: user.hallId,
              ),
      ];
    }

    final byId = {for (final t in _threads) t.chatId: t};
    final result = <ChatThread>[];
    for (final u in _invigilators) {
      final existing = byId.remove(u.uid);
      result.add(
        existing == null
            ? ChatThread.empty(
                chatId: u.uid,
                invigilatorName: u.fullName,
                hallId: u.hallId,
              )
            : existing.copyWith(invigilatorName: u.fullName, hallId: u.hallId),
      );
    }
    result.addAll(
      byId.values,
    ); // conversations whose user profile we can't read

    result.sort((a, b) {
      if (a.hasActiveAlert != b.hasActiveAlert)
        return a.hasActiveAlert ? -1 : 1;
      final at = a.lastMessageAt;
      final bt = b.lastMessageAt;
      if (at != null && bt != null) return bt.compareTo(at);
      if (at != null) return -1;
      if (bt != null) return 1;
      return a.invigilatorName.compareTo(b.invigilatorName);
    });
    return result;
  }

  ChatThread? threadFor(String chatId) {
    for (final t in conversations) {
      if (t.chatId == chatId) return t;
    }
    return null;
  }

  /// Total unread messages for the signed-in user (drives the badge).
  int get unreadCount {
    final user = _user;
    if (user == null) return 0;
    return _threads.fold<int>(0, (sum, t) => sum + t.unreadFor(user.role));
  }

  Stream<List<ChatMessage>> watchMessages(String chatId) =>
      _service.watchMessages(chatId);

  /// The hall an invigilator is responsible for.
  static HallModel? hallFor(DashboardViewModel dash, ChatThread thread) {
    final byId = dash.hallById(thread.hallId);
    if (byId != null) return byId;
    for (final h in dash.halls) {
      if (h.invigilatorName.trim().toLowerCase() ==
          thread.invigilatorName.trim().toLowerCase()) {
        return h;
      }
    }
    return null;
  }

  // ---------- Commands ----------

  Future<void> sendText(ChatThread thread, String rawText) {
    final user = _user;
    final text = rawText.trim();
    if (user == null || text.isEmpty) return Future.value();
    return _service.send(thread: thread, sender: user, text: text);
  }

  Future<void> sendSOS({required ChatThread thread, required String text}) {
    final user = _user;

    if (user == null || user.role != 'invigilator' || text.trim().isEmpty) {
      return Future.value();
    }

    return _service.send(
      thread: thread,
      sender: user,
      text: text.trim(),
      sos: true,
    );
  }

  /// Chief only: sends an alert that carries the overdue trip's details.
  Future<void> sendOverdueAlert({
    required ChatThread thread,
    required TripModel trip,
    required String hallName,
    required Duration elapsed,
    required Duration limit,
  }) {
    final user = _user;
    if (user == null || user.role != 'chief') return Future.value();
    return _service.send(
      thread: thread,
      sender: user,
      text: overdueAlertText,
      preview: 'Student ${trip.matric} is overdue.',
      alert: {
        'tripId': trip.id,
        'matric': trip.matric,
        'hallName': hallName,
        'departedAt': trip.startedAt == null
            ? null
            : Timestamp.fromDate(trip.startedAt!),
        'elapsedSeconds': elapsed.inSeconds,
        'limitSeconds': limit.inSeconds,
      },
    );
  }

  Future<void> markRead(ChatThread thread) {
    final user = _user;
    if (user == null || thread.unreadFor(user.role) == 0) return Future.value();
    return _service.markRead(thread.chatId, user.role).catchError((Object err) {
      debugPrint('Failed to mark chat as read: $err');
    });
  }
}
