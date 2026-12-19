import 'dart:async';
import '../account/account_api.dart';
import '../l10n/app_locale.dart';
import '../nft/nft_api.dart';
import '../wallet/notification_service.dart';
import 'shop_api.dart';

/// Keeps checking a pending order's confirmation status in the background, independently of
/// whichever order screen started it -- the "don't leave this page" hard lock that used to force
/// staying put got removed (confirmation can take several minutes; blocking back navigation that
/// long was worse than just letting people leave), so something has to keep watching after they
/// do. Fires a local notification once the order is actually done; the notification's payload
/// tells main.dart's tap handler where the result lives (see OrderWatcher's three watch* methods).
class OrderWatcher {
  OrderWatcher._();
  static final instance = OrderWatcher._();

  final _active = <String, Timer>{};

  void watchShop(String orderId, {String? knownCode}) {
    _start('shop:$orderId', () async {
      final order = await ShopApi.orderStatus(orderId);
      if (order.status != 'fulfilled') return false;
      await NotificationService.show(
        t('pushOrderFulfilledTitle'),
        t('pushCreditsReady'),
        payload: 'generate:${order.code ?? knownCode ?? ''}',
      );
      return true;
    });
  }

  void watchNft(String orderId, String currency) {
    _start('nft:$orderId', () async {
      final order = await NftApi.orderStatus(orderId, currency);
      if (order.status != 'minted') return false;
      await NotificationService.show(t('pushOrderFulfilledTitle'), t('pushNftReady'), payload: 'myaccount');
      return true;
    });
  }

  void watchSubscription(String orderId) {
    _start('sub:$orderId', () async {
      final order = await AccountApi.subscriptionOrderStatus(orderId);
      if (order.status != 'fulfilled') return false;
      await NotificationService.show(t('pushOrderFulfilledTitle'), t('pushSubscriptionReady'), payload: 'myaccount');
      return true;
    });
  }

  void _start(String key, Future<bool> Function() check) {
    if (_active.containsKey(key)) return; // already being watched (e.g. screen re-opened)
    _active[key] = Timer.periodic(const Duration(seconds: 15), (timer) async {
      bool done;
      try {
        done = await check();
      } catch (_) {
        done = false; // transient network error -- next tick retries
      }
      if (done) {
        timer.cancel();
        _active.remove(key);
      }
    });
  }
}
