/// Where code that handles an unexpected error reports it, so a caught
/// failure is still visible (Crashlytics non-fatals in release builds).
///
/// Lives in data/ so the data layer can report without importing platform/;
/// `CrashReporter` (lib/platform/crash/) extends it. Never pass PII: no
/// e-mail, user name, Firebase uid or request body, in [recordNonFatal]'s
/// `keys` or in [log].
abstract interface class ErrorSink {
  /// Records a caught error as a non-fatal. [reason] is a short, stable
  /// snake_case tag (`game_load`, `sync_rejected`, ...): implementations
  /// group and rate-limit by it, so never put variable data in it; use
  /// [keys] for that (short strings or numbers).
  void recordNonFatal(Object error, StackTrace? stack, {required String reason, Map<String, Object>? keys});

  /// A breadcrumb: a short line kept with the next crash or non-fatal.
  void log(String message);
}

class NoOpErrorSink implements ErrorSink {
  const NoOpErrorSink();
  @override
  void recordNonFatal(Object error, StackTrace? stack, {required String reason, Map<String, Object>? keys}) {}
  @override
  void log(String message) {}
}
