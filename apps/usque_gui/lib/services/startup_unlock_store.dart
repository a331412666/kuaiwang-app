import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences key holding the last successful startup PIN unlock time
/// as milliseconds since epoch.
const String kStartupPinUnlockedAtKey = 'startup_pin_unlocked_at';

/// How long a successful PIN entry is remembered before the gate locks again.
const Duration kStartupPinUnlockWindow = Duration(hours: 24);

/// Reads the last persisted unlock time, or `null` when missing or unreadable.
Future<DateTime?> readStartupPinUnlockedAt() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final millis = prefs.getInt(kStartupPinUnlockedAtKey);
    if (millis == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis);
  } on Object {
    return null;
  }
}

/// Persists [time] as the last successful unlock time. Failures are ignored:
/// persistence is best-effort and never blocks unlocking.
Future<void> writeStartupPinUnlockedAt(DateTime time) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kStartupPinUnlockedAtKey, time.millisecondsSinceEpoch);
  } on Object {
    // Best effort; the in-memory unlock state still applies for this session.
  }
}
