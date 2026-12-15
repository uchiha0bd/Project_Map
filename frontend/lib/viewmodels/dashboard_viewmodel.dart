import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/hall_model.dart';
import '../models/trip_model.dart';

enum StartTripResult { started, queued, invalidMatric, duplicate }

/// Holds the live state of every exam hall and trip.
/// Synced live with Cloud Firestore and cached locally on the phone.
class DashboardViewModel extends ChangeNotifier {
  static const Duration tripLimit = Duration(minutes: 6);
  static const Duration gracePeriod = Duration(minutes: 3);
  static const Duration maxTripCeiling = Duration(minutes: 30);
  static const int genderCapacityLimit = 2;

  static final RegExp _matricPattern = RegExp(r'^[A-Z]\d{2}[A-Z]{2}\d{4}$');

  List<HallModel> _halls = [];
  List<TripModel> _trips = [];
  final Set<String> _acknowledgedOverdueTripIds = {};

  StreamSubscription<QuerySnapshot>? _hallsSubscription;
  StreamSubscription<QuerySnapshot>? _tripsSubscription;
  Timer? _ticker;
  DateTime _now = DateTime.now();

  DashboardViewModel({bool seedDemoData = false}) {
    _initFirestoreListeners();

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _now = DateTime.now();
      if (_trips.any((t) => t.status == TripStatus.active)) {
        notifyListeners();
      }
    });
  }

  FirebaseFirestore? get _db {
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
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
    final db = _db;
    if (db == null) return;

    try {
      _hallsSubscription = db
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
                  invigilatorName:
                      data['invigilatorName'] as String? ?? 'Unassigned',
                );
              }).toList();

              notifyListeners();
            },
            onError: (error) {
              debugPrint('Firestore halls stream error: $error');
            },
          );

      _tripsSubscription = db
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
                  gender: normalizeGender(data['gender'] as String?),
                  status: _parseStatus(data['status'] as String?),
                  queuedAt: _parseDate(data['queuedAt']) ?? DateTime.now(),
                  startedAt: _parseDate(data['startedAt']),
                  returnedAt: _parseDate(data['returnedAt']),
                  isEscalated: data['isEscalated'] as bool? ?? false,
                );
              }).toList();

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

  // ---------- Hall Management ----------

  Future<String> addHall({
    required String name,
    required int maxCapacity,
  }) async {
    final db = _db;
    if (db == null) {
      final localId = 'hall_${DateTime.now().microsecondsSinceEpoch}';
      _halls.add(
        HallModel(
          id: localId,
          name: name.trim(),
          maxCapacity: maxCapacity,
        ),
      );
      notifyListeners();
      return localId;
    }

    final docRef = db.collection('halls').doc();

    await docRef.set({
      'id': docRef.id,
      'name': name.trim(),
      'maxCapacity': maxCapacity,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return docRef.id;
  }

  Future<void> deleteHall(String hallId) async {
    _halls.removeWhere((h) => h.id == hallId);
    notifyListeners();

    _db?.collection('halls').doc(hallId).delete().catchError((err) {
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

  List<TripModel> queue(String hallId) {
    final list = _trips
        .where((t) => t.hallId == hallId && t.status == TripStatus.queued)
        .toList();

    list.sort((a, b) => a.queuedAt.compareTo(b.queuedAt));
    return list;
  }

  List<TripModel> maleQueue(String hallId) =>
      queue(hallId).where((t) => t.isMale).toList();

  List<TripModel> femaleQueue(String hallId) =>
      queue(hallId).where((t) => t.isFemale).toList();

  int activeCount(String hallId) => activeTrips(hallId).length;

  int activeMaleCount(String hallId) =>
      activeTrips(hallId).where((t) => t.isMale).length;

  int activeFemaleCount(String hallId) =>
      activeTrips(hallId).where((t) => t.isFemale).length;

  int queuedMaleCount(String hallId) =>
      queue(hallId).where((t) => t.isMale).length;

  int queuedFemaleCount(String hallId) =>
      queue(hallId).where((t) => t.isFemale).length;

  bool isMaleFull(String hallId) =>
      activeMaleCount(hallId) >= genderCapacityLimit;

  bool isFemaleFull(String hallId) =>
      activeFemaleCount(hallId) >= genderCapacityLimit;

  bool isFullForGender(String hallId, String gender) {
    return normalizeGender(gender) == 'Female'
        ? isFemaleFull(hallId)
        : isMaleFull(hallId);
  }

  bool isFull(String hallId) => isMaleFull(hallId) && isFemaleFull(hallId);

  bool canApproveTrip(TripModel trip) {
    return trip.status == TripStatus.queued &&
        !isFullForGender(trip.hallId, trip.gender);
  }

  Duration elapsed(TripModel trip) {
    final actual = trip.elapsed(_now);

    if (trip.status == TripStatus.active && actual >= maxTripCeiling) {
      return maxTripCeiling;
    }

    return actual;
  }

  bool isOverdue(TripModel trip) {
    return trip.status == TripStatus.active && trip.elapsed(_now) >= tripLimit;
  }

  int overdueCount(String hallId) =>
      activeTrips(hallId).where(isOverdue).length;

  bool isAcknowledged(String tripId) =>
      _acknowledgedOverdueTripIds.contains(tripId);

  List<TripModel> unacknowledgedOverdueTrips(String hallId) {
    return activeTrips(hallId)
        .where(
          (t) => isOverdue(t) && !t.isEscalated && !isAcknowledged(t.id),
        )
        .toList();
  }

  List<TripModel> get escalatedTrips {
    final list = _trips
        .where((t) => t.status == TripStatus.active && t.isEscalated)
        .toList();
    list.sort(
      (a, b) =>
          (a.startedAt ?? a.queuedAt).compareTo(b.startedAt ?? b.queuedAt),
    );
    return list;
  }

  int get totalActive =>
      _trips.where((t) => t.status == TripStatus.active).length;

  int get totalQueued =>
      _trips.where((t) => t.status == TripStatus.queued).length;

  int get totalOverdue => _trips.where(isOverdue).length;

  List<TripModel> historyFor(String rawMatric) {
    final matric = normalizeMatric(rawMatric);

    final list = _trips
        .where((t) => t.matric == matric && t.status == TripStatus.returned)
        .toList();

    list.sort(
      (a, b) =>
          (b.startedAt ?? b.queuedAt).compareTo(a.startedAt ?? a.queuedAt),
    );

    return list;
  }

  List<TripModel> returnedTrips({String? hallId}) {
    final list = _trips
        .where(
          (t) =>
              t.status == TripStatus.returned &&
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

  bool wasOverdue(TripModel trip) => trip.elapsed(_now) >= tripLimit;

  // ---------- Commands ----------

  StartTripResult startTrip(
    String hallId,
    String rawMatric, {
    String gender = 'Male',
    String? sessionId,
  }) {
    final matric = normalizeMatric(rawMatric);

    if (!isValidMatric(matric)) {
      return StartTripResult.invalidMatric;
    }

    final alreadyOut = _trips.any(
      (t) => t.matric == matric && t.status != TripStatus.returned,
    );

    if (alreadyOut) return StartTripResult.duplicate;

    final normalizedGender = normalizeGender(gender);
    final now = DateTime.now();
    _now = now;

    final full = isFullForGender(hallId, normalizedGender);
    final status = full ? TripStatus.queued : TripStatus.active;

    final db = _db;
    final tempDocRef = db?.collection('trips').doc();
    final tripId =
        tempDocRef?.id ??
        'local_${now.microsecondsSinceEpoch}_${_trips.length}';

    final newTrip = TripModel(
      id: tripId,
      hallId: hallId,
      sessionId: sessionId,
      matric: matric,
      gender: normalizedGender,
      status: status,
      queuedAt: now,
      startedAt: full ? null : now,
      isEscalated: false,
    );

    _trips.add(newTrip);
    notifyListeners();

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
      'isEscalated': false,
    };

    tempDocRef?.set(tripData).catchError((err) {
      debugPrint('Failed to save trip to Firestore: $err');
    });

    return full ? StartTripResult.queued : StartTripResult.started;
  }

  /// Marks an active trip as returned and automatically promotes the next
  /// queued student of the SAME gender in that hall (if capacity allows).
  /// Returns the auto-approved [TripModel], or null if none was promoted.
  TripModel? returnTrip(String tripId) {
    final index = _trips.indexWhere((t) => t.id == tripId);
    if (index == -1) return null;

    final returningTrip = _trips[index];
    final now = DateTime.now();
    _now = now;

    _acknowledgedOverdueTripIds.remove(tripId);

    _update(
      tripId,
      (t) => t.copyWith(status: TripStatus.returned, returnedAt: now),
    );

    _db
        ?.collection('trips')
        .doc(tripId)
        .update({'status': 'returned', 'returnedAt': now.toIso8601String()})
        .catchError((err) {
          debugPrint('Failed to update returned trip in Firestore: $err');
        });

    // Auto-approve the next waiting student of the SAME gender.
    if (!isFullForGender(returningTrip.hallId, returningTrip.gender)) {
      final sameGenderWaiting = queue(returningTrip.hallId)
          .where((t) => t.isMale == returningTrip.isMale)
          .toList();

      if (sameGenderWaiting.isNotEmpty) {
        final nextTrip = sameGenderWaiting.first;
        final promoted = nextTrip.copyWith(
          status: TripStatus.active,
          startedAt: now,
        );

        _update(nextTrip.id, (_) => promoted);

        _db
            ?.collection('trips')
            .doc(nextTrip.id)
            .update({'status': 'active', 'startedAt': now.toIso8601String()})
            .catchError((err) {
              debugPrint('Failed to auto-approve queued trip: $err');
            });

        return promoted;
      }
    }

    return null;
  }

  bool approveNext(String hallId, {String? gender}) {
    final waiting = queue(hallId);
    if (waiting.isEmpty) return false;

    TripModel? candidate;
    for (final trip in waiting) {
      if (gender != null &&
          normalizeGender(trip.gender) != normalizeGender(gender)) {
        continue;
      }
      if (!isFullForGender(hallId, trip.gender)) {
        candidate = trip;
        break;
      }
    }

    if (candidate == null) return false;

    final now = DateTime.now();
    _now = now;

    _update(
      candidate.id,
      (t) => t.copyWith(status: TripStatus.active, startedAt: now),
    );

    _db
        ?.collection('trips')
        .doc(candidate.id)
        .update({'status': 'active', 'startedAt': now.toIso8601String()})
        .catchError((err) {
          debugPrint('Failed to approve queued trip in Firestore: $err');
        });

    return true;
  }

  bool approveTripById(String tripId) {
    final index = _trips.indexWhere((t) => t.id == tripId);
    if (index == -1) return false;

    final trip = _trips[index];
    if (!canApproveTrip(trip)) return false;

    final now = DateTime.now();
    _now = now;

    _update(
      tripId,
      (t) => t.copyWith(status: TripStatus.active, startedAt: now),
    );

    _db
        ?.collection('trips')
        .doc(tripId)
        .update({'status': 'active', 'startedAt': now.toIso8601String()})
        .catchError((err) {
          debugPrint('Failed to approve trip in Firestore: $err');
        });

    return true;
  }

  void acknowledgeOverdueTrip(String tripId) {
    _acknowledgedOverdueTripIds.add(tripId);
    notifyListeners();
  }

  void escalateTrip(String tripId) {
    final index = _trips.indexWhere((t) => t.id == tripId);
    if (index == -1) return;

    final trip = _trips[index];
    if (trip.status != TripStatus.active) return;

    _acknowledgedOverdueTripIds.add(tripId);
    if (!trip.isEscalated) {
      _update(tripId, (t) => t.copyWith(isEscalated: true));

      _db
          ?.collection('trips')
          .doc(tripId)
          .update({'isEscalated': true})
          .catchError((err) {
            debugPrint('Failed to escalate trip in Firestore: $err');
          });
    } else {
      notifyListeners();
    }
  }

  void cancelQueued(String tripId) {
    _trips.removeWhere((t) => t.id == tripId && t.status == TripStatus.queued);

    notifyListeners();

    _db?.collection('trips').doc(tripId).delete().catchError((err) {
      debugPrint('Failed to delete queued trip from Firestore: $err');
    });
  }

  // ---------- Helpers ----------

  static String normalizeMatric(String raw) => raw.trim().toUpperCase();

  static String normalizeGender(String? raw) {
    return (raw ?? '').trim().toLowerCase() == 'female' ? 'Female' : 'Male';
  }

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