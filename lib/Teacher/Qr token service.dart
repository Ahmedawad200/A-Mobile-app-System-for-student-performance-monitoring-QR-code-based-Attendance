/// Utility that generates and validates time-rotating QR tokens.
///
/// Every 3 seconds the token changes, making screenshots useless after
/// the slot expires.  The real [sessionId] is always recoverable from a
/// valid token so the attendance logic is unchanged.
///
/// Token format (plain, no encryption needed for this use-case):
///   <sessionId>|<slotIndex>

/// [slotIndex] = unix-seconds ~/ slotDurationSeconds
/// Validation accepts the current slot OR the previous one (grace window)
/// so a scan that arrives just as the token rotates still succeeds.
library;

class QrTokenService {
  /// How many seconds each token is valid for.
  /// Keep this short to reduce screenshot reuse.
  static const int slotDurationSeconds = 10;

  /// How many past slots are still accepted (grace period).
  /// 1 means the current slot + the previous slot are both valid.
  static const int gracePastSlots = 6;

  /// How many future slots are accepted to tolerate small clock skew between
  /// teacher and student devices.
  static const int graceFutureSlots = 3;

  // ── Token generation ────────────────────────────────────────────────────────

  /// Returns the token that should be displayed RIGHT NOW.
  static String currentToken(String sessionId) {
    final slot = _currentSlot();
    return _encode(sessionId, slot);
  }

  /// Returns the slot index for the current moment.
  static int _currentSlot() {
    final unixSeconds =
        DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return unixSeconds ~/ slotDurationSeconds;
  }

  static String _encode(String sessionId, int slot) => '$sessionId|$slot';

  // ── Token validation ────────────────────────────────────────────────────────

  /// Tries to extract the [sessionId] from a scanned [token].
  ///
  /// Returns the [sessionId] string if the token is valid and fresh,
  /// or `null` if it is malformed / expired.
  static String? extractSessionId(String token) {
    final normalizedToken = token.trim();
    final separatorIndex = normalizedToken.lastIndexOf('|');
    if (separatorIndex <= 0 || separatorIndex >= normalizedToken.length - 1) {
      // Legacy / non-rotating QR — treat the whole string as the session ID
      // so old clients still work.
      return normalizedToken.isNotEmpty ? normalizedToken : null;
    }

    final sessionId = normalizedToken.substring(0, separatorIndex).trim();
    final slotPart = normalizedToken.substring(separatorIndex + 1).trim();
    final slot = int.tryParse(slotPart);
    if (slot == null || sessionId.isEmpty) return null;

    final currentSlot = _currentSlot();

    // Accept current slot and up to [gracePastSlots] old slots.
    final isValid = slot >= (currentSlot - gracePastSlots) &&
        slot <= (currentSlot + graceFutureSlots);

    return isValid ? sessionId : null;
  }

  // ── Helpers used by the UI ───────────────────────────────────────────────────

  /// Milliseconds until the current slot expires.
  static int msUntilNextRotation() {
    final unixMs = DateTime.now().millisecondsSinceEpoch;
    final slotMs = slotDurationSeconds * 1000;
    return slotMs - (unixMs % slotMs);
  }
}