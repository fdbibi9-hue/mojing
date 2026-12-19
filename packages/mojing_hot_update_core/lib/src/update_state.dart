/// Update state machine. The UI only renders [UpdateSnapshot]s; it never drives
/// low-level work itself.
library;

enum UpdatePhase {
  /// Nothing running.
  idle,

  /// Fetching manifest.json.
  checking,

  /// A newer release is available and waits for confirmation.
  available,

  /// Manifest fetched, nothing to do.
  upToDate,

  /// Downloading the package (resumable).
  downloading,

  /// Verifying size + sha256 of the downloaded package (Rust).
  verifying,

  /// Applying a diff package on the active resources (Rust bsdiff).
  patching,

  /// Unzipping a full package into staging (Rust).
  extracting,

  /// Atomic directory switch (Rust).
  switching,

  /// New resources are active.
  success,

  /// Terminal failure, see [UpdateSnapshot.error].
  failed,
}

enum UpdateErrorKind {
  noNetwork,
  timeout,
  httpStatus,
  manifestInvalid,
  cellularNotAllowed,
  diskSpace,
  hashMismatch,
  zipCorrupt,
  patchFailed,
  io,
  switchRolledBack,
  switchFailed,
  incompatible,
  locked,
  cancelled,
  unknown,
}

class UpdateError {
  final UpdateErrorKind kind;
  final String message;

  /// Whether a later retry can succeed without user action (network, timeouts...).
  bool get retryable => const {
        UpdateErrorKind.noNetwork,
        UpdateErrorKind.timeout,
        UpdateErrorKind.httpStatus,
        UpdateErrorKind.hashMismatch,
        UpdateErrorKind.io,
        UpdateErrorKind.locked,
      }.contains(kind);

  const UpdateError(this.kind, this.message);

  @override
  String toString() => 'UpdateError(${kind.name}): $message';
}

class UpdateSnapshot {
  final UpdatePhase phase;

  /// Downloaded bytes / total bytes for [UpdatePhase.downloading].
  final int received;
  final int total;

  /// Bytes per second, smoothed.
  final int speed;
  final String? targetVersion;
  final String? activeVersion;
  final UpdateError? error;

  /// True when the new resources need an app restart to be fully visible.
  final bool restartSuggested;

  const UpdateSnapshot({
    required this.phase,
    this.received = 0,
    this.total = 0,
    this.speed = 0,
    this.targetVersion,
    this.activeVersion,
    this.error,
    this.restartSuggested = false,
  });

  static const UpdateSnapshot initial = UpdateSnapshot(phase: UpdatePhase.idle);

  double? get progress => total > 0 ? (received / total).clamp(0.0, 1.0) : null;

  bool get isBusy => const {
        UpdatePhase.checking,
        UpdatePhase.downloading,
        UpdatePhase.verifying,
        UpdatePhase.patching,
        UpdatePhase.extracting,
        UpdatePhase.switching,
      }.contains(phase);

  UpdateSnapshot copyWith({
    UpdatePhase? phase,
    int? received,
    int? total,
    int? speed,
    String? targetVersion,
    String? activeVersion,
    UpdateError? error,
    bool clearError = false,
    bool? restartSuggested,
  }) =>
      UpdateSnapshot(
        phase: phase ?? this.phase,
        received: received ?? this.received,
        total: total ?? this.total,
        speed: speed ?? this.speed,
        targetVersion: targetVersion ?? this.targetVersion,
        activeVersion: activeVersion ?? this.activeVersion,
        error: clearError ? null : (error ?? this.error),
        restartSuggested: restartSuggested ?? this.restartSuggested,
      );
}

class IllegalTransitionError extends StateError {
  IllegalTransitionError(UpdatePhase from, UpdatePhase to)
      : super('illegal update transition ${from.name} -> ${to.name}');
}

/// Allowed transitions. Anything not listed is a programming error.
class UpdateStateMachine {
  static const Map<UpdatePhase, Set<UpdatePhase>> transitions = {
    UpdatePhase.idle: {UpdatePhase.checking, UpdatePhase.downloading, UpdatePhase.verifying, UpdatePhase.failed},
    UpdatePhase.checking: {UpdatePhase.available, UpdatePhase.upToDate, UpdatePhase.failed, UpdatePhase.idle},
    UpdatePhase.available: {UpdatePhase.downloading, UpdatePhase.idle, UpdatePhase.checking, UpdatePhase.failed},
    UpdatePhase.upToDate: {UpdatePhase.idle, UpdatePhase.checking},
    UpdatePhase.downloading: {UpdatePhase.verifying, UpdatePhase.failed, UpdatePhase.idle},
    UpdatePhase.verifying: {
      UpdatePhase.extracting,
      UpdatePhase.patching,
      UpdatePhase.downloading,
      UpdatePhase.failed,
    },
    UpdatePhase.patching: {UpdatePhase.switching, UpdatePhase.downloading, UpdatePhase.failed},
    UpdatePhase.extracting: {UpdatePhase.switching, UpdatePhase.failed},
    UpdatePhase.switching: {UpdatePhase.success, UpdatePhase.failed},
    UpdatePhase.success: {UpdatePhase.idle, UpdatePhase.checking},
    UpdatePhase.failed: {UpdatePhase.idle, UpdatePhase.checking, UpdatePhase.downloading},
  };

  UpdateSnapshot _current = UpdateSnapshot.initial;
  final void Function(UpdateSnapshot)? onChange;

  UpdateStateMachine({this.onChange});

  UpdateSnapshot get current => _current;

  static bool canTransition(UpdatePhase from, UpdatePhase to) =>
      from == to || (transitions[from]?.contains(to) ?? false);

  /// Move to [snapshot.phase]; same-phase updates (progress) are always allowed.
  void emit(UpdateSnapshot snapshot) {
    if (!canTransition(_current.phase, snapshot.phase)) {
      throw IllegalTransitionError(_current.phase, snapshot.phase);
    }
    _current = snapshot;
    onChange?.call(snapshot);
  }

  void update(UpdateSnapshot Function(UpdateSnapshot s) f) => emit(f(_current));
}
