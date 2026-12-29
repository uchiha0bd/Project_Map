import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/hall_model.dart';
import '../models/trip_model.dart';

enum StartTripResult {
  started,
  queued,
  invalidMatric,
  invalidGender,
  duplicate,
}

/// Holds the live state of every exam hall and trip.
/// Synced live with Cloud Firestore.
class DashboardViewModel extends ChangeNotifier {
  static const Duration gracePeriod = Duration(minutes: 3);

  static const int maleCapacity = 2;
  static const int femaleCapacity = 2;

  static final RegExp _matricPattern = RegExp(r'^[A-Z]\d{2}[A-Z]{2}\d{4}$');

  final FirebaseFirestore? _firestore;
  final bool _enableFirestoreSync;

  List<HallModel> _halls = [];
  List<TripModel> _trips = [];

  StreamSubscription<QuerySnapshot>? _hallsSubscription;
  StreamSubscription<QuerySnapshot>? _tripsSubscription;

  Timer? _ticker;
  DateTime _now = DateTime.now();

  // Prevents repeated timeout writes while Firestore updates arrive.
  final Set<String> _timeoutWritesInProgress = {};

  DashboardViewModel({
    bool seedDemoData = false,
    bool enableFirestoreSync = true,
    FirebaseFirestore? firestore,
  }) : _enableFirestoreSync = enableFirestoreSync,
       _firestore = enableFirestoreSync
           ? firestore ?? FirebaseFirestore.instance
           : null {
    if (_enableFirestoreSync) {
      _initFirestoreListeners();
    }

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _now = DateTime.now();

      _reconcileExpiredTrips();

      if (_trips.any((t) => t.status == TripStatus.active && !t.isPaused)) {
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _hallsSubscription?.cancel();
    _tripsSubscription?.cancel();
    super.dispose();
  }

  // ---------- Firestore Synchronization ----------

  void _initFirestoreListeners() {
    final firestore = _firestore;
    if (firestore == null) return;

    try {
      _hallsSubscription = firestore
          .collection('halls')
          .snapshots()
          .listen(
            (snapshot) {
              _halls = snapshot.docs.map((doc) {
                final data = doc.data();

                return HallModel(
                  id: doc.id,
                  name: data['name'] as String? ?? 'Unnamed Hall',
                  maxCapacity: (data['maxCapacity'] as num?)?.toInt() ?? 2,
                );
              }).toList();

              notifyListeners();
            },
            onError: (error) {
              debugPrint('Firestore halls stream error: $error');
            },
          );

      _tripsSubscription = firestore
          .collection('trips')
          .snapshots()
          .listen(
            (snapshot) {
              _trips = snapshot.docs.map((doc) {
                final data = doc.data();

                return TripModel(
                  id: doc.id,
                  hallId: data['hallId'] as String? ?? '',
                  sessionId: data['sessionId'] as String?,
                  matric: data['matric'] as String? ?? '',
                  gender: data['gender'] as String? ?? '',
                  status: _parseStatus(data['status'] as String?),
                  queuedAt: _parseDate(data['queuedAt']) ?? DateTime.now(),
                  startedAt: _parseDate(data['startedAt']),
                  returnedAt: _parseDate(data['returnedAt']),
                  timedOutAt: _parseDate(data['timedOutAt']),
                  allowedTripMinutes:
                      (data['allowedTripMinutes'] as num?)?.toInt() ?? 10,
                  isPaused: data['isPaused'] as bool? ?? false,
                  pausedAt: _parseDate(data['pausedAt']),
                  pausedSeconds: (data['pausedSeconds'] as num?)?.toInt() ?? 0,
                );
              }).toList();

              _now = DateTime.now();
              _reconcileExpiredTrips();
              notifyListeners();
            },
            onError: (error) {
              debugPrint('Firestore trips stream error: $error');
            },
          );
    } catch (e) {
      debugPrint('Firestore initialization failed: $e');
    }
  }

  TripStatus _parseStatus(String? status) {
    switch (status) {
      case 'queued':
        return TripStatus.queued;
      case 'returned':
        return TripStatus.returned;
      case 'timedOut':
        return TripStatus.timedOut;
      case 'active':
      default:
        return TripStatus.active;
    }
  }

  DateTime? _parseDate(dynamic val) {
    if (val == null) return null;
    if (val is Timestamp) return val.toDate();
    if (val is String) return DateTime.tryParse(val);
    return null;
  }

  String _newLocalId() {
    return 'local_${DateTime.now().microsecondsSinceEpoch}';
  }

  // ---------- Automatic Timeout ----------

  DateTime? _timeoutDeadline(TripModel trip) {
    final startedAt = trip.startedAt;
    if (startedAt == null || trip.isPaused) return null;

    return startedAt
        .add(Duration(minutes: trip.allowedTripMinutes))
        .add(Duration(seconds: trip.pausedSeconds))
        .add(gracePeriod);
  }

  void _reconcileExpiredTrips() {
    final now = DateTime.now();

    final expiredTrips = _trips.where((trip) {
      if (trip.status != TripStatus.active || trip.isPaused) return false;

      final deadline = _timeoutDeadline(trip);
      return deadline != null && !now.isBefore(deadline);
    }).toList();

    for (final trip in expiredTrips) {
      if (_timeoutWritesInProgress.contains(trip.id)) continue;

      final deadline = _timeoutDeadline(trip)!;

      _timeoutWritesInProgress.add(trip.id);

      _update(
        trip.id,
        (current) => current.status == TripStatus.active
            ? current.copyWith(
                status: TripStatus.timedOut,
                timedOutAt: deadline,
              )
            : current,
      );

      final firestore = _firestore;

      if (firestore == null || trip.id.startsWith('local_')) {
        _timeoutWritesInProgress.remove(trip.id);
        continue;
      }

      _writeTimeoutIfStillActive(trip.id, deadline);
    }
  }

  Future<void> _writeTimeoutIfStillActive(
    String tripId,
    DateTime deadline,
  ) async {
    final firestore = _firestore;
    if (firestore == null) {
      _timeoutWritesInProgress.remove(tripId);
      return;
    }

    try {
      final ref = firestore.collection('trips').doc(tripId);

      await firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);

        if (!snapshot.exists) return;

        final data = snapshot.data();
        if (data?['status'] != 'active' || data?['isPaused'] == true) return;

        transaction.update(ref, {
          'status': 'timedOut',
          'timedOutAt': deadline.toIso8601String(),
        });
      });
    } catch (error) {
      debugPrint('Failed to save trip timeout: $error');
    } finally {
      _timeoutWritesInProgress.remove(tripId);
    }
  }

  // ---------- Hall Management ----------

  Future<String> addHall({
    required String name,
    required int maxCapacity,
  }) async {
    final firestore = _firestore;

    if (firestore == null) {
      final id = _newLocalId();

      _halls.add(
        HallModel(id: id, name: name.trim(), maxCapacity: maxCapacity),
      );

      notifyListeners();
      return id;
    }

    final docRef = firestore.collection('halls').doc();

    await docRef.set({
      'id': docRef.id,
      'name': name.trim(),
      'maxCapacity': maxCapacity,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return docRef.id;
  }

  /// Updates an existing hall's name and max capacity (via Long-Press Venue Edit).
  Future<void> updateHall({
    required String hallId,
    required String name,
    required int maxCapacity,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty || maxCapacity <= 0) return;

    final index = _halls.indexWhere((h) => h.id == hallId);
    if (index != -1) {
      _halls[index] = HallModel(
        id: hallId,
        name: trimmedName,
        maxCapacity: maxCapacity,
      );
      notifyListeners();
    }

    final firestore = _firestore;
    if (firestore == null || hallId.startsWith('local_')) return;

    await firestore
        .collection('halls')
        .doc(hallId)
        .update({'name': trimmedName, 'maxCapacity': maxCapacity})
        .catchError((err) {
          debugPrint('Failed to update hall in Firestore: $err');
        });
  }

  Future<void> deleteHall(String hallId) async {
    _halls.removeWhere((h) => h.id == hallId);
    notifyListeners();

    final firestore = _firestore;
    if (firestore == null) return;

    firestore.collection('halls').doc(hallId).delete().catchError((err) {
      debugPrint('Failed to delete hall from Firestore: $err');
    });
  }

  // ---------- Queries ----------

  List<HallModel> get halls => List.unmodifiable(_halls);

  HallModel? hallById(String id) {
    for (final h in _halls) {
      if (h.id == id) return h;
    }
    return null;
  }

  List<TripModel> activeTrips(String hallId) {
    final list = _trips
        .where((t) => t.hallId == hallId && t.status == TripStatus.active)
        .toList();

    list.sort(
      (a, b) =>
          (a.startedAt ?? a.queuedAt).compareTo(b.startedAt ?? b.queuedAt),
    );

    return list;
  }

  List<TripModel> timedOutTrips({String? hallId}) {
    final list = _trips
        .where(
          (t) =>
              t.status == TripStatus.timedOut &&
              t.startedAt != null &&
              (hallId == null || t.hallId == hallId),
        )
        .toList();

    list.sort(
      (a, b) =>
          (b.startedAt ?? b.queuedAt).compareTo(a.startedAt ?? a.queuedAt),
    );

    return list;
  }

  List<TripModel> queue(String hallId) {
    final list = _trips
        .where((t) => t.hallId == hallId && t.status == TripStatus.queued)
        .toList();

    list.sort((a, b) => a.queuedAt.compareTo(b.queuedAt));
    return list;
  }

  int activeCount(String hallId) => activeTrips(hallId).length;

  bool isFull(String hallId) {
    final hall = hallById(hallId);
    return hall != null && activeCount(hallId) >= hall.maxCapacity;
  }

  int activeGenderCount(String hallId, String gender) {
    final normalized = gender.trim().toLowerCase();
    if (normalized != 'male' && normalized != 'female') return 0;

    return activeTrips(hallId).where((trip) {
      final tripGender = trip.gender.trim().toLowerCase();

      return tripGender.isEmpty ||
          (normalized == 'male' && tripGender == 'male') ||
          (normalized == 'female' && tripGender == 'female');
    }).length;
  }

  bool isGenderFull(String hallId, String gender) {
    final normalized = gender.trim().toLowerCase();

    if (normalized == 'male') {
      return activeGenderCount(hallId, normalized) >= maleCapacity;
    }

    if (normalized == 'female') {
      return activeGenderCount(hallId, normalized) >= femaleCapacity;
    }

    return true;
  }

  bool requiresQueue(String hallId, String gender) {
    return isFull(hallId) || isGenderFull(hallId, gender);
  }

  bool canApproveQueuedTrip(String hallId, String tripId) {
    final waiting = queue(hallId);
    final index = waiting.indexWhere((trip) => trip.id == tripId);

    if (index == -1) return false;

    final trip = waiting[index];
    final gender = trip.gender.trim().toLowerCase();

    if (gender != 'male' && gender != 'female') return false;
    if (isFull(hallId) || isGenderFull(hallId, gender)) return false;

    return !waiting
        .take(index)
        .any((earlier) => earlier.gender.trim().toLowerCase() == gender);
  }

  Duration elapsed(TripModel trip) => trip.elapsed(_now);

  bool isOverdue(TripModel trip) {
    return trip.status == TripStatus.active &&
        elapsed(trip) >= Duration(minutes: trip.allowedTripMinutes);
  }

  bool isInGracePeriod(TripModel trip) {
    if (trip.status != TripStatus.active || !isOverdue(trip)) {
      return false;
    }

    return elapsed(trip) <
        Duration(minutes: trip.allowedTripMinutes) + gracePeriod;
  }

  Duration graceRemaining(TripModel trip) {
    final total = Duration(minutes: trip.allowedTripMinutes) + gracePeriod;
    final remaining = total - elapsed(trip);

    return remaining.isNegative ? Duration.zero : remaining;
  }

  int overdueCount(String hallId) =>
      activeTrips(hallId).where(isOverdue).length;

  int get totalActive =>
      _trips.where((t) => t.status == TripStatus.active).length;

  int get totalQueued =>
      _trips.where((t) => t.status == TripStatus.queued).length;

  int get totalOverdue => _trips.where(isOverdue).length;

  List<TripModel> historyFor(String rawMatric) {
    final matric = normalizeMatric(rawMatric);

    final list = _trips
        .where(
          (t) =>
              t.matric == matric &&
              (t.status == TripStatus.returned ||
                  t.status == TripStatus.timedOut),
        )
        .toList();

    list.sort(
      (a, b) =>
          (b.startedAt ?? b.queuedAt).compareTo(a.startedAt ?? a.queuedAt),
    );

    return list;
  }

  /// Finished trips, including automatic timeouts.
  List<TripModel> returnedTrips({String? hallId}) {
    final list = _trips
        .where(
          (t) =>
              (t.status == TripStatus.returned ||
                  t.status == TripStatus.timedOut) &&
              t.startedAt != null &&
              (hallId == null || t.hallId == hallId),
        )
        .toList();

    list.sort(
      (a, b) =>
          (b.startedAt ?? b.queuedAt).compareTo(a.startedAt ?? a.queuedAt),
    );

    return list;
  }

  bool wasOverdue(TripModel trip) {
    return trip.elapsed(_now) >= Duration(minutes: trip.allowedTripMinutes);
  }

  // ---------- Commands ----------

  StartTripResult startTrip(
    String hallId,
    String rawMatric, {
    required String gender,
    String? sessionId,
    int allowedTripMinutes = 10,
  }) {
    final matric = normalizeMatric(rawMatric);

    if (!isValidMatric(matric)) {
      return StartTripResult.invalidMatric;
    }

    final normalizedGender = gender.trim().toLowerCase();

    if (normalizedGender != 'male' && normalizedGender != 'female') {
      return StartTripResult.invalidGender;
    }

    final alreadyOut = _trips.any(
      (t) =>
          t.matric == matric &&
          (t.status == TripStatus.queued ||
              t.status == TripStatus.active ||
              t.status == TripStatus.timedOut),
    );

    if (alreadyOut) return StartTripResult.duplicate;

    if (allowedTripMinutes <= 0) {
      return StartTripResult.invalidMatric;
    }

    final now = DateTime.now();
    _now = now;

    final full = requiresQueue(hallId, normalizedGender);
    final status = full ? TripStatus.queued : TripStatus.active;

    final firestore = _firestore;
    final docRef = firestore?.collection('trips').doc();
    final tripId = docRef?.id ?? _newLocalId();

    final newTrip = TripModel(
      id: tripId,
      hallId: hallId,
      sessionId: sessionId,
      matric: matric,
      gender: normalizedGender,
      status: status,
      queuedAt: now,
      startedAt: full ? null : now,
      allowedTripMinutes: allowedTripMinutes,
      isPaused: false,
      pausedAt: null,
      pausedSeconds: 0,
    );

    _trips.add(newTrip);
    notifyListeners();

    if (docRef != null) {
      final tripData = {
        'id': tripId,
        'hallId': hallId,
        'sessionId': sessionId,
        'matric': matric,
        'gender': normalizedGender,
        'status': full ? 'queued' : 'active',
        'queuedAt': now.toIso8601String(),
        'startedAt': full ? null : now.toIso8601String(),
        'returnedAt': null,
        'timedOutAt': null,
        'allowedTripMinutes': allowedTripMinutes,
        'isPaused': false,
        'pausedAt': null,
        'pausedSeconds': 0,
      };

      docRef.set(tripData).catchError((err) {
        debugPrint('Failed to save trip to Firestore: $err');
      });
    }

    return full ? StartTripResult.queued : StartTripResult.started;
  }

  /// Human Intervention: Pause or Resume an active student trip timer.
  void togglePauseTrip(String tripId) {
    final index = _trips.indexWhere((t) => t.id == tripId);
    if (index == -1) return;

    final current = _trips[index];
    if (current.status != TripStatus.active) return;

    final now = DateTime.now();
    _now = now;

    if (!current.isPaused) {
      // Pause timer
      _update(tripId, (t) => t.copyWith(isPaused: true, pausedAt: now));

      final firestore = _firestore;
      if (firestore != null && !tripId.startsWith('local_')) {
        firestore
            .collection('trips')
            .doc(tripId)
            .update({'isPaused': true, 'pausedAt': now.toIso8601String()})
            .catchError((err) {
              debugPrint('Failed to pause trip in Firestore: $err');
            });
      }
    } else {
      // Resume timer and accumulate paused seconds
      final extraSeconds = current.pausedAt != null
          ? now.difference(current.pausedAt!).inSeconds
          : 0;
      final newPausedSeconds =
          current.pausedSeconds + (extraSeconds > 0 ? extraSeconds : 0);

      _update(
        tripId,
        (t) => t.copyWith(
          isPaused: false,
          clearPausedAt: true,
          pausedSeconds: newPausedSeconds,
        ),
      );

      final firestore = _firestore;
      if (firestore != null && !tripId.startsWith('local_')) {
        firestore
            .collection('trips')
            .doc(tripId)
            .update({
              'isPaused': false,
              'pausedAt': null,
              'pausedSeconds': newPausedSeconds,
            })
            .catchError((err) {
              debugPrint('Failed to resume trip in Firestore: $err');
            });
      }
    }
  }

  /// Human Intervention: Extend an active trip's allowed limit (e.g. +2 mins).
  void extendTrip(String tripId, {int extraMinutes = 2}) {
    final index = _trips.indexWhere((t) => t.id == tripId);
    if (index == -1) return;

    final current = _trips[index];
    if (current.status != TripStatus.active) return;

    final newLimit = current.allowedTripMinutes + extraMinutes;

    _update(tripId, (t) => t.copyWith(allowedTripMinutes: newLimit));

    final firestore = _firestore;
    if (firestore != null && !tripId.startsWith('local_')) {
      firestore
          .collection('trips')
          .doc(tripId)
          .update({'allowedTripMinutes': newLimit})
          .catchError((err) {
            debugPrint('Failed to extend trip in Firestore: $err');
          });
    }
  }

  /// Records a confirmed physical return.
  /// If the trip previously timed out, timedOutAt is preserved.
  /// If the trip was paused, final paused seconds are recorded.
  Future<void> returnTrip(String tripId) async {
    final tripIndex = _trips.indexWhere((t) => t.id == tripId);
    if (tripIndex == -1) return;

    final current = _trips[tripIndex];

    if (current.status != TripStatus.active &&
        current.status != TripStatus.timedOut) {
      return;
    }

    final now = DateTime.now();
    _now = now;

    int finalPausedSeconds = current.pausedSeconds;
    if (current.isPaused && current.pausedAt != null) {
      final extra = now.difference(current.pausedAt!).inSeconds;
      if (extra > 0) finalPausedSeconds += extra;
    }

    _update(
      tripId,
      (t) => t.copyWith(
        status: TripStatus.returned,
        returnedAt: now,
        isPaused: false,
        clearPausedAt: true,
        pausedSeconds: finalPausedSeconds,
      ),
    );

    final firestore = _firestore;
    if (firestore == null || tripId.startsWith('local_')) return;

    try {
      final ref = firestore.collection('trips').doc(tripId);

      await firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);

        if (!snapshot.exists) return;

        final status = snapshot.data()?['status'];

        if (status != 'active' && status != 'timedOut') return;

        transaction.update(ref, {
          'status': 'returned',
          'returnedAt': now.toIso8601String(),
          'isPaused': false,
          'pausedAt': null,
          'pausedSeconds': finalPausedSeconds,
        });
      });
    } catch (error) {
      debugPrint('Failed to update returned trip in Firestore: $error');
    }
  }

  bool approveQueuedTrip(String hallId, String tripId) {
    if (!canApproveQueuedTrip(hallId, tripId)) return false;

    final nextTrip = queue(hallId).firstWhere((trip) => trip.id == tripId);
    final now = DateTime.now();
    _now = now;

    _update(
      nextTrip.id,
      (t) => t.copyWith(status: TripStatus.active, startedAt: now),
    );

    final firestore = _firestore;

    if (firestore != null) {
      firestore
          .collection('trips')
          .doc(nextTrip.id)
          .update({'status': 'active', 'startedAt': now.toIso8601String()})
          .catchError((err) {
            debugPrint('Failed to approve queued trip in Firestore: $err');
          });
    }

    return true;
  }

  void cancelQueued(String tripId) {
    _trips.removeWhere((t) => t.id == tripId && t.status == TripStatus.queued);

    notifyListeners();

    final firestore = _firestore;
    if (firestore == null) return;

    firestore.collection('trips').doc(tripId).delete().catchError((err) {
      debugPrint('Failed to delete queued trip from Firestore: $err');
    });
  }

  // ---------- Helpers ----------

  static String normalizeMatric(String raw) => raw.trim().toUpperCase();

  static bool isValidMatric(String matric) => _matricPattern.hasMatch(matric);

  static String formatDuration(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');

    return '$m:$s';
  }

  void _update(String id, TripModel Function(TripModel) change) {
    final i = _trips.indexWhere((t) => t.id == id);

    if (i == -1) return;

    _trips[i] = change(_trips[i]);
    notifyListeners();
  }
}
