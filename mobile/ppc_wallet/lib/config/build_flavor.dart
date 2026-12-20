// Set at build time via --dart-define=MINING_ENABLED=false for the "play" build flavor (Google
// Play Developer Program Policy bans on-device cryptocurrency mining -- that flavor's APK also
// has no mining binary and no MiningForegroundService at all, this flag just keeps the UI
// consistent with that). Defaults to true for the "full" flavor (direct-APK-only distribution).
const bool kMiningEnabled = bool.fromEnvironment('MINING_ENABLED', defaultValue: true);

// Set at build time via --dart-define=SHOP_ENABLED=false for the "play" build flavor. Covers
// every buy/sell/marketplace feature -- buying PPC, the Shop hub (AI generation, NFT, pool
// subscription), and "My account" (which only exists to show what's been bought through those) --
// since Google Play's Financial Services / Payments policies treat all of it as the same kind of
// real-money buy-sell risk, same reasoning as kMiningEnabled above. Defaults to true for "full".
const bool kShopEnabled = bool.fromEnvironment('SHOP_ENABLED', defaultValue: true);
