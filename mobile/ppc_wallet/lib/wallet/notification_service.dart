import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Local notifications only -- fired by the app's own polling (see WalletTracker, OrderWatcher),
/// not real server push via FCM. They show while the app is running/recently backgrounded on
/// Android; they will NOT wake the app from fully killed state. Good enough for "I'm mining/left
/// the app open and want a heads-up", which is the only state the wallet balance/history/order
/// status can even change from this app's point of view (no server-side push infra exists for
/// this project).
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static int _id = 0;

  // Set by main.dart once a NavigatorState exists -- lets a notification tap jump straight to
  // the relevant screen (e.g. the Generate screen once AI-generation credits land) even when the
  // tap arrives from a background/recently-killed state with no screen of its own on top.
  static void Function(String payload)? onTap;

  static Future<void> init() async {
    if (_ready) return;
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
      const InitializationSettings(android: androidSettings),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null) onTap?.call(payload);
      },
    );
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    _ready = true;
  }

  static Future<void> show(String title, String body, {String? payload}) async {
    if (!_ready) return;
    const androidDetails = AndroidNotificationDetails(
      'ppc_wallet_activity',
      'Wallet activity',
      channelDescription: 'Incoming and confirmed outgoing PPC payments',
      importance: Importance.high,
      priority: Priority.high,
    );
    await _plugin.show(_id++, title, body, const NotificationDetails(android: androidDetails), payload: payload);
  }
}
