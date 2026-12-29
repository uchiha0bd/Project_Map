enum TripStatus { queued, active, returned, timedOut }

/// One washroom trip or a request waiting in the queue.
class TripModel {
  final String id;
  final String hallId;
  final String? sessionId;
  final String matric;
  final String gender;
  final TripStatus status;
  final DateTime queuedAt;
  final DateTime? startedAt;
  final DateTime? returnedAt;
  final DateTime? timedOutAt;
  final int allowedTripMinutes;

  // Human intervention pause tracking
  final bool isPaused;
  final DateTime? pausedAt;
  final int pausedSeconds;

  const TripModel({
    required this.id,
    required this.hallId,
    this.sessionId,
    required this.matric,
    this.gender = '',
    required this.status,
    required this.queuedAt,
    this.startedAt,
    this.returnedAt,
    this.timedOutAt,
    this.allowedTripMinutes = 10,
    this.isPaused = false,
    this.pausedAt,
    this.pausedSeconds = 0,
  });

  bool get wasTimedOut => timedOutAt != null;

  TripModel copyWith({
    TripStatus? status,
    DateTime? startedAt,
    DateTime? returnedAt,
    DateTime? timedOutAt,
    String? sessionId,
    int? allowedTripMinutes,
    bool? isPaused,
    DateTime? pausedAt,
    bool clearPausedAt = false,
    int? pausedSeconds,
  }) {
    return TripModel(
      id: id,
      hallId: hallId,
      sessionId: sessionId ?? this.sessionId,
      matric: matric,
      gender: gender,
      status: status ?? this.status,
      queuedAt: queuedAt,
      startedAt: startedAt ?? this.startedAt,
      returnedAt: returnedAt ?? this.returnedAt,
      timedOutAt: timedOutAt ?? this.timedOutAt,
      allowedTripMinutes: allowedTripMinutes ?? this.allowedTripMinutes,
      isPaused: isPaused ?? this.isPaused,
      pausedAt: clearPausedAt ? null : (pausedAt ?? this.pausedAt),
      pausedSeconds: pausedSeconds ?? this.pausedSeconds,
    );
  }

  /// Freezes elapsed time when paused, returned, or automatically timed out.
  Duration elapsed(DateTime now) {
    if (startedAt == null) return Duration.zero;

    final end = isPaused && pausedAt != null
        ? pausedAt!
        : (timedOutAt ?? returnedAt ?? now);

    final total = end.difference(startedAt!) - Duration(seconds: pausedSeconds);
    return total.isNegative ? Duration.zero : total;
  }
}
