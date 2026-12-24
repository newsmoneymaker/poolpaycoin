import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide language state -- EN by default, persisted once the user picks RU (same convention
/// as shop.pool-pay.com's own 'shopLang' localStorage key: default English, sticky once chosen).
class AppLocale extends ChangeNotifier {
  AppLocale._();
  static final AppLocale instance = AppLocale._();

  static const _prefKey = 'ppc_wallet_lang';
  String lang = 'en';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved == 'ru' || saved == 'en') {
      lang = saved!;
      notifyListeners();
    }
  }

  Future<void> setLang(String value) async {
    if (value != 'en' && value != 'ru') return;
    lang = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, value);
  }
}

/// Central string table. Keep keys short and grouped by screen via comments -- this app has no
/// ARB/codegen i18n setup, just a plain lookup matching the website's own manual I18N pattern.
const Map<String, Map<String, String>> _strings = {
  // -- Wallet home --
  'appTitle': {'en': 'PPC Wallet', 'ru': 'Кошелёк PPC'},
  'balance': {'en': 'Balance', 'ru': 'Баланс'},
  'hideBalance': {'en': 'Hide balance', 'ru': 'Скрыть баланс'},
  'showBalance': {'en': 'Show balance', 'ru': 'Показать баланс'},
  'receive': {'en': 'Receive', 'ru': 'Получить'},
  'send': {'en': 'Send', 'ru': 'Отправить'},
  'minePpc': {'en': 'Mine PPC', 'ru': 'Майнить PPC'},
  // Shown only on the Play-store build (kShopEnabled/kMiningEnabled false), in place of the
  // removed buy/shop/mining buttons -- deliberately vague wording (no "mining"/"buy"/"shop"
  // words) so it doesn't itself read as advertising the very features Google Play banned.
  'extendedVersionNote': {
    'en': 'An extended version with more features is available on GitHub.',
    'ru': 'Расширенная версия с дополнительными возможностями доступна на GitHub.',
  },
  'buyPpc': {'en': 'Buy PPC', 'ru': 'Купить PPC'},
  'buyPpcTitle': {'en': 'Buy PPC with SOL or USDT', 'ru': 'Купить PPC за SOL или USDT'},
  'buyPpcAmountUsd': {'en': 'Amount (USD)', 'ru': 'Сумма (USD)'},
  'buyPpcYouGet': {'en': 'You get', 'ru': 'Вы получите'},
  'buyPpcRateNote': {'en': 'Live rate, refreshed every few minutes', 'ru': 'Актуальный курс, обновляется каждые несколько минут'},
  'buyPpcPayWith': {'en': 'Pay with', 'ru': 'Оплатить через'},
  'buyPpcToThisWallet': {'en': 'PPC will be sent to this wallet\'s own address', 'ru': 'PPC будут отправлены на адрес этого кошелька'},
  'buyPpcStart': {'en': 'Buy', 'ru': 'Купить'},
  'buyPpcAmountRange': {'en': 'Amount must be between', 'ru': 'Сумма должна быть от'},
  'buyPpcSent': {'en': 'PPC sent to your wallet!', 'ru': 'PPC отправлены на ваш кошелёк!'},
  // Was literally "Sell PPC" in both languages -- this screen has never had anything to do with
  // selling coins, it's AI generation + NFTs + subscription (see sell_ppc_screen.dart). Renamed
  // so the AI-generation feature (etc.) is actually findable instead of hidden behind a
  // misleading label.
  'sellPpc': {'en': 'Marketplace', 'ru': 'Маркетплейс'},
  'sellPpcTitle': {'en': 'Marketplace', 'ru': 'Маркетплейс'},
  'aiGeneration': {'en': 'AI generation', 'ru': 'AI-генерация'},
  'buyNft': {'en': 'Buy NFT', 'ru': 'Купить NFT'},
  'poolSubscription': {'en': 'Pool fee-waiver subscription', 'ru': 'Абонемент без комиссии на пуле'},
  'createWallet': {'en': 'Create new wallet', 'ru': 'Создать новый кошелёк'},
  'orRestore': {'en': '— or restore an existing one —', 'ru': '— или восстановить существующий —'},
  'recoveryPhraseLabel': {'en': '12-word recovery phrase', 'ru': 'Мнемоническая фраза (12 слов)'},
  'restoreWallet': {'en': 'Restore wallet', 'ru': 'Восстановить кошелёк'},
  'showRecoveryPhrase': {'en': 'Show recovery phrase', 'ru': 'Показать мнемоническую фразу'},
  'writeDownPhraseTitle': {'en': 'Write down your recovery phrase', 'ru': 'Запишите мнемоническую фразу'},
  'writeDownPhraseBody': {
    'en': 'This is the ONLY way to recover your PPC if you lose this phone. Nobody else has a copy -- not even the pool operator.',
    'ru': 'Это ЕДИНСТВЕННЫЙ способ восстановить ваши PPC при утере телефона. Ни у кого больше нет копии -- даже у оператора пула.',
  },
  'wroteItDown': {'en': 'I wrote it down', 'ru': 'Я записал(а)'},
  'yourRecoveryPhrase': {'en': 'Your recovery phrase', 'ru': 'Ваша мнемоническая фраза'},
  'transactionHistory': {'en': 'Transaction history', 'ru': 'История транзакций'},
  'notifyReceivedTitle': {'en': 'PPC received', 'ru': 'Получены PPC'},
  'notifyReceivedBody': {'en': 'Your wallet just received', 'ru': 'На ваш кошелёк пришло'},
  'notifySentTitle': {'en': 'Payment confirmed', 'ru': 'Платёж подтверждён'},
  'notifySentBody': {'en': 'Your outgoing payment was confirmed on the network:', 'ru': 'Исходящий платёж подтверждён в сети:'},
  'noTransactionsYet': {'en': 'No transactions yet', 'ru': 'Пока нет транзакций'},
  'labelPoolPayout': {'en': 'Pool payout', 'ru': 'Выплата с пула'},
  'labelReceived': {'en': 'Received', 'ru': 'Получено'},
  'labelSent': {'en': 'Sent', 'ru': 'Отправлено'},
  'blockHeightShort': {'en': 'block', 'ru': 'блок'},
  'recoveryPhraseWarning': {
    'en': 'Anyone with this phrase can spend your PPC. Keep it offline and private.',
    'ru': 'Любой, у кого есть эта фраза, может потратить ваши PPC. Храните её офлайн и никому не показывайте.',
  },
  'copy': {'en': 'Copy', 'ru': 'Копировать'},
  'close': {'en': 'Close', 'ru': 'Закрыть'},
  'networkPanelTitle': {'en': 'PoolPayCoin network', 'ru': 'Сеть PoolPayCoin'},
  'blockHeight': {'en': 'Block height', 'ru': 'Высота блока'},
  'networkHashrate': {'en': 'Network hashrate', 'ru': 'Хешрейт сети'},
  'difficulty': {'en': 'Difficulty', 'ru': 'Сложность'},

  // -- Mining screen --
  'mining': {'en': 'Mining', 'ru': 'Идёт майнинг'},
  'notMining': {'en': 'Not mining', 'ru': 'Майнинг не запущен'},
  'startMining': {'en': 'Start mining', 'ru': 'Старт майнинг'},
  'stopMining': {'en': 'Stop mining', 'ru': 'Остановить майнинг'},
  'estimatedEarnings': {'en': 'Estimated earnings', 'ru': 'Ориентировочный доход'},
  'perDay': {'en': 'PPC/day', 'ru': 'PPC/день'},
  'luckNote': {
    'en': 'Rough estimate from your current speed vs. the whole network -- real results vary with luck.',
    'ru': 'Грубая оценка на основе вашей скорости относительно всей сети -- реальный результат зависит от удачи.',
  },
  'miningFooterNote': {
    'en': 'Mines PPC straight to this wallet\'s own address, on pool-pay.com\'s PoolPayCoin pool only. Keeps mining in the background -- other screens, the phone\'s screen off, even after you swipe the app away -- until you tap Stop here. A persistent notification stays up the whole time as a reminder it\'s running.',
    'ru': 'Майнит PPC прямо на адрес этого кошелька, только на пул PoolPayCoin на pool-pay.com. Продолжает майнить в фоне -- на других экранах, при выключенном экране телефона, даже после свайпа приложения из списка недавних -- пока вы не нажмёте Stop здесь. Пока это работает, висит уведомление-напоминание.',
  },
  'batteryOptimizationNotice': {
    'en': 'This phone\'s battery saver may still stop mining in the background. For reliable background mining, exempt this app from battery optimization.',
    'ru': 'Энергосбережение телефона всё ещё может останавливать майнинг в фоне. Для надёжного фонового майнинга отключите для приложения оптимизацию батареи.',
  },
  'batteryOptimizationButton': {'en': 'Allow background mining', 'ru': 'Разрешить фоновый майнинг'},
  'ofWord': {'en': 'of', 'ru': 'из'},
  'openOnPool': {'en': 'Open on the pool', 'ru': 'Открыть на пуле'},
  'donateNotice': {
    'en': 'Briefly mining the developer\'s fee (1 minute in every 100) -- mining has not stopped',
    'ru': 'Идёт короткий донат разработчику (1 минута из 100) -- майнинг не остановился',
  },
  'poolBalanceTitle': {'en': 'Pool rewards', 'ru': 'Награды с пула'},
  'poolBalanceEstimate': {'en': 'Estimated (pending blocks)', 'ru': 'Оценка (ждут подтверждения)'},
  'poolBalancePending': {'en': 'Earned, not yet paid', 'ru': 'Заработано, ещё не выплачено'},
  'poolBalancePaid': {'en': 'Paid out so far', 'ru': 'Выплачено всего'},
  'poolBalanceMaturityNote': {
    'en': 'A newly found block\'s reward isn\'t spendable right away -- it needs 100 confirmations on the PPC chain first (roughly a block every couple of minutes). The "Estimated" line above gives a rough preview of what your share of those still-confirming blocks will likely be, well before that -- it can shift slightly and isn\'t a promise. Once a reward is fully confirmed, it moves down into "Earned, not yet paid", where it still waits for your payout threshold (set when you start mining) before an actual payment goes out.',
    'ru': 'Награда за только что найденный блок не становится доступна сразу -- сначала нужно 100 подтверждений в сети PPC (блок примерно раз в пару минут). Строка «Оценка» выше показывает примерно, сколько вам достанется с этих ещё не подтверждённых блоков, заранее -- число может немного меняться и это не гарантия. Когда награда подтвердится полностью, она переходит в «Заработано, ещё не выплачено», где всё ещё ждёт порога выплаты (который вы задаёте при старте майнинга), прежде чем реально отправится платёж.',
  },
  'blockReward': {'en': 'Block reward', 'ru': 'Награда за блок'},
  'cancel': {'en': 'Cancel', 'ru': 'Отмена'},
  'minPayoutTitle': {'en': 'Minimum payout', 'ru': 'Минимальная выплата'},
  'minPayoutBody': {
    'en': 'Set how much PPC has to build up before the pool pays it out to you. Small payouts are fun at first, but a low threshold means a lot of tiny transactions.',
    'ru': 'Укажите, сколько PPC должно накопиться, прежде чем пул отправит вам выплату. Маленькие выплаты сначала прикольны, но при низком пороге транзакций будет очень много.',
  },
  'minPayoutLabel': {'en': 'Minimum payout', 'ru': 'Минимальная выплата'},
  'minPayoutLoadError': {
    'en': 'Could not load your current setting -- showing the pool\'s default.',
    'ru': 'Не удалось загрузить текущее значение -- показано значение пула по умолчанию.',
  },
  'minPayoutBadValue': {'en': 'Enter a number greater than 0', 'ru': 'Введите число больше 0'},

  // -- Shop (AI generation credits) --
  'shopTitle': {'en': 'Shop: AI generation credits', 'ru': 'Магазин: кредиты AI-генерации'},
  'iHaveGiftCode': {'en': 'I have a gift code', 'ru': 'У меня есть подарочный код'},
  'yourBalanceCredits': {'en': 'Your balance', 'ru': 'Ваш баланс'},
  'credits': {'en': 'credits', 'ru': 'кредитов'},
  'generationCost': {'en': 'Cost', 'ru': 'Стоимость'},
  'generationCostLoading': {'en': 'Loading cost...', 'ru': 'Загружаю стоимость...'},
  'walletTiedNoCode': {'en': 'Tied to this wallet -- no code needed', 'ru': 'Привязано к этому кошельку -- код не нужен'},
  'generate': {'en': 'Generate', 'ru': 'Генерировать'},
  'payFromWallet': {'en': 'Pay from this wallet', 'ru': 'Оплатить из этого кошелька'},
  'externalSolWallet': {'en': 'External Solana wallet', 'ru': 'Внешний Solana-кошелёк'},
  'openInSolanaWallet': {'en': 'Open in Solana wallet', 'ru': 'Открыть в Solana-кошельке'},
  'openInWallet': {'en': 'Open in wallet', 'ru': 'Открыть в кошельке'},
  'bep20NetworkNote': {
    'en': 'Send on the BNB Smart Chain (BEP20) network only -- USDT sent on any other network will not arrive',
    'ru': 'Отправляйте только по сети BNB Smart Chain (BEP20) -- USDT, отправленный по другой сети, не дойдёт',
  },
  'noSolWalletFallback': {
    'en': 'No Solana wallet app found -- address copied, paste it manually.',
    'ru': 'Solana-кошелёк не найден -- адрес скопирован, вставьте вручную.',
  },

  // -- Order / payment screen --
  'pay': {'en': 'Pay', 'ru': 'Оплатить'},
  'amountLabel': {'en': 'Amount', 'ru': 'Сумма'},
  'statusLabel': {'en': 'Status', 'ru': 'Статус'},
  'paymentSentWaiting': {'en': 'Payment sent -- waiting for confirmation', 'ru': 'Платёж отправлен -- ждём подтверждения'},
  'leavePaymentWarning': {
    'en': 'Your payment is on its way -- stay on this screen until it\'s confirmed, or you might miss seeing that it went through.',
    'ru': 'Ваш платёж уже в пути -- останьтесь на этом экране до подтверждения, иначе можете пропустить момент, когда всё зачислится.',
  },
  'updatesAutomatically': {
    'en': 'This page updates automatically once payment is detected (usually within a minute or two).',
    'ru': 'Эта страница обновится автоматически, как только появится платёж (обычно в течение минуты-двух).',
  },
  'myAccount': {'en': 'My account', 'ru': 'Мой аккаунт'},
  'myAccountNfts': {'en': 'NFTs', 'ru': 'NFT'},
  'myAccountNoNfts': {'en': 'No NFTs bought yet', 'ru': 'Пока не куплено ни одного NFT'},
  'myAccountCredits': {'en': 'AI-generation credits', 'ru': 'Кредиты за AI-генерацию'},
  'myAccountNoCredits': {'en': 'No credits bought yet', 'ru': 'Пока не куплено кредитов'},
  'myAccountNoGenerations': {'en': 'Nothing generated yet', 'ru': 'Пока ничего не сгенерировано'},
  'myAccountSubscription': {'en': 'Subscription', 'ru': 'Подписка'},
  'myAccountNoSubscription': {'en': 'No active subscription', 'ru': 'Нет активной подписки'},
  'myAccountLogInForSubscription': {'en': 'Log in to see your subscription', 'ru': 'Войдите, чтобы увидеть подписку'},
  'myAccountSubscriptionActiveUntil': {'en': 'Active until', 'ru': 'Активна до'},
  'myAccountDaysLeft': {'en': 'days left', 'ru': 'дней осталось'},
  'pushOrderFulfilledTitle': {'en': 'Payment confirmed', 'ru': 'Платёж подтверждён'},
  'pushCreditsReady': {'en': 'Your AI-generation credits are ready. Tap to generate.', 'ru': 'Кредиты за AI-генерацию зачислены. Нажмите, чтобы сгенерировать.'},
  'pushNftReady': {'en': 'Your NFT purchase went through. Tap to see it in My account.', 'ru': 'NFT куплен. Нажмите, чтобы увидеть его в «Моём аккаунте».'},
  'pushSubscriptionReady': {'en': 'Your subscription is active. Tap to see it in My account.', 'ru': 'Подписка активирована. Нажмите, чтобы увидеть в «Моём аккаунте».'},
  'paid': {'en': 'Paid', 'ru': 'Оплачено'},
  'yourRedemptionCode': {'en': 'Your redemption code:', 'ru': 'Ваш код погашения:'},
  'copyCode': {'en': 'Copy code', 'ru': 'Копировать код'},
  'generateNow': {'en': 'Generate now', 'ru': 'Генерировать сейчас'},

  // -- Subscription --
  'subscriptionActiveUntil': {'en': 'Active until', 'ru': 'Активен до'},
  'subscriptionPurchased': {
    'en': 'Pass purchased -- pool fees are waived while it is active.',
    'ru': 'Абонемент куплен -- комиссия пула не взимается, пока он активен.',
  },
  'subscriptionActive': {'en': 'Subscription active', 'ru': 'Абонемент активен'},
  'loginTitle': {'en': 'Log in to pool-pay.com', 'ru': 'Вход на pool-pay.com'},
  'loginSubtitle': {
    'en': 'Needed to buy or manage the pool fee-waiver subscription -- same account as pool-pay.com.',
    'ru': 'Нужен для покупки и управления абонементом без комиссии -- тот же аккаунт, что и на pool-pay.com.',
  },
  'email': {'en': 'Email', 'ru': 'Email'},
  'password': {'en': 'Password', 'ru': 'Пароль'},
  'logIn': {'en': 'Log in', 'ru': 'Войти'},

  // -- NFT --
  'nftGalleryTitle': {'en': 'NFT gallery', 'ru': 'Галерея NFT'},
  'sold': {'en': 'Sold', 'ru': 'Продано'},
  'scanQrTitle': {'en': 'Scan QR code', 'ru': 'Сканировать QR-код'},
  'scanQr': {'en': 'Scan QR', 'ru': 'Сканировать QR'},
  'ppcCoinTitle': {'en': 'About PoolPayCoin', 'ru': 'О монете PoolPayCoin'},
  'ppcCoinWhatHeading': {'en': 'What is PoolPayCoin', 'ru': 'Что такое PoolPayCoin'},
  'ppcCoinWhatBody': {
    'en': 'PoolPayCoin (PPC) is its own, brand-new blockchain -- its own genesis block, not a '
        'fork of an existing live network. Mined with RandomX (algorithm rx/pp), the same '
        'CPU-friendly, ASIC/GPU-resistant hash function Monero uses, so an ordinary phone or '
        'laptop can mine it directly.\n\n'
        'Launched 2026-11-04. Max supply is capped at 21,000,000 PPC: block reward starts at 10 '
        'PPC and halves every 1,050,000 blocks (about 4 years at the 120-second block target). '
        'Mining this pool (ppc.pool-pay.com) takes a 2% fee.',
    'ru': 'PoolPayCoin (PPC) -- полностью свой, новый блокчейн: собственный genesis-блок, а не '
        'форк уже работающей сети. Майнится на RandomX (алгоритм rx/pp) -- том же '
        'CPU-дружественном, устойчивом к ASIC/GPU алгоритме, что и у Monero, поэтому обычный '
        'телефон или ноутбук может майнить его напрямую.\n\n'
        'Запущена 2026-11-04. Максимальная эмиссия ограничена 21 000 000 PPC: награда за блок '
        'начинается с 10 PPC и уменьшается вдвое каждые 1 050 000 блоков (примерно 4 года при '
        'целевом времени блока 120 секунд). Майнинг на этом пуле (ppc.pool-pay.com) берёт комиссию 2%.',
  },
  'blockExplorer': {'en': 'Block explorer', 'ru': 'Обозреватель блоков'},
  'ppcCoinNewsHeading': {'en': 'PoolPayCoin news', 'ru': 'Новости PoolPayCoin'},
  'ppcCoinNewsNote': {
    'en': 'Just the PoolPayCoin-specific entries from pool-pay.com\'s own changelog -- not the whole multi-coin hub.',
    'ru': 'Только записи про саму PoolPayCoin из общего журнала изменений pool-pay.com -- не весь хаб со всеми монетами.',
  },
  'nftSearchHint': {'en': 'Search by name', 'ru': 'Поиск по названию'},
  'nftCatAll': {'en': 'All', 'ru': 'Все'},
  'nftCatAnimal': {'en': 'Animal', 'ru': 'Животные'},
  'nftCatDino': {'en': 'Dino', 'ru': 'Динозавры'},
  'nftCatZodiac': {'en': 'Zodiac', 'ru': 'Зодиак'},
  'nftNoMatches': {'en': 'No items match', 'ru': 'Ничего не найдено'},
  'buyNftTitle': {'en': 'Buy NFT', 'ru': 'Купить NFT'},
  'solDestLabel': {'en': 'Your Solana address to receive the NFT:', 'ru': 'Ваш Solana-адрес для получения NFT:'},
  'saveAddress': {'en': 'Save address', 'ru': 'Сохранить адрес'},
  'addressSaved': {'en': 'Address saved', 'ru': 'Адрес сохранён'},
  'nftMinted': {'en': 'Minted! The NFT has been sent to your address.', 'ru': 'Готово! NFT отправлена на ваш адрес.'},

  // -- Downloads / support --
  'download': {'en': 'Download', 'ru': 'Скачать'},
  'savedTo': {'en': 'Saved to', 'ru': 'Сохранено в'},
  'downloadFailed': {'en': 'Download failed', 'ru': 'Ошибка скачивания'},
  'discord': {'en': 'Discord', 'ru': 'Discord'},
  'about': {'en': 'About', 'ru': 'О проекте'},
  'news': {'en': 'News', 'ru': 'Новости'},
  'aboutTitle': {'en': 'About PPC Wallet', 'ru': 'О приложении PPC Wallet'},
  'aboutFeaturesHeading': {'en': 'What this app does', 'ru': 'Основной функционал'},
  'aboutFeaturesBody': {
    'en': 'A self-custodial wallet for PoolPayCoin (PPC). Your 12-word recovery phrase and private '
        'key are generated and stay on this device (Android Keystore-backed secure storage) -- '
        'nobody at pool-pay.com can see or recover them.\n\n'
        '• Send and receive PPC.\n'
        '• Mine PPC directly on pool-pay.com\'s own pool, straight to this wallet\'s address.\n'
        '• View network height, difficulty and hashrate, and an earnings estimate while mining.\n'
        '• Transaction history for this address, with pool payouts labeled.\n'
        '• Buy AI-generation credits (images/video/voice/music) and NFTs with PPC or SOL.\n'
        '• Buy a pool fee-waiver subscription (requires logging into your pool-pay.com account).\n'
        '• Local notifications for incoming payments and confirmed outgoing payments, generated by '
        'this app checking its own data while it is open -- not third-party push.',
    'ru': 'Некастодиальный кошелёк для PoolPayCoin (PPC). Мнемоническая фраза из 12 слов и приватный '
        'ключ создаются и остаются на этом устройстве (защищённое хранилище на базе Android '
        'Keystore) -- никто на pool-pay.com не может их увидеть или восстановить.\n\n'
        '• Отправка и получение PPC.\n'
        '• Майнинг PPC прямо на пуле pool-pay.com, сразу на адрес этого кошелька.\n'
        '• Высота сети, сложность, хешрейт и оценка дохода во время майнинга.\n'
        '• История транзакций этого адреса, с пометкой выплат от пула.\n'
        '• Покупка кредитов AI-генерации (картинки/видео/озвучка/музыка) и NFT за PPC или SOL.\n'
        '• Покупка абонемента без комиссии на пуле (нужен вход в аккаунт pool-pay.com).\n'
        '• Локальные уведомления о входящих и подтверждённых исходящих платежах -- приложение само '
        'проверяет свои же данные, пока оно открыто; это не сторонний push-сервис.',
  },
  'aboutPrivacyHeading': {'en': 'Privacy policy', 'ru': 'Политика конфиденциальности'},
  'aboutPrivacyBody': {
    'en': 'What stays on this device: your recovery phrase/private key and your language choice. '
        'Never sent anywhere.\n\n'
        'What this app sends, and to whom:\n'
        '• Your wallet\'s PUBLIC address and the raw transactions you sign -- to pool-pay.com\'s own '
        'servers, to check your balance/history and broadcast payments. A blockchain address and its '
        'transactions are public by nature, same as on any other wallet.\n'
        '• If you buy AI-generation credits or use them: your prompt text and a redemption code -- to '
        'pool-pay.com\'s own backend, which calls Google\'s generative AI API on your behalf.\n'
        '• If you buy an NFT: the Solana address you choose to receive it -- to pool-pay.com\'s own '
        'backend, which mints there. Solana addresses and transactions are public.\n'
        '• If you log in for the fee-waiver subscription: your email and password -- to '
        'pool-pay.com\'s own account service, the same account used across pool-pay.com.\n'
        '• Once per app launch: a random id generated on this device (not your wallet address, not '
        'tied to anything you own) -- to pool-pay.com\'s own server, just so we know roughly how many '
        'people use this app. That\'s the only thing it\'s used for.\n\n'
        'What this app does NOT do: no third-party analytics or ad SDK, no tracking of you across '
        'other apps or sites, no data sold to anyone. Local notifications are generated on-device '
        'from data this app already fetched for itself -- no third-party push service is involved.\n\n'
        'Questions, deletion/export requests, or anything else: contact us using the details below.',
    'ru': 'Что остаётся на устройстве: мнемоническая фраза/приватный ключ и выбор языка. Никуда не '
        'отправляются.\n\n'
        'Что приложение отправляет и кому:\n'
        '• Публичный адрес вашего кошелька и подписанные транзакции -- на собственные серверы '
        'pool-pay.com, чтобы проверить баланс/историю и отправить платёж. Адрес в блокчейне и его '
        'транзакции публичны по своей природе, как и у любого другого кошелька.\n'
        '• При покупке или использовании кредитов AI-генерации: текст запроса и код погашения -- на '
        'собственный бэкенд pool-pay.com, который от вашего имени обращается к генеративному API '
        'Google.\n'
        '• При покупке NFT: указанный вами Solana-адрес получения -- на собственный бэкенд '
        'pool-pay.com, который там же минтит NFT. Адреса и транзакции Solana публичны.\n'
        '• При входе для абонемента без комиссии: email и пароль -- в собственный сервис аккаунтов '
        'pool-pay.com, тот же аккаунт, что используется на всём pool-pay.com.\n'
        '• Один раз при запуске приложения: случайный идентификатор, созданный на этом устройстве '
        '(не адрес кошелька, ни с чем вашим не связан) -- на сервер pool-pay.com, просто чтобы мы '
        'примерно знали, сколько людей пользуется приложением. Больше ни для чего не используется.\n\n'
        'Чего приложение НЕ делает: не использует сторонние SDK аналитики или рекламы, не '
        'отслеживает вас в других приложениях и сайтах, не продаёт данные. Локальные уведомления '
        'формируются на устройстве из данных, которые приложение само же и запросило -- сторонний '
        'push-сервис не используется.\n\n'
        'Вопросы, запрос на удаление/экспорт данных и всё остальное -- пишите по контактам ниже.',
  },
  'aboutContactHeading': {'en': 'Contact', 'ru': 'Контакты'},
  'developer': {'en': 'Developer', 'ru': 'Разработчик'},
  'website': {'en': 'Website', 'ru': 'Сайт'},

  // -- Generate screen --
  'aiGenerationTitle': {'en': 'AI generation', 'ru': 'AI-генерация'},
  'redemptionCode': {'en': 'Redemption code (XXXX-XXXX-XXXX)', 'ru': 'Код погашения (XXXX-XXXX-XXXX)'},
  'check': {'en': 'Check', 'ru': 'Проверить'},
  'enterCodeAndPrompt': {'en': 'Enter a code and a prompt first', 'ru': 'Сначала введите код и промпт'},
  'tabImage': {'en': 'Image', 'ru': 'Картинка'},
  'tabVideo': {'en': 'Video', 'ru': 'Видео'},
  'tabTts': {'en': 'TTS', 'ru': 'Озвучка'},
  'tabMusic': {'en': 'Music', 'ru': 'Музыка'},
  'textToSpeak': {'en': 'Text to speak', 'ru': 'Текст для озвучки'},
  'prompt': {'en': 'Prompt', 'ru': 'Промпт'},
  'mobileFormat': {'en': 'Mobile format (9:16)', 'ru': 'Мобильный формат (9:16)'},
  'resolution': {'en': 'Resolution', 'ru': 'Разрешение'},
  'voice': {'en': 'Voice', 'ru': 'Голос'},
  'length': {'en': 'Length', 'ru': 'Длительность'},
  'lengthClip': {'en': 'Clip (~30s)', 'ru': 'Клип (~30с)'},
  'lengthSong': {'en': 'Full song', 'ru': 'Полная песня'},
  'openResult': {'en': 'Open result', 'ru': 'Открыть результат'},
  'archive': {'en': 'Archive', 'ru': 'Архив'},
  'showAll': {'en': 'Show all', 'ru': 'Показать все'},
  'tabTranscribe': {'en': 'Transcribe', 'ru': 'Транскрипция'},
  'tabOcr': {'en': 'Digitize', 'ru': 'Оцифровка'},
  'pickFile': {'en': 'Pick a file', 'ru': 'Выбрать файл'},
  'pickFileFirst': {'en': 'Pick a file first', 'ru': 'Сначала выберите файл'},
  'jobQueuedNoPosition': {'en': 'Queued...', 'ru': 'В очереди...'},
  'jobTranscribing': {'en': 'Transcribing speech (can take a few minutes)...', 'ru': 'Распознаю речь (может занять несколько минут)...'},
  'jobOcring': {'en': 'Reading text (can take a few minutes)...', 'ru': 'Распознаю текст (может занять несколько минут)...'},
  'jobDone': {'en': 'Done', 'ru': 'Готово'},
  'jobFailed': {'en': 'Failed', 'ru': 'Ошибка'},
  'logTitle': {'en': 'Miner log', 'ru': 'Лог майнера'},

  // -- Generate screen: free self-hosted kinds added 2026-12-24 --
  'tabTtsFree': {'en': 'Voice (free)', 'ru': 'Озвучка (беспл.)'},
  'tabRembg': {'en': 'Remove background', 'ru': 'Удалить фон'},
  'tabUpscale': {'en': 'Upscale', 'ru': 'Увеличить'},
  'tabTranslate': {'en': 'Translate', 'ru': 'Перевод'},
  'tabGrammar': {'en': 'Grammar', 'ru': 'Грамотность'},
  'textToTranslate': {'en': 'Text to translate', 'ru': 'Текст для перевода'},
  'textToCheck': {'en': 'Text to check', 'ru': 'Текст для проверки'},
  'optTranscribeSrt': {'en': 'Export as subtitles (.srt)', 'ru': 'Экспортировать как субтитры (.srt)'},
  'optUpscaleFactorLabel': {'en': 'Scale', 'ru': 'Масштаб'},
  'optTranslateDirLabel': {'en': 'Direction', 'ru': 'Направление'},
};

/// Looks up [key] in the current language (see AppLocale.instance.lang), falling back to the
/// English string (or the bare key, if even that is missing) so a missing translation never
/// crashes the UI -- it just shows English until someone adds the RU entry.
String t(String key) {
  final entry = _strings[key];
  if (entry == null) return key;
  return entry[AppLocale.instance.lang] ?? entry['en'] ?? key;
}

/// A bare "confirming" status doesn't move -- shared by all three payment screens (shop, NFT,
/// subscription) to show live progress instead, e.g. "confirming (1 of 2)".
String statusWithProgress(String status, int? confirmations, int? confirmationsNeeded) {
  if (status != 'confirming' || confirmationsNeeded == null) return status;
  return '$status (${confirmations ?? 0} ${t('ofWord')} $confirmationsNeeded)';
}

/// transcribe/ocr rate notes and queue position, same "no ARB/codegen, plain helper functions for
/// anything parameterized" pattern as statusWithProgress above -- _strings only holds plain
/// per-language strings, nothing callable.
String transcribeCostNote(int perMinute, int maxMinutes) => AppLocale.instance.lang == 'ru'
    ? '$perMinute кред. за начатую минуту (максимум $maxMinutes мин. за файл). Точная цена покажется после загрузки файла.'
    : '$perMinute credits per started minute (max $maxMinutes min per file). Exact price shown after upload.';

String ocrCostNote(int perPage, int maxPages) => AppLocale.instance.lang == 'ru'
    ? '$perPage кред. за страницу (максимум $maxPages страниц за файл). Точная цена покажется после загрузки файла.'
    : '$perPage credits per page (max $maxPages pages per file). Exact price shown after upload.';

String jobQueuedText(int position) => position > 0
    ? (AppLocale.instance.lang == 'ru' ? 'В очереди, перед вами ещё $position файл(ов)...' : 'Queued, $position file(s) ahead of you...')
    : t('jobQueuedNoPosition');
