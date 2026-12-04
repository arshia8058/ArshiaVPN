import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/android_core.dart' show ServiceStop;
import 'format.dart' show jalaliMonths, toJalali;

/// The words of ArshiaVPN's screens, in English and Persian. The pages kept
/// from the engine's app (the Firefox Account sign-in, the engine settings,
/// the logs) use the generated AppLocalizations instead.
class S {
  const S(this.fa);

  /// Persian (right to left); English otherwise.
  final bool fa;

  static S of(BuildContext context) =>
      S(Localizations.localeOf(context).languageCode == 'fa');

  String _p(String en, String persian) => fa ? persian : en;

  /// [s] with Persian digits in Persian.
  String n(Object s) {
    final text = '$s';
    if (!fa) return text;
    const digits = '۰۱۲۳۴۵۶۷۸۹';
    final out = StringBuffer();
    for (final ch in text.runes) {
      out.write(
        ch >= 0x30 && ch <= 0x39
            ? digits[ch - 0x30]
            : ch == 0x2E
            ? '٫'
            : String.fromCharCode(ch),
      );
    }
    return out.toString();
  }

  // Engine and the WARP backup.
  String get engineMozilla => _p('Mozilla', 'موزیلا');
  String get engineMozillaDirect => _p('Mozilla · direct', 'موزیلا · مستقیم');
  String get engineViaWarp =>
      _p('Mozilla · via WARP backup', 'موزیلا · از راه پشتیبان WARP');
  String get engineWarpStarting =>
      _p('Trying the WARP backup…', 'در حال امتحان پشتیبان WARP…');
  String get engineWarpSearching => _p(
    'WARP backup lost its tunnel; finding another…',
    'تونل پشتیبان WARP قطع شد؛ در حال پیدا کردن راه دیگر…',
  );
  String get warpBackup => _p(
    'Backup connection (Cloudflare WARP)',
    'اتصال پشتیبان (Cloudflare WARP)',
  );
  String get warpBackupHint => _p(
    'If Mozilla is blocked on your network, reach it through Cloudflare WARP. Your traffic still leaves through Mozilla.',
    'اگر موزیلا در اینترنت شما مسدود باشد، از راه Cloudflare WARP به آن وصل می‌شود. ترافیک شما همچنان از موزیلا خارج می‌شود.',
  );
  String get warpNotInBuild => _p('Not part of this build', 'در این نسخه نیست');
  String get warpDetails => _p('WARP backup details', 'جزئیات پشتیبان WARP');
  String get engineExplainDirect => _p(
    'Connected straight to Mozilla\'s proxies.',
    'مستقیم به پروکسی‌های موزیلا وصل است.',
  );
  String get engineExplainWarp => _p(
    'Mozilla was blocked on this network, so the app reaches it through Cloudflare WARP. Sites still see Mozilla\'s address.',
    'موزیلا در این شبکه مسدود بود، پس برنامه از راه Cloudflare WARP به آن وصل شده است. سایت‌ها همچنان آدرس موزیلا را می‌بینند.',
  );
  String get engineExplainOff => _p('The VPN is off.', 'VPN خاموش است.');
  String get warpSessions => _p('Via WARP backup', 'با پشتیبان WARP');

  // Navigation.
  String get home => _p('Home', 'خانه');
  String get servers => _p('Servers', 'سرورها');
  String get security => _p('Security', 'امنیت');
  String get statistics => _p('Statistics', 'آمار');
  String get settings => _p('Settings', 'تنظیمات');

  // Home.
  String get protected => _p('Protected', 'محافظت‌شده');
  String get unprotected => _p('Unprotected', 'بدون محافظت');
  String get connect => _p('Connect', 'اتصال');
  String get disconnect => _p('Disconnect', 'قطع');
  String get cancel => _p('Cancel', 'لغو');
  String get connected => _p('Connected', 'متصل');
  String get connecting => _p('Connecting…', 'در حال اتصال…');
  String get verifying => _p('Verifying connection…', 'در حال تایید اتصال…');
  String get disconnected => _p('Not connected', 'متصل نیست');
  String get noNetwork => _p('No network', 'شبکه در دسترس نیست');
  String get startingEngine =>
      _p('Starting engine…', 'در حال راه‌اندازی موتور…');
  String get download => _p('Download', 'دانلود');
  String get upload => _p('Upload', 'آپلود');
  String get publicIp => _p('Public IP', 'IP عمومی');
  String get notVerified => _p('Not verified', 'تایید نشده');
  String get favorites => _p('Favorites', 'برگزیده‌ها');
  String get recents => _p('Recent', 'اخیر');
  String get noFavorites => _p(
    'Star a location to pin it here',
    'با ستاره، مکانی را اینجا سنجاق کنید',
  );
  String get recommended => _p('Recommended by Mozilla', 'پیشنهاد موزیلا');
  String get smart => _p('Smart', 'هوشمند');
  String get chooseLocation => _p('Choose a location', 'انتخاب مکان');
  String get signInTitle => _p('Sign in to start', 'برای شروع وارد شوید');
  String get signInBody => _p(
    'ArshiaVPN uses Mozilla\'s network. Add a free Firefox Account to connect.',
    'آرشیا‌وی‌پی‌ان از شبکه موزیلا استفاده می‌کند. برای اتصال یک حساب رایگان فایرفاکس اضافه کنید.',
  );
  String get addAccount => _p('Add Firefox Account', 'افزودن حساب فایرفاکس');
  String get vpnDenied =>
      _p('Android did not allow the VPN.', 'اندروید اجازه ساخت VPN را نداد.');
  String get ms => 'ms';
  String get perSecond => '/s';

  // Servers.
  String get list => _p('List', 'فهرست');
  String get map => _p('Map', 'نقشه');
  String get search => _p('Search country or city', 'جستجوی کشور یا شهر');
  String get allLocations => _p('All locations', 'همه مکان‌ها');
  String get testPing => _p('Test ping', 'تست پینگ');
  String get testing => _p('Testing…', 'در حال تست…');
  String get smartTitle => _p('Smart selection', 'انتخاب هوشمند');
  String get smartBody => _p(
    'Picks by measured ping, how much it varies, failed tests, your own connection history and reachability.',
    'بر اساس پینگ اندازه‌گیری‌شده، میزان نوسان آن، تست‌های ناموفق، سابقه اتصال شما و دسترس‌پذیری انتخاب می‌کند.',
  );
  String smartMeasuredAgo(String ago) => _p(
    'Tested $ago; results are reused for 10 min. Hold to test again.',
    'تست‌شده $ago؛ نتیجه‌ها تا ۱۰ دقیقه دوباره استفاده می‌شوند. برای تست دوباره نگه دارید.',
  );
  String get smartStop => _p('Tap to stop', 'برای توقف بزنید');
  String get smartStopped => _p(
    'Test stopped; the location stays as it was.',
    'تست متوقف شد؛ مکان تغییری نکرد.',
  );
  String get jitterShort => _p('Jitter', 'نوسان');
  String get lossShort => _p('Failed tests', 'تست ناموفق');
  String fromTests(int c) => _p('from ${n(c)} tests', 'از ${n(c)} تست');
  String fewTests(int c) => _p(
    '${n(c)} of 3 tests needed for jitter and failed-test figures',
    '${n(c)} از ۳ تست لازم برای نوسان و درصد تست ناموفق',
  );
  String get smartUse => _p('Use Smart', 'استفاده از هوشمند');
  String get smartNone => _p(
    'No location answered the ping test.',
    'هیچ مکانی به تست پینگ پاسخ نداد.',
  );
  String smartPicked(String place, String ping) =>
      _p('Smart picked $place · $ping', 'هوشمند $place را انتخاب کرد · $ping');
  String get mozillaPick => _p('Mozilla\'s pick', 'انتخاب موزیلا');
  String get useLocation => _p('Use this location', 'استفاده از این مکان');
  String get inUse => _p('In use', 'در حال استفاده');
  String get unreachable => _p('Unreachable', 'در دسترس نیست');
  String get notMeasured => _p('Not measured', 'اندازه‌گیری نشده');
  String get reachable => _p('Reachable', 'در دسترس');
  String get cachedPing => _p('Earlier result', 'نتیجه قبلی');
  String cities(int n) => fa
      ? '${this.n(n)} شهر'
      : n == 1
      ? '1 city'
      : '$n cities';
  String get citiesNote => _p(
    'The engine picks the best server among these cities.',
    'موتور بهترین سرور را از میان این شهرها انتخاب می‌کند.',
  );
  String get needAccountServers => _p(
    'Sign in with a Firefox Account to see Mozilla\'s locations.',
    'برای دیدن مکان‌های موزیلا با حساب فایرفاکس وارد شوید.',
  );
  String get loadFailed =>
      _p('Could not load the locations.', 'بارگیری مکان‌ها ممکن نشد.');
  String get retry => _p('Retry', 'تلاش دوباره');
  String successRate(String pct) => _p('$pct success', '$pct موفق');
  String get mapHint => _p(
    'Pinch to zoom · tap a pin',
    'برای بزرگ‌نمایی دو انگشتی · روی نشانگر بزنید',
  );
  String get approxPin => _p('Approximate position', 'موقعیت تقریبی');

  // Security.
  String get securityCenter => _p('Security Center', 'مرکز امنیت');
  String get protectionLevel => _p('Protection', 'سطح محافظت');
  String get verified => _p('Verified', 'تاییدشده');
  String get configured => _p('By configuration', 'طبق پیکربندی');
  String get attention => _p('Attention', 'نیاز به توجه');
  String get unavailable => _p('Unknown', 'نامشخص');
  String get notTested => _p('Not tested', 'تست نشده');
  String get off => _p('Off', 'خاموش');
  String get tunnel => _p('Encrypted tunnel', 'تونل رمزگذاری‌شده');
  String get tunnelOn => _p(
    'Running, and a connection test through it passed',
    'فعال است و تست اتصال از درون آن موفق بود',
  );
  String get tunnelConnecting => _p(
    'Starting; not confirmed by a test yet',
    'در حال راه‌اندازی؛ هنوز با تست تایید نشده',
  );
  String get tunnelOff => _p('The VPN is off', 'VPN خاموش است');
  String get killSwitch => _p('Kill switch', 'کلید قطع اضطراری');
  String get ksLockdown => _p(
    'Always-on VPN with "Block connections without VPN": Android blocks traffic whenever the VPN is down.',
    'VPN همیشه‌روشن با «مسدودکردن اتصال‌های بدون VPN»: اندروید هر وقت VPN قطع باشد ترافیک را مسدود می‌کند.',
  );
  String get ksAlwaysOnly => _p(
    'Always-on is set, but "Block connections without VPN" is off.',
    'حالت همیشه‌روشن فعال است اما «مسدودکردن اتصال‌های بدون VPN» خاموش است.',
  );
  String get ksNotSet => _p(
    'Not set. Only Android can block traffic outside the VPN.',
    'تنظیم نشده. فقط خود اندروید می‌تواند ترافیک بیرون از VPN را مسدود کند.',
  );
  String get ksVpnOff => _p(
    'Android reports this only while the VPN runs.',
    'اندروید این وضعیت را فقط وقتی VPN روشن است گزارش می‌دهد.',
  );
  String get ksOldAndroid => _p(
    'Android 9 and older do not report it to apps.',
    'اندروید ۹ و قدیمی‌تر این را به برنامه‌ها گزارش نمی‌دهد.',
  );
  String get openVpnSettings =>
      _p('Open Android VPN settings', 'باز کردن تنظیمات VPN اندروید');
  String get ksHowTo => _p(
    'In Android\'s VPN settings tap the gear next to ArshiaVPN, then turn on "Always-on VPN" and "Block connections without VPN". Apps cannot turn these on themselves. While reconnecting, ArshiaVPN keeps its tunnel up so traffic waits instead of leaking.',
    'در تنظیمات VPN اندروید روی چرخ‌دنده کنار ArshiaVPN بزنید و «VPN همیشه‌روشن» و «مسدودکردن اتصال‌های بدون VPN» را روشن کنید. برنامه‌ها نمی‌توانند خودشان این‌ها را روشن کنند. هنگام اتصال دوباره، ArshiaVPN تونل را باز نگه می‌دارد تا ترافیک منتظر بماند و نشت نکند.',
  );
  String get dns => _p('DNS', 'DNS');
  String get dnsTunnel => _p(
    'Apps\' lookups go into the tunnel; names are resolved at Mozilla\'s end.',
    'درخواست‌های DNS برنامه‌ها وارد تونل می‌شوند و نام‌ها در سمت موزیلا ترجمه می‌شوند.',
  );
  String get dnsProxyMode => _p(
    'Proxy mode: only apps set up for the proxy are covered.',
    'حالت پراکسی: فقط برنامه‌هایی که برای پراکسی تنظیم شده‌اند پوشش داده می‌شوند.',
  );
  String get engineResolver =>
      _p('Engine\'s own lookups', 'جستجوهای خود موتور');
  String get ipv6 => _p('IPv6 leak protection', 'جلوگیری از نشت IPv6');
  String get ipv6Routed => _p(
    'All IPv6 (::/0) is routed into the tunnel.',
    'تمام IPv6 (::/0) به داخل تونل هدایت می‌شود.',
  );
  String get ipv6NotRouted => _p(
    'IPv6 is not routed into the tunnel.',
    'IPv6 به داخل تونل هدایت نمی‌شود.',
  );
  String get publicIpTitle =>
      _p('Public IP through the tunnel', 'IP عمومی از درون تونل');
  String get publicIpNotVerified => _p(
    'Not verified: the exit check has not answered yet.',
    'تایید نشده: بررسی خروجی هنوز پاسخ نداده است.',
  );
  String get exitLocation => _p('Exit location', 'مکان خروجی');
  String exitMismatch(String c) => _p(
    'Your traffic leaves from $c, not the chosen country.',
    'ترافیک شما از $c خارج می‌شود، نه از کشور انتخاب‌شده.',
  );
  String get exitMatch =>
      _p('Matches the chosen location', 'با مکان انتخاب‌شده یکسان است');
  String get diagnostics => _p('Diagnostics', 'عیب‌یابی');
  String get runTest => _p('Run connection test', 'اجرای تست اتصال');
  String get testPassed => _p('Test passed', 'تست موفق بود');
  String get testFailed => _p('Test failed', 'تست ناموفق بود');
  String get tunnelSetup => _p('Tunnel', 'تونل');
  String get tlsSetup => _p('TLS', 'TLS');
  String get response => _p('Response', 'پاسخ');
  String get total => _p('Total', 'کل');
  String get engineLogs => _p('Engine logs', 'گزارش‌های موتور');
  String get splitTunneling => _p('Split tunneling', 'تونل‌زنی تفکیکی');
  String get transport => _p('Transport', 'پروتکل انتقال');

  // Security Center: the real leak test.
  String get leakTest => _p('Leak test', 'تست نشت');
  String get runLeakTest => _p('Run leak test', 'اجرای تست نشت');
  String get leakTesting => _p('Testing for leaks…', 'در حال تست نشت…');
  String get noLeakTestYet => _p(
    'No leak test for this connection yet.',
    'هنوز برای این اتصال تست نشت انجام نشده.',
  );
  String lastLeakTest(String when) =>
      _p('Last leak test: $when', 'آخرین تست نشت: $when');
  String get leakTestOld => _p(
    'The last test was for an earlier connection; it no longer counts.',
    'آخرین تست مربوط به اتصال قبلی بود و دیگر حساب نمی‌شود.',
  );
  String get leakTestNeedsVpn => _p(
    'Connect first: the test measures what goes through the tunnel.',
    'اول وصل شوید: این تست چیزی را می‌سنجد که از تونل عبور می‌کند.',
  );
  String get leakTestServices => _p(
    'The test asks api.ipify.org, api6.ipify.org and bash.ws through the tunnel, and ipinfo.io and ipify directly (your own address, to compare). Nothing is written to the logs.',
    'این تست از راه تونل از api.ipify.org و api6.ipify.org و bash.ws، و مستقیم از ipinfo.io و ipify (آدرس خود شما، برای مقایسه) می‌پرسد. چیزی در گزارش‌ها ثبت نمی‌شود.',
  );
  String get technicalDetails => _p('Technical details', 'جزئیات فنی');
  String nUnknown(int c) => _p('${n(c)} unknown', '${n(c)} نامشخص');
  String get seenThroughTunnel =>
      _p('Seen through the tunnel', 'دیده‌شده از درون تونل');
  String get yourOwnConnection => _p('Your own connection', 'اتصال خود شما');
  String get engineExitCheck => _p('Engine\'s exit check', 'بررسی خروجی موتور');
  String get resolversSeen => _p('DNS servers seen', 'سرورهای DNS دیده‌شده');
  String get testTook => _p('Took', 'مدت تست');
  String get none => _p('None', 'هیچ');
  String get noAnswer => _p('No answer', 'بی‌پاسخ');
  String get dnsNotTested => _p(
    'Not tested yet. The leak test checks which DNS servers answer your lookups through the tunnel.',
    'هنوز تست نشده. تست نشت بررسی می‌کند کدام سرورهای DNS درخواست‌های شما را از درون تونل پاسخ می‌دهند.',
  );
  String get dnsServiceFailed => _p(
    'Not tested: the DNS test service did not answer. Try again later.',
    'تست نشد: سرویس تست DNS پاسخ نداد. کمی بعد دوباره امتحان کنید.',
  );
  String get dnsNoLeak => _p(
    'No leak found: your lookups were answered by DNS servers at the VPN\'s end, not by your own network.',
    'نشتی پیدا نشد: درخواست‌های DNS شما را سرورهای سمت VPN پاسخ دادند، نه شبکه خود شما.',
  );
  String get dnsLeak => _p(
    'Possible leak: a DNS server of your own network answered a lookup sent through the tunnel.',
    'احتمال نشت: یک سرور DNS از شبکه خود شما به درخواستی که از تونل فرستاده شد پاسخ داد.',
  );
  String get dnsNoBaseline => _p(
    'Tested, but your own network could not be identified to compare, so it is not counted as a pass.',
    'تست انجام شد، اما شبکه خود شما برای مقایسه شناسایی نشد؛ پس به‌عنوان قبولی حساب نمی‌شود.',
  );
  String get ipv6RoutedNotTested => _p(
    'All IPv6 (::/0) is sent into the tunnel. Not tested yet.',
    'تمام IPv6 (::/0) به داخل تونل فرستاده می‌شود. هنوز تست نشده.',
  );
  String get ipv6ViaTunnel => _p(
    'IPv6 goes through the tunnel: an IPv6-only site saw the VPN\'s address, not yours.',
    'IPv6 از تونل عبور می‌کند: یک سایت فقط-IPv6 آدرس VPN را دید، نه آدرس شما را.',
  );
  String get ipv6Leak => _p(
    'Leak: an IPv6-only site saw your own IPv6 address.',
    'نشت: یک سایت فقط-IPv6 آدرس IPv6 خود شما را دید.',
  );
  String get ipv6HeldBack => _p(
    'Your network has IPv6, but none left through the tunnel. Android sends all IPv6 into the VPN, where it is held back.',
    'شبکه شما IPv6 دارد، اما چیزی از تونل خارج نشد. اندروید همه IPv6 را به VPN می‌فرستد و آنجا نگه داشته می‌شود.',
  );
  String get ipv6None => _p(
    'No IPv6 through the tunnel, and none answered on your own network either: nothing to leak.',
    'از تونل IPv6 عبور نکرد و در شبکه خود شما هم پاسخی نیامد: چیزی برای نشت نیست.',
  );
  String get ipv6ProxyMode => _p(
    'Proxy mode: apps that ignore the proxy use your own IPv6.',
    'حالت پراکسی: برنامه‌هایی که از پراکسی استفاده نمی‌کنند با IPv6 خود شما وصل می‌شوند.',
  );
  String get publicIpLeak => _p(
    'Leak: sites see your own address through the tunnel.',
    'نشت: سایت‌ها از درون تونل آدرس خود شما را می‌بینند.',
  );
  String publicIpSeen(String country) => _p(
    'Sites see the VPN\'s address$country, not yours.',
    'سایت‌ها آدرس VPN$country را می‌بینند، نه آدرس شما را.',
  );
  String get splitTunnelTitle =>
      _p('Apps outside the VPN', 'برنامه‌های بیرون از VPN');
  String get splitAllApps =>
      _p('Every app uses the VPN.', 'همه برنامه‌ها از VPN استفاده می‌کنند.');
  String splitSomeApps(int c) => _p(
    'Split tunneling is on (${n(c)} apps chosen). Apps left outside the VPN use your own connection and are not protected.',
    'تونل‌زنی تفکیکی روشن است (${n(c)} برنامه انتخاب شده). برنامه‌هایی که بیرون از VPN هستند با اتصال خود شما وصل می‌شوند و محافظت نمی‌شوند.',
  );

  // Statistics.
  String get liveTraffic => _p('Live traffic', 'ترافیک زنده');
  String get downloaded => _p('Downloaded', 'دریافت‌شده');
  String get uploaded => _p('Uploaded', 'ارسال‌شده');
  String get duration => _p('Duration', 'مدت');
  String get ping => _p('Ping', 'پینگ');
  String get responseTime => _p('Response time', 'زمان پاسخ');
  String get stability => _p('Stability (est.)', 'پایداری (تخمینی)');
  String get jitter => _p('Variation (est.)', 'نوسان (تخمینی)');
  String estimatedFrom(int c) => _p(
    'Stability and variation are estimated from ${n(c)} connection tests, not measured continuously. Response time is the last test\'s HTTPS reply through the tunnel.',
    'پایداری و نوسان از ${n(c)} تست اتصال تخمین زده شده‌اند و پیوسته اندازه‌گیری نمی‌شوند. زمان پاسخ، پاسخ HTTPS آخرین تست از درون تونل است.',
  );
  String get monthly => _p('By month', 'ماهانه');
  String recordedDays(int c) =>
      _p('${n(c)} days recorded', '${n(c)} روز ثبت‌شده');
  String get vpnOnlyNote => _p(
    'Through the VPN. Apps left out by split tunneling are not counted.',
    'از راه VPN. برنامه‌هایی که با تونل‌زنی تفکیکی بیرون مانده‌اند حساب نمی‌شوند.',
  );
  String get tests => _p('tests', 'تست');
  String get thisSession => _p('This session', 'این نشست');
  String get noSession =>
      _p('Connect to see live figures.', 'برای دیدن آمار زنده متصل شوید.');
  String get history => _p('Connection history', 'تاریخچه اتصال');
  String get seeAll => _p('See all', 'همه');
  String get noHistory => _p('No connections yet.', 'هنوز اتصالی ثبت نشده.');
  String get clearHistory => _p('Clear history', 'پاک کردن تاریخچه');
  String get historyNote => _p(
    'Kept only on this phone: times, location and byte counts. Never sites or addresses.',
    'فقط روی همین گوشی نگه داشته می‌شود: زمان، مکان و حجم. هرگز سایت‌ها یا نشانی‌ها.',
  );
  String get ongoing => _p('Ongoing', 'در جریان');
  String get reasonUser => _p('You disconnected', 'قطع توسط شما');
  String get reasonNetwork => _p('Network lost', 'قطع شبکه');
  String get reasonFailed => _p('Engine gave up', 'شکست اتصال');
  String get reasonLost => _p('Connection lost', 'اتصال از دست رفت');
  String get reasonSwitched => _p('Switched location', 'تغییر مکان');
  String get reasonUnknown => _p('App closed', 'برنامه بسته شد');
  String get dataUsage =>
      _p('Data through Mozilla', 'حجم مصرفی از طریق موزیلا');
  String get today => _p('Today', 'امروز');
  String get last30 => _p('Last 30 days', '۳۰ روز اخیر');

  // Settings.
  String get account => _p('Firefox Account', 'حساب فایرفاکس');
  String get accountNone => _p('Not signed in', 'وارد نشده‌اید');
  String accountsCount(int n) => fa
      ? '${this.n(n)} حساب'
      : n == 1
      ? '1 account'
      : '$n accounts';
  String get connection => _p('Connection', 'اتصال');
  String get mode => _p('Mode', 'حالت');
  String get modeVpn => _p('VPN · every app', 'VPN · همه برنامه‌ها');
  String get modeProxy => _p('Local proxy only', 'فقط پراکسی محلی');
  // Connection profiles.
  String get profiles => _p('Connection profile', 'پروفایل اتصال');
  String get profileCustom => _p('Custom', 'سفارشی');
  String get profileBrowsing => _p('Browsing', 'وب‌گردی');
  String get profileGaming => _p('Gaming', 'بازی');
  String get profileDownload => _p('Download', 'دانلود');
  String get profileBrowsingHint =>
      _p('The engine\'s defaults.', 'تنظیمات پیش‌فرض موتور.');
  String get profileGamingHint => _p(
    'Lower delay: carries games\' and calls\' QUIC, tries IPv4 and IPv6 together, two sessions, and the location with the best Smart score.',
    'تاخیر کمتر: QUIC بازی‌ها و تماس‌ها را عبور می‌دهد، IPv4 و IPv6 را هم‌زمان امتحان می‌کند، دو نشست، و مکانی با بهترین امتیاز هوشمند.',
  );
  String get profileDownloadHint => _p(
    'More throughput: four parallel sessions to Mozilla; QUIC off so downloads use TCP.',
    'سرعت بیشتر: چهار نشست موازی به موزیلا؛ QUIC خاموش تا دانلودها از TCP استفاده کنند.',
  );
  String get profileApply => _p('Apply', 'اعمال');
  String get profileActive => _p('Active', 'فعال');
  String get profileChanges => _p('What it changes', 'چه چیزی تغییر می‌کند');
  String get profileNothing => _p(
    'Already set: nothing to change.',
    'از قبل تنظیم است؛ تغییری لازم نیست.',
  );
  String get profileRestart => _p(
    'Applying restarts the engine: open connections drop for a moment.',
    'اعمال، موتور را دوباره راه‌اندازی می‌کند: اتصال‌های باز لحظه‌ای قطع می‌شوند.',
  );
  String get profileSmartStep =>
      _p('Location: the best Smart score', 'مکان: بهترین امتیاز هوشمند');
  String profileApplied(String name) =>
      _p('$name profile applied', 'پروفایل $name اعمال شد');
  String get profileNote => _p(
    'Each profile only sets the engine settings listed under it, which you can also change one by one in Settings › Advanced.',
    'هر پروفایل فقط تنظیمات موتورِ فهرست‌شده زیر آن را تغییر می‌دهد که در تنظیمات › پیشرفته هم یکی‌یکی قابل تغییرند.',
  );
  String get settingTransport => _p('Transport', 'پروتکل انتقال');
  String get settingIpVersion =>
      _p('IP version to Mozilla', 'نسخه IP به موزیلا');
  String get settingSessions => _p('Parallel sessions', 'نشست‌های موازی');
  String get settingQuic =>
      _p('Apps\' QUIC (UDP 443)', 'QUIC برنامه‌ها (UDP 443)');
  String get valueOn => _p('carried', 'عبور');
  String get valueOff => _p('refused (TCP)', 'رد (TCP)');
  String get loadingSettings =>
      _p('Reading the settings…', 'در حال خواندن تنظیمات…');
  String get settingsUnavailable => _p(
    'The engine\'s settings could not be read.',
    'تنظیمات موتور خوانده نشد.',
  );
  String get quickAll => _p('All apps', 'همه برنامه‌ها');
  String get quickSelected => _p('Selected apps', 'برنامه‌های منتخب');
  String get quickProxy => _p('Proxy only', 'فقط پراکسی');
  String get showModeSwitch =>
      _p('Mode switch on Home', 'کلید تغییر حالت در خانه');
  String get showModeSwitchHint => _p(
    'All apps, selected apps or proxy only, one tap from Home.',
    'همه برنامه‌ها، برنامه‌های منتخب یا فقط پراکسی، با یک لمس از خانه.',
  );
  String get qualityGood => _p('Good', 'خوب');
  String get qualityFair => _p('Fair', 'متوسط');
  String get qualitySlow => _p('Slow', 'کند');
  String get serverLabel => _p('Server', 'سرور');
  String get automation => _p('Automation', 'خودکارسازی');
  String get notifications =>
      _p('Live stats in notification', 'آمار زنده در اعلان');
  String get appearance => _p('Appearance', 'ظاهر');
  String get language => _p('Language', 'زبان');
  String get systemLanguage => _p('System', 'پیش‌فرض سیستم');
  String get accent => _p('Accent', 'رنگ تاکیدی');
  String get haptics => _p('Haptic feedback', 'بازخورد لمسی');
  String get advanced =>
      _p('Advanced engine settings', 'تنظیمات پیشرفته موتور');
  String get about => _p('About ArshiaVPN', 'درباره ArshiaVPN');
  String get version => _p('Version', 'نسخه');
  String get engine => _p('Engine', 'موتور');
  String get engineDesc => _p(
    'Mozilla VPN network ("Fenix"): Firefox Account, Guardian pass, Fastly TLS / HTTP/2 / HTTP/3 MASQUE proxies. Optional backup: Cloudflare WARP (Aether) carries the way to Mozilla when Mozilla is blocked; the traffic still leaves through Mozilla.',
    'شبکه Mozilla VPN («Fenix»): حساب فایرفاکس، مجوز Guardian و پراکسی‌های TLS / HTTP/2 / HTTP/3 MASQUE فستلی. پشتیبان اختیاری: وقتی موزیلا مسدود باشد، Cloudflare WARP (Aether) راه رسیدن به موزیلا را فراهم می‌کند؛ ترافیک همچنان از موزیلا خارج می‌شود.',
  );
  String get license => _p('License', 'مجوز');
  String get licenseText => _p(
    'GPLv3. Based on armanlife/arman-vpn-client and hev-socks5-tunnel; the WARP backup runs Aether (AGPLv3, CluvexStudio/Aether). Unofficial; not affiliated with Mozilla or Cloudflare.',
    'GPLv3. بر پایه armanlife/arman-vpn-client و hev-socks5-tunnel؛ پشتیبان WARP با Aether اجرا می‌شود (AGPLv3، CluvexStudio/Aether). غیررسمی؛ وابسته به موزیلا یا کلودفلر نیست.',
  );
  String get sourceCode => _p('Source code', 'کد منبع');
  String get openSourceLicenses =>
      _p('Open-source licenses', 'مجوزهای متن‌باز');

  // Automation.
  String get autoLaunch =>
      _p('Connect when the app opens', 'اتصال هنگام باز شدن برنامه');
  String get autoUntrusted =>
      _p('Connect on untrusted Wi-Fi', 'اتصال در Wi-Fi ناامن');
  String get autoUntrustedBody => _p(
    'Any Wi-Fi not in your trusted list. Reading the network name needs the location permission; without it every Wi-Fi counts as untrusted.',
    'هر Wi-Fi که در فهرست امن شما نیست. خواندن نام شبکه به مجوز مکان نیاز دارد؛ بدون آن همه Wi-Fiها ناامن حساب می‌شوند.',
  );
  String get autoMobile => _p('Connect on mobile data', 'اتصال روی داده همراه');
  String get autoReconnect =>
      _p('Reconnect automatically', 'اتصال دوباره خودکار');
  String get autoReconnectBody => _p(
    'If the engine gives up, retry with growing pauses (5 s up to 2 min) while keeping the tunnel up.',
    'اگر موتور منصرف شود، با فاصله‌های فزاینده (۵ ثانیه تا ۲ دقیقه) دوباره تلاش می‌کند و تونل را باز نگه می‌دارد.',
  );
  String get trustedNetworks =>
      _p('Trusted Wi-Fi networks', 'شبکه‌های Wi-Fi امن');
  String get trustCurrent => _p('Trust current Wi-Fi', 'افزودن Wi-Fi فعلی');
  String get grantLocation => _p(
    'Allow location to read Wi-Fi name',
    'اجازه مکان برای خواندن نام Wi-Fi',
  );
  String get locationWhy => _p(
    'Android only gives the Wi-Fi name to apps with location permission. ArshiaVPN uses it for this check only and never stores your location.',
    'اندروید نام Wi-Fi را فقط به برنامه‌های دارای مجوز مکان می‌دهد. ArshiaVPN فقط برای همین بررسی از آن استفاده می‌کند و مکان شما را ذخیره نمی‌کند.',
  );
  String get automationLimits => _p(
    'Android may stop background starts on some phones (battery savers, Android 12+ limits). When it does, ArshiaVPN shows a notification you can tap to connect.',
    'اندروید ممکن است در برخی گوشی‌ها راه‌اندازی در پس‌زمینه را متوقف کند (صرفه‌جویی باتری، محدودیت‌های اندروید ۱۲+). در این صورت ArshiaVPN اعلانی نشان می‌دهد که با زدن آن متصل می‌شوید.',
  );
  String currentWifi(String name) =>
      _p('Current Wi-Fi: $name', 'Wi-Fi فعلی: $name');
  String get noWifi => _p('Not on Wi-Fi', 'به Wi-Fi متصل نیستید');
  String get unknownWifi => _p('Wi-Fi name hidden', 'نام Wi-Fi پنهان است');
  String get remove => _p('Remove', 'حذف');

  // Split tunneling.
  String get splitOff =>
      _p('All apps use the VPN', 'همه برنامه‌ها از VPN استفاده می‌کنند');
  String get splitExclude =>
      _p('Exclude selected apps', 'استثنا کردن برنامه‌های انتخابی');
  String get splitInclude => _p('Only selected apps', 'فقط برنامه‌های انتخابی');
  String get splitExcludeBody => _p(
    'Selected apps connect directly; everything else uses the VPN.',
    'برنامه‌های انتخابی مستقیم وصل می‌شوند؛ بقیه از VPN استفاده می‌کنند.',
  );
  String get splitIncludeBody => _p(
    'Only selected apps use the VPN; everything else connects directly.',
    'فقط برنامه‌های انتخابی از VPN استفاده می‌کنند؛ بقیه مستقیم وصل می‌شوند.',
  );
  String get rules => _p('Rules', 'قوانین');
  String get noRules => _p('No apps selected', 'برنامه‌ای انتخاب نشده');
  String get addApps => _p('Add apps', 'افزودن برنامه');
  String get searchApps => _p('Search apps', 'جستجوی برنامه');
  String get showSystem => _p('Show system apps', 'نمایش برنامه‌های سیستمی');
  String get apply => _p('Apply', 'اعمال');
  String get applied => _p('Applied', 'اعمال شد');
  String get splitAndroidOnly => _p(
    'Split tunneling needs Android.',
    'تونل‌زنی تفکیکی فقط روی اندروید کار می‌کند.',
  );
  String get suggestedRegion =>
      _p('Suggested for your region', 'پیشنهادی برای منطقه شما');
  String get done => _p('Done', 'تمام');

  // Per-app data usage (Android's own count).
  String get appUsage => _p('Per-app usage', 'مصرف هر برنامه');
  String get last7 => _p('Last 7 days', '۷ روز اخیر');
  String get thisMonth => _p('This month', 'این ماه');
  String get wifi => _p('Wi-Fi', 'Wi-Fi');
  String get mobileData => _p('Mobile data', 'داده همراه');
  String get mobileShort => _p('Mobile', 'همراه');
  String get deviceWide => _p(
    'Device-wide: all of each app\'s data on Wi-Fi and mobile, with or without the VPN. Android does not split out what went through the VPN.',
    'کل دستگاه: همه‌ی داده‌ی هر برنامه روی Wi-Fi و داده همراه، با VPN یا بدون آن. اندروید سهم VPN را جدا نمی‌کند.',
  );
  String get mobileNotCounted => _p(
    'Mobile data is not included on Android 9 and older.',
    'داده همراه در اندروید ۹ و قدیمی‌تر شمرده نمی‌شود.',
  );
  String get systemApps =>
      _p('System / removed apps', 'سیستم / برنامه‌های حذف‌شده');
  String get hotspot => _p('Hotspot & tethering', 'هات‌اسپات و اشتراک اینترنت');
  String get noUsage =>
      _p('No data used in this period', 'در این بازه داده‌ای مصرف نشده');
  String get noAppMatch => _p('No app matches', 'برنامه‌ای پیدا نشد');
  String get usageFailed => _p(
    'Android did not give the usage figures. Pull down to try again.',
    'اندروید آمار مصرف را نداد. برای تلاش دوباره صفحه را پایین بکشید.',
  );
  String get usageAccessTitle =>
      _p('Allow usage access', 'اجازه دسترسی به آمار مصرف');
  String get usageAccessBody => _p(
    'Android counts the data every app uses. To show it here, ArshiaVPN needs "Usage access", which only you can turn on in Settings.',
    'اندروید حجم داده‌ی مصرفی هر برنامه را می‌شمارد. برای نمایش آن در اینجا، ArshiaVPN به «دسترسی به داده‌های استفاده» نیاز دارد که فقط خودتان می‌توانید در تنظیمات روشنش کنید.',
  );
  String get usageAccessPrivacy => _p(
    'The figures are read on this phone only and never sent anywhere.',
    'این آمار فقط روی همین گوشی خوانده می‌شود و به هیچ‌جا فرستاده نمی‌شود.',
  );
  String get usageAccessSteps => _p(
    'Find ArshiaVPN in the list and turn on "Permit usage access", then come back.',
    'ArshiaVPN را در فهرست پیدا کنید، «اجازه دسترسی به داده‌های استفاده» را روشن کنید و برگردید.',
  );
  String get openUsageAccess =>
      _p('Open usage access settings', 'باز کردن تنظیمات دسترسی');
  String get noUsageSettings => _p(
    'This device has no usage access settings.',
    'این دستگاه تنظیمات دسترسی به آمار مصرف ندارد.',
  );
  String get appUsageAndroidOnly => _p(
    'Per-app usage needs Android.',
    'مصرف هر برنامه فقط روی اندروید کار می‌کند.',
  );

  // Welcome.
  String get welcome => _p('Welcome to ArshiaVPN', 'به ArshiaVPN خوش آمدید');
  String get welcomeBody => _p(
    'Private browsing over Mozilla\'s encrypted network, with a free Firefox Account.',
    'مرور خصوصی روی شبکه رمزگذاری‌شده موزیلا، با یک حساب رایگان فایرفاکس.',
  );
  String get getStarted => _p('Get started', 'شروع');

  // In-app updates.
  String get updates => _p('Updates', 'به‌روزرسانی');
  String get updateTitle =>
      _p('A new ArshiaVPN is out', 'نسخه جدید ArshiaVPN منتشر شد');
  String updateVersions(String newV, String cur) => _p(
    'Version ${n(newV)} · you have ${n(cur)}',
    'نسخه ${n(newV)} · نسخه فعلی شما ${n(cur)}',
  );
  String get downloadInstall => _p('Download and install', 'دانلود و نصب');
  String get resumeDownload => _p('Resume download', 'ادامه دانلود');
  String get install => _p('Install', 'نصب');
  String get whatsNew => _p('What\'s new', 'تغییرات');
  String get moreNotes => _p('All changes', 'همه تغییرات');
  String get closeNotice => _p('Close', 'بستن');
  String get readyToDownload => _p('Ready to download', 'آماده دانلود');
  String get downloading => _p('Downloading…', 'در حال دانلود…');
  String downloadingPercent(int p) =>
      _p('Downloading: ${n(p)}%', 'در حال دانلود: ${n(p)}٪');
  String sizeOf(String done, String total) =>
      _p('${n(done)} of ${n(total)}', '${n(done)} از ${n(total)}');
  String get downloadComplete => _p('Download complete', 'دانلود کامل شد');
  String get downloadCancelled => _p(
    'Download cancelled. It continues where it stopped.',
    'دانلود لغو شد. دفعه بعد از همان‌جا ادامه می‌دهد.',
  );
  String get downloadFailed => _p('Download failed', 'دانلود ناموفق بود');
  String get verifyingFile =>
      _p('Checking the file…', 'در حال بررسی صحت فایل…');
  String get readyToInstall =>
      _p('Checked and ready to install', 'فایل بررسی شد و آماده نصب است');
  String get installing => _p(
    'Confirm the install in Android\'s window',
    'نصب را در پنجره اندروید تایید کنید',
  );
  String get installPermissionTitle =>
      _p('Allow installing the update', 'اجازه نصب به‌روزرسانی');
  String get installPermissionBody => _p(
    'Android installs updates from ArshiaVPN only if you allow it: turn on "Allow from this source" for ArshiaVPN, then come back. The update continues by itself.',
    'اندروید فقط با اجازه شما به‌روزرسانی را از ArshiaVPN نصب می‌کند: گزینه «مجاز از این منبع» را برای ArshiaVPN روشن کنید و برگردید. نصب خودش ادامه پیدا می‌کند.',
  );
  String get openInstallSettings => _p('Open settings', 'باز کردن تنظیمات');
  String get vpnInstallNote => _p(
    'The VPN stops for a moment while Android installs, then reconnects.',
    'هنگام نصب، VPN چند لحظه قطع می‌شود و بعد دوباره وصل می‌شود.',
  );
  String get checkForUpdates => _p('Check for updates', 'بررسی به‌روزرسانی');
  String get checking => _p('Checking…', 'در حال بررسی…');
  String get upToDate => _p('ArshiaVPN is up to date', 'برنامه شما به‌روز است');
  String get installedVersion => _p('Installed version', 'نسخه نصب‌شده');
  String get latestVersion => _p('Latest release', 'آخرین نسخه منتشرشده');
  String get lastChecked => _p('Last checked', 'آخرین بررسی');
  String get never => _p('Never', 'هنوز نه');
  String get justNow => _p('Just now', 'همین الان');
  String minutesAgo(int m) => _p('${n(m)} min ago', '${n(m)} دقیقه پیش');
  String hoursAgo(int h) => _p('${n(h)} h ago', '${n(h)} ساعت پیش');
  String daysAgo(int d) => _p('${n(d)} d ago', '${n(d)} روز پیش');
  String get autoCheck =>
      _p('Check for updates automatically', 'بررسی خودکار به‌روزرسانی');
  String get autoCheckHint => _p(
    'At most twice a day, when the app opens. Nothing runs in the background.',
    'حداکثر دو بار در روز، هنگام باز شدن برنامه. چیزی در پس‌زمینه اجرا نمی‌شود.',
  );
  String get updateSource => _p(
    'Updates come only from this app\'s GitHub releases (github.com/arshia8058/ArshiaVPN). Each file is checked against its published SHA-256 and must be signed with ArshiaVPN\'s official key, the same as the installed app.',
    'به‌روزرسانی فقط از Releaseهای گیت‌هاب همین برنامه (github.com/arshia8058/ArshiaVPN) دریافت می‌شود. هر فایل با SHA-256 منتشرشده‌اش مقایسه می‌شود و باید با کلید رسمی ArshiaVPN، همان امضای برنامه نصب‌شده، امضا شده باشد.',
  );
  String get newBadge => _p('New', 'جدید');
  String get remindLater => _p('Later', 'بعداً یادآوری کن');
  String get releaseDate => _p('Released', 'تاریخ انتشار');

  /// A release's date: "Dec 4, 2026", or in the Jalali calendar
  /// "۱۳ آذر ۱۴۰۵".
  String date(DateTime t) {
    final local = t.toLocal();
    if (!fa) return DateFormat.yMMMd('en').format(local);
    final j = toJalali(local);
    return n('${j.day} ${jalaliMonths[j.month - 1]} ${j.year}');
  }

  String releasedOn(DateTime t) =>
      _p('Released ${date(t)}', 'منتشرشده در ${date(t)}');
  String get betaBadge => _p('Test version', 'نسخه آزمایشی');
  String get betaChannel =>
      _p('Offer test versions', 'دریافت نسخه‌های آزمایشی');
  String get betaHint => _p(
    'Also offers releases marked Pre-release on GitHub. They may have bugs.',
    'نسخه‌هایی که در گیت‌هاب «Pre-release» علامت خورده‌اند هم پیشنهاد می‌شوند. ممکن است ایراد داشته باشند.',
  );
  String get downloadKeepsGoing => _p(
    'It keeps going if you switch apps. If ArshiaVPN is closed, it continues where it stopped next time.',
    'با رفتن به برنامه دیگر، دانلود ادامه دارد. اگر ArshiaVPN بسته شود، دفعه بعد از همان‌جا ادامه می‌دهد.',
  );
  String updateError(String code) => switch (code) {
    'offline' => _p(
      'No connection to GitHub. Check the internet and try again.',
      'اتصال به گیت‌هاب برقرار نشد. اینترنت را بررسی کنید و دوباره تلاش کنید.',
    ),
    'rateLimited' => _p(
      'GitHub limits how often a phone may ask. Try again in an hour.',
      'گیت‌هاب تعداد درخواست‌ها را محدود کرده است. یک ساعت دیگر دوباره تلاش کنید.',
    ),
    'server' => _p(
      'GitHub answered with an error. Try again later.',
      'گیت‌هاب خطا داد. کمی بعد دوباره تلاش کنید.',
    ),
    'badRelease' => _p(
      'The release\'s information is incomplete. Nothing was changed.',
      'اطلاعات Release ناقص است. چیزی تغییر نکرد.',
    ),
    'noApk' => _p(
      'This release has no APK for this phone.',
      'این نسخه APK مناسب این گوشی ندارد.',
    ),
    'network' => _p(
      'The download stopped: the connection was lost. Try again to continue it.',
      'دانلود متوقف شد چون اتصال قطع شد. با تلاش دوباره از همان‌جا ادامه می‌دهد.',
    ),
    'untrustedHost' => _p(
      'The download was sent to an unknown site and was stopped.',
      'دانلود به سایتی ناشناس هدایت شد و متوقف شد.',
    ),
    'size' => _p(
      'The file is not the size GitHub states. It was deleted.',
      'حجم فایل با مقدار اعلام‌شده در گیت‌هاب یکی نیست. فایل حذف شد.',
    ),
    'hash' => _p(
      'The file\'s SHA-256 does not match the published one. It was deleted.',
      'هش SHA-256 فایل با مقدار منتشرشده یکی نیست. فایل حذف شد.',
    ),
    'signature' => _p(
      'The update is signed with a different key than this app. It was not installed.',
      'امضای به‌روزرسانی با امضای این برنامه یکی نیست. نصب انجام نشد.',
    ),
    'notOfficial' => _p(
      'The file is not signed with ArshiaVPN\'s official key. It was deleted and not installed.',
      'این فایل با کلید رسمی ArshiaVPN امضا نشده است. حذف شد و نصب نشد.',
    ),
    'incompatible' => _p(
      'This version does not run on this phone (its Android version or processor).',
      'این نسخه روی این گوشی اجرا نمی‌شود (نسخه اندروید یا پردازنده سازگار نیست).',
    ),
    'package' => _p(
      'The file is not ArshiaVPN. It was deleted.',
      'این فایل ArshiaVPN نیست. فایل حذف شد.',
    ),
    'notNewer' => _p(
      'The file is not newer than the installed app.',
      'این فایل از نسخه نصب‌شده جدیدتر نیست.',
    ),
    'corrupt' => _p(
      'The file is damaged. It was deleted; download it again.',
      'فایل خراب است و حذف شد. دوباره دانلود کنید.',
    ),
    'storage' => _p(
      'Not enough room on the phone.',
      'فضای کافی روی گوشی نیست.',
    ),
    _ => _p(
      'Android could not install the update.',
      'اندروید نتوانست به‌روزرسانی را نصب کند.',
    ),
  };
  // Why the VPN went off (AndroidCore.serviceState), on Home.
  String get stopTitle => _p('The VPN went off', 'وی‌پی‌ان خاموش شد');
  String get stopChangeServer => _p('Change server', 'تغییر سرور');
  String stopReason(ServiceStop r) => switch (r) {
    ServiceStop.user => _p('You turned it off.', 'خودتان خاموشش کردید.'),
    ServiceStop.system => _p(
      'Android ended the VPN.',
      'اندروید وی‌پی‌ان را بست.',
    ),
    ServiceStop.revoked => _p(
      'Another VPN took over, or it was turned off in Android\'s settings.',
      'وی‌پی‌ان دیگری جایش را گرفت، یا در تنظیمات اندروید خاموش شد.',
    ),
    ServiceStop.fgsRefused => _p(
      'Android did not let it start in the background. Open the app to connect.',
      'اندروید اجازه نداد در پس‌زمینه روشن شود. برای اتصال برنامه را باز کنید.',
    ),
    ServiceStop.startFailed => _p(
      'The engine did not start.',
      'موتور روشن نشد.',
    ),
    ServiceStop.noPermission => _p(
      'The VPN permission is missing. Connect again to allow it.',
      'اجازهٔ وی‌پی‌ان نیست. برای دادن اجازه دوباره وصل شوید.',
    ),
    ServiceStop.tunnelFailed => _p(
      'The VPN interface could not be set up.',
      'رابط وی‌پی‌ان ساخته نشد.',
    ),
    ServiceStop.tunnelEnded => _p(
      'The tunnel ended by itself.',
      'تونل خودبه‌خود بسته شد.',
    ),
    ServiceStop.coreStopped => _p(
      'The engine stopped by itself.',
      'موتور خودبه‌خود متوقف شد.',
    ),
    ServiceStop.coreHung => _p(
      'The engine stopped answering and a restart did not help. Another server may work.',
      'موتور جواب نداد و راه‌اندازی دوباره هم کمکی نکرد. شاید سرور دیگری کار کند.',
    ),
    ServiceStop.connectFailed => _p(
      'It could not connect, and reconnecting is off.',
      'وصل نشد و اتصال دوباره خاموش است.',
    ),
    ServiceStop.gaveUp => _p(
      'It could not reconnect after several tries. Another server may work.',
      'بعد از چند بار تلاش دوباره وصل نشد. شاید سرور دیگری کار کند.',
    ),
    ServiceStop.other => _p(
      'It stopped for a reason this version does not know.',
      'به دلیلی متوقف شد که این نسخه نمی‌شناسد.',
    ),
  };
}
