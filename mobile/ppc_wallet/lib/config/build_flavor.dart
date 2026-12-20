// Set at build time via --dart-define=MINING_ENABLED=false for the "play" build flavor (Google
// Play Developer Program Policy bans on-device cryptocurrency mining -- that flavor's APK also
// has no mining binary and no MiningForegroundService at all, this flag just keeps the UI
// consistent with that). Defaults to true for the "full" flavor (direct-APK-only distribution).
const bool kMiningEnabled = bool.fromEnvironment('MINING_ENABLED', defaultValue: true);
