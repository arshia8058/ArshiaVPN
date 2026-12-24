# Changelog

## 3.1.0 — 2026-12-24

Android-only parity with upstream Arman VPN 1.0.24 and its data-race fix
(PR #188, 2026-12-22), merged into ArshiaVPN's own UI and policies.
Everything below passes the automated tests in CI (core go vet/test,
flutter analyze/test, signed APK builds); the new features have not yet
been tested on a real phone.

- **en:** Everything that helps on a filtering network is optional and
  changeable in Settings › Advanced engine settings: the personal and
  shared relays (both off by default; the shared relay is still a no-op
  in this build, see below), the spare Mozilla/Fastly and Guardian
  addresses (on by default), the per-operator WARP gateway tactics and
  network memory (on by default), the WARP backup, TLS fragmentation,
  the upstream proxy, the advanced WARP fields, and Apps through WARP
  (Telegram/Instagram/WhatsApp/YouTube, now off by default for new
  installs; existing choices are kept).
- **fa:** همه‌ی ابزارهای عبور از محدودیت اختیاری و از «تنظیمات › تنظیمات
  پیشرفته‌ی موتور» قابل تغییرند: رله‌ی شخصی و اشتراکی (هر دو پیش‌فرض
  خاموش؛ رله‌ی اشتراکی در این نسخه همچنان بدون رله‌ی خود ArshiaVPN کاری
  نمی‌کند)، آدرس‌های جایگزین سرورهای موزیلا و Guardian (پیش‌فرض روشن)،
  تاکتیک گیت‌وی بر اساس اپراتور و حافظه‌ی شبکه‌ی WARP (پیش‌فرض روشن)،
  پشتیبان WARP، فرگمنت TLS، پروکسی بالادستی، فیلدهای پیشرفته‌ی WARP و
  «برنامه‌ها از راه WARP» (تلگرام/اینستاگرام/واتس‌اپ/یوتیوب، برای نصب
  تازه پیش‌فرض خاموش؛ انتخاب‌های قبلی می‌مانند). تست‌های خودکار CI
  پاس شده‌اند ولی قابلیت‌های جدید هنوز روی گوشی واقعی تست نشده‌اند.

- **en:** Advanced WARP settings: endpoint, SNI (with the core's
  suggestions), fragment way, gateway scan mode, TLS fingerprint,
  transport (HTTP/2 or HTTP/3), obfuscation profile (Noize, HTTP/3 only),
  WARP MTU and IP version; spare Fastly/Mozilla server addresses, an
  alternate Guardian address, and per-operator WARP gateway tactics with
  network memory.
- **en:** Routing can now send chosen traffic through WARP: Telegram,
  Instagram, WhatsApp and YouTube switches, your own WARP rules, and the
  ports Mozilla does not carry. "Always through the proxy" rules win over
  every other list. WARP alone is still not a location.
- **en:** Full settings reset, in-app announcements from this
  repository's `announcements.json`, Android crash/ANR/exit recording in
  the core log, a Restart action on the notification, and clearer
  messages when no location answers, an account is not entitled, a list
  source has no Iran list, or an upstream proxy would loop.
- **en:** Upstream 1.0.24 and #188 core/app fixes (proxy, routing,
  resolver, connect/ping, accounts, sign-in, log redaction, settings
  saving). The shared relay is still a no-op in this build: upstream's
  relay credential was not copied; ArshiaVPN needs its own relay.
- **fa:** تنظیمات پیشرفته‌ی WARP ‏(Endpoint، ‏SNI، فرگمنت، اسکن گیت‌وی، اثر
  انگشت TLS، ‏Transport، ‏Noize و MTU)، آدرس‌های جایگزین سرورهای موزیلا و
  Guardian و تاکتیک گیت‌وی بر اساس اپراتور؛ مسیریابی انتخابی از WARP
  (تلگرام/اینستاگرام/واتس‌اپ/یوتیوب، قوانین خودتان و پورت‌های دیگر) و
  قوانین «همیشه از پروکسی»؛ ریست کامل تنظیمات، اعلان داخل برنامه، ثبت
  کرش اندروید در لاگ و دکمه‌ی Restart نوتیفیکیشن؛ فیکس‌های Arman VPN
  1.0.24 و #188. رله‌ی اشتراکی همچنان بدون رله‌ی خود ArshiaVPN کاری
  نمی‌کند و کلید پروژه‌ی اصلی کپی نشده است.

## 3.0.0 — 2026-12-05

First published as a GitHub Pre-release on 2026-12-05 and promoted to the latest stable release the same night, after a
successful test on the developer's phone. It brings together four
lines of work (CI, core, Android service, app). Everything below passes go vet/test and flutter analyze/test, and the
APKs build and are signed in CI. Overall use was checked on one real phone; the specific items under "Not yet tested on a
device" at the end were not each verified.

ابتدا به‌صورت پیش‌انتشار منتشر شد و پس از تست موفق روی گوشی توسعه‌دهنده، همان شب نسخه‌ی پایدار شد.
همه‌ی تست‌های خودکار و ساخت CI موفق بوده‌اند؛ موارد فهرست «تست‌نشده روی دستگاه» در انتها جداگانه بررسی نشده‌اند.

### Breaking changes / تغییرات ناسازگار

- **en:** While the VPN runs, the local proxy on 127.0.0.1:10810 asks for a login made for that run. Apps or
  settings that used the proxy without a login stop working in VPN mode; set your own proxy login, or use proxy-only
  mode.
- **en:** New backups are encrypted with a passphrase (`.avpnbackup`) and cannot be opened without it. Older versions
  cannot import them; old plain backups still import into 3.0.0.
- **en:** The region's apps are no longer added to the bypass list automatically. Add them yourself with "Suggested
  apps".
- **fa:** وقتی VPN روشن است، پروکسی محلی 127.0.0.1:10810 رمز مخصوص همان اجرا می‌خواهد؛ برنامه‌هایی که بدون رمز از آن
  استفاده می‌کردند در حالت VPN کار نمی‌کنند (رمز دلخواه بگذارید یا حالت «فقط پروکسی» را انتخاب کنید).
- **fa:** پشتیبان‌های جدید با رمز عبور رمزگذاری می‌شوند (`.avpnbackup`) و بدون آن رمز باز نمی‌شوند؛ نسخه‌های قدیمی‌تر
  نمی‌توانند آن‌ها را وارد کنند. پشتیبان‌های ساده‌ی قدیمی همچنان وارد ۳.۰.۰ می‌شوند.
- **fa:** برنامه‌های پیشنهادی منطقه دیگر خودکار به فهرست عبور اضافه نمی‌شوند؛ از «برنامه‌های پیشنهادی» خودتان اضافه کنید.

### Connection / اتصال

- **en:** The Android service no longer works on the main thread: status polling and the watchdog run on their own
  thread, and every call into the core has a time limit, so a hung core is restarted instead of freezing the app.
  Start, stop, tunnel and network changes run in order on one control thread.
- **en:** Reconnecting is bounded (5 s to 120 s apart, at most 8 tries in 10 minutes), pauses while there is no
  network and resumes when it comes back. When the tries are spent, a notification and Home suggest another server.
- **en:** Home says why the VPN went off when it was not you (Android ended it, another VPN took over, the engine
  hung, reconnecting gave up, …), with a "Change server" button when the engine hung or reconnecting gave up.
- **en:** Always-on VPN and Android's restarts start the VPN properly; the foreground service starts before the
  engine, and when Android refuses it the engine stays off and the reason is kept.
- **en:** Network changes are debounced (2.5 s) and the tunnel is rebuilt when the MTU changes. A connection test
  that fails within 20 s of a network switch is retried every 3 s.
- **en:** Ports from the upstream engine 1.0.22: Android 11 and older no longer crash the first time the WARP backup
  starts (pidfd probe guarded); a WARP engine stuck without a tunnel is restarted; Go crash output is kept for the
  next start; a clear "DNS" sign-in error when only the configured DNS servers fail; upstream-proxy detection and
  ping fixes.
- **en:** Settings › Connection › Reset connection settings puts transport, IP version, connections, network, DNS,
  MTU/QUIC and the region's routing lists back to their defaults; accounts, location, routing rules and the local
  proxy's address and login stay.
- **en:** Connection profiles (Settings): Browsing, Gaming and Download. Each one changes only settings the engine
  really reads (transport, IP version, number of connections, QUIC); Gaming also picks the location with the best
  Smart score. The page shows what will change and whether the engine restarts.
- **en:** Smart selection also weighs delay variation and failed tests from this session (from 3 tests on), keeps
  results for 10 minutes, and no longer stays stuck after a cancelled test.
- **en:** The Quick Settings tile and the widget switch off the main thread. A trusted Wi-Fi whose name Android hides
  never auto-connects.
- **fa:** سرویس اندروید دیگر روی رشته‌ی اصلی کار نمی‌کند و هر درخواست به موتور محدودیت زمانی دارد؛ موتوری که گیر کند
  دوباره راه‌اندازی می‌شود و برنامه هنگ نمی‌کند.
- **fa:** اتصال دوباره محدود است (۵ تا ۱۲۰ ثانیه فاصله، حداکثر ۸ بار در ۱۰ دقیقه) و بدون اینترنت صبر می‌کند. وقتی
  تلاش‌ها تمام شود، نوتیفیکیشن و صفحه‌ی اصلی سرور دیگری پیشنهاد می‌کنند.
- **fa:** صفحه‌ی اصلی می‌گوید وی‌پی‌ان چرا خاموش شد (وقتی کار شما نبوده) و اگر موتور گیر کرده یا اتصال دوباره ناموفق
  بوده، دکمه‌ی «تغییر سرور» دارد.
- **fa:** VPN همیشه‌روشن اندروید درست کار می‌کند؛ تغییر شبکه با تأخیر ۲٫۵ ثانیه اعمال می‌شود و تست ناموفق در ۲۰ ثانیه‌ی
  اول بعد از تغییر شبکه دوباره امتحان می‌شود.
- **fa:** از موتور اصلی ۱.۰.۲۲: رفع کرش اندروید ۱۱ و قدیمی‌تر در اولین اجرای WARP، راه‌اندازی دوباره‌ی WARP بدون تونل،
  نگه‌داشتن گزارش کرش، و خطای روشن «DNS» در ورود.
- **fa:** «بازنشانی تنظیمات اتصال» در تنظیمات › اتصال؛ حساب‌ها، مکان، قوانین مسیریابی و پروکسی محلی دست نمی‌خورند.
- **fa:** پروفایل‌های اتصال (مرور، بازی، دانلود) فقط تنظیماتی را عوض می‌کنند که موتور واقعاً می‌خواند؛ «بازی» بهترین
  مکان هوشمند را هم انتخاب می‌کند.
- **fa:** انتخاب هوشمند نوسان تأخیر و تست‌های ناموفق را هم حساب می‌کند و بعد از لغو تست گیر نمی‌کند.
- **fa:** کاشی تنظیمات سریع و ویجت بیرون از رشته‌ی اصلی کار می‌کنند و Wi-Fi مورد اعتماد با نام پنهان خودکار وصل نمی‌شود.

### Security / امنیت

- **en:** While the VPN runs, the local proxy (127.0.0.1:10810) asks for a login made for that run, so other apps on
  the phone cannot use it (unless you set your own login, or use proxy-only mode). The updater and the leak test use
  it. The WARP backup's local port is random on Android.
- **en:** Backups are encrypted with a passphrase you choose (scrypt + AES-256-GCM, `.avpnbackup`). Old plain backups
  still import. The backup also leaves out the WARP identity and the dashboard key. Opening a backup bounds scrypt's
  memory (128 MiB) and work together, so a crafted file cannot ask for gigabytes and crash the app.
- **en:** The routing lists are downloaded from fixed versions and checked against a SHA-256; a list that does not
  match is refused and the old one kept. The region's apps are no longer added to the bypass by themselves: add them
  with "Suggested apps" (automatic suggestions are off by default).
- **en:** The engine no longer trusts user-installed certificates on Android, like the rest of the app.
- **en:** Only ArshiaVPN's own notification can connect through the CONNECT action; another app only opens it.
  Turning the VPN off from the tile or the notification needs the phone unlocked (Android 12+).
- **en:** Security Center runs real leak tests (public IP, IPv6, DNS through the tunnel); an unknown result never
  counts as a pass, and it warns when split tunnelling leaves apps outside the VPN.
- **fa:** تا وقتی وی‌پی‌ان روشن است، پروکسی محلی یک رمز مخصوص همان اجرا می‌خواهد تا برنامه‌های دیگر گوشی نتوانند از آن
  استفاده کنند؛ پورت WARP روی اندروید تصادفی است.
- **fa:** پشتیبان با رمزی که خودتان انتخاب می‌کنید رمزگذاری می‌شود (`.avpnbackup`)؛ پشتیبان‌های قدیمی همچنان وارد
  می‌شوند. باز کردن پشتیبان حافظه‌ی scrypt را محدود می‌کند تا فایل دستکاری‌شده نتواند گیگابایت‌ها حافظه بخواهد و برنامه را
  ببندد.
- **fa:** فهرست‌های مسیریابی از نسخه‌ی ثابت دانلود و با SHA-256 بررسی می‌شوند؛ برنامه‌های منطقه دیگر خودبه‌خود به
  فهرست عبور اضافه نمی‌شوند (با «برنامه‌های پیشنهادی» اضافه کنید).
- **fa:** موتور دیگر به گواهی‌های نصب‌شده توسط کاربر اعتماد نمی‌کند؛ فقط نوتیفیکیشن خود برنامه می‌تواند وصل کند و خاموش
  کردن از کاشی یا نوتیفیکیشن قفل‌گشایی می‌خواهد.
- **fa:** مرکز امنیت تست نشت واقعی دارد (IP عمومی، IPv6، DNS) و نتیجه‌ی نامعلوم هرگز «سالم» حساب نمی‌شود.

- **en:** The core is built with Go 1.27.4 and updated golang.org/x/net 0.60.0, quic-go 0.59.1, brotli 1.2.7 and
  klauspost/compress 1.20.2, which fix the advisories govulncheck found reachable from the core's code (HTTP/2 and
  HTTP/3 parsing, certificate checks, decompression).
- **fa:** هسته با Go 1.27.4 و نسخه‌های به‌روز x/net، quic-go، brotli و compress ساخته می‌شود تا آسیب‌پذیری‌هایی که
  govulncheck پیدا کرد برطرف شوند.

### App / برنامه

- **en:** Home has a quick switch between all apps, selected apps and proxy only, and the server card says the
  quality in words.
- **en:** Stats label estimates honestly (stability, variation, HTTPS response time), the 30-day chart shows days
  without traffic as zero, and monthly totals use the Persian calendar in Persian.
- **en:** Hidden tabs no longer rebuild on every status poll and page timers stop in the background, for less battery
  use.
- **en:** After an in-app update, the VPN reconnects off the main thread.
- **fa:** صفحه‌ی اصلی کلید سریع حالت (همه‌ی برنامه‌ها / برنامه‌های انتخابی / فقط پروکسی) دارد و کیفیت سرور را با کلمه
  می‌گوید.
- **fa:** آمار برچسب‌های دقیق‌تر دارد، نمودار ۳۰ روزه روزهای بدون ترافیک را صفر نشان می‌دهد و جمع ماهانه در فارسی
  شمسی است.
- **fa:** زبانه‌های پنهان با هر به‌روزرسانی وضعیت دوباره ساخته نمی‌شوند و تایمرها در پس‌زمینه متوقف می‌شوند.
- **fa:** بعد از به‌روزرسانی داخل برنامه، اتصال دوباره بیرون از رشته‌ی اصلی انجام می‌شود.

### Release / انتشار

- **en:** The debug APK is no longer published in GitHub Releases (it is debuggable and imports settings from
  external storage). CI still builds it, as the `ArshiaVPN-android-debug` workflow artifact, for testing. The in-app
  updater never chose it, so updates are unaffected.
- **en:** CI: every GitHub Action is pinned to a full commit SHA (with its version in a comment); checkout keeps no
  credentials. The release key and `key.properties` are written only for the release build step and deleted right
  after it in an `always()` step (the debug build now runs before the key exists).
- **en:** CI: a `govulncheck` job for the Go core, and Dependabot (weekly, few PRs) for GitHub Actions, Go modules
  (`core/`) and pub packages (`app/`).
- **en:** CI publishes a version whose CHANGELOG heading says "(pre-release)" as a GitHub Pre-release that is never
  marked latest, so the in-app updater offers it only with "Offer test versions" on.
- **fa:** فایل debug دیگر در GitHub Releases منتشر نمی‌شود و فقط به‌عنوان آرتیفکت CI برای تست ساخته می‌شود؛
  به‌روزرسانی داخل برنامه هرگز آن را انتخاب نمی‌کرد.
- **fa:** نسخه‌ای که عنوانش در CHANGELOG «(pre-release)» دارد، در گیت‌هاب به‌صورت پیش‌انتشار منتشر می‌شود و برنامه فقط با
  روشن بودن «دریافت نسخه‌های آزمایشی» آن را پیشنهاد می‌دهد.
- **fa:** CI: همه‌ی actionها به commit SHA پین شدند، کلید انتشار فقط در مرحله‌ی ساخت release روی runner است و بلافاصله
  پاک می‌شود، و govulncheck و Dependabot اضافه شدند.

### Security / امنیت

- **en:** Android cloud backup and device transfer also leave out the WARP identity (`warp/`), `config.json`,
  `dashboard.key`, the shared preferences and `accounts/secret.key` (the accounts folder already was). A restored
  copy registers WARP again and starts from default connection settings.
- **en:** Logs › Copy all masks emails and full IP addresses in the copied text (loopback addresses stay). The page
  itself still shows verbose logs in full.
- **fa:** پشتیبان‌گیری ابری و انتقال به گوشی جدید، هویت WARP، `config.json`، `dashboard.key`، تنظیمات
  SharedPreferences و `secret.key` را هم منتقل نمی‌کند.
- **fa:** «کپی همه» در صفحه‌ی لاگ، ایمیل‌ها و نشانی‌های IP کامل را پنهان می‌کند.

### Docs / مستندات

- **en:** README and the website describe the in-app updater correctly (GitHub Releases only, SHA-256 and the pinned
  release certificate checked, installed only after you confirm), list `REQUEST_INSTALL_PACKAGES` and
  `FOREGROUND_SERVICE_DATA_SYNC`, show 2.5.0 and the history through 2.5.0, say that the "shared relay" switch does
  nothing in builds from this repository, and no longer state an unverifiable hev-socks5-tunnel version.
- **fa:** README و سایت درباره‌ی به‌روزرسانی داخل برنامه، مجوزها، نسخه‌ی ۲.۵.۰ و گزینه‌ی «رله‌ی اشتراکی» اصلاح شدند.

### Not yet tested on a device / هنوز روی گوشی تست نشده

- **en:** Tested by unit and widget tests and by CI's build only. Still to check on real phones: the service's
  reconnect, watchdog and always-on start; the stop reason on Home after a real failure; the per-run proxy login
  with the updater and leak test; encrypted backup export/import; the pinned routing list downloads; the tile,
  widget and notification on Android 12+ (unlock); trusted Wi-Fi with a hidden SSID; the WARP pidfd guard on
  Android 11 and older; the reconnect after an in-app update; and the connection profiles' real effect on speed.
- **fa:** فقط با تست‌های خودکار و ساخت CI بررسی شده است. هنوز باید روی گوشی واقعی امتحان شود: اتصال دوباره و
  نگهبان سرویس، دلیل خاموش شدن در صفحه‌ی اصلی، رمز پروکسی محلی، پشتیبان رمزگذاری‌شده، دانلود فهرست‌های مسیریابی،
  کاشی/ویجت/نوتیفیکیشن در اندروید ۱۲ به بالا، Wi-Fi با نام پنهان، WARP در اندروید ۱۱ و قدیمی‌تر، اتصال بعد از
  به‌روزرسانی، و اثر واقعی پروفایل‌های اتصال.

## 2.5.0 — 2026-12-04

### Updates / به‌روزرسانی

- **en:** The update card shows the release date, and "Later" puts it off for a day (× still skips that version
  until a newer one).
- **en:** An update must be signed with ArshiaVPN's official release key, built into the app, whatever the release
  says; it must also run on the phone (its Android version and processor) before Android's installer is opened.
- **en:** Leaving the app no longer stops a download: Android keeps it going with a progress notification. If the app
  is closed for good, the download continues where it stopped the next time.
- **en:** Settings › Updates shows the release date and can offer test versions (GitHub pre-releases); off by default.
- **en:** The old update code inherited from the desktop app, which nothing used on Android, is gone: there is one
  update system.
- **fa:** کارت به‌روزرسانی تاریخ انتشار را نشان می‌دهد و دکمه «بعدا یادآوری کن» آن را یک روز کنار می‌گذارد (× همچنان
  آن نسخه را تا نسخه بعدی رد می‌کند).
- **fa:** به‌روزرسانی فقط با کلید امضای رسمی ArshiaVPN که داخل خود برنامه ثبت شده نصب می‌شود، و پیش از نصب سازگاری با
  نسخه اندروید و پردازنده گوشی بررسی می‌شود.
- **fa:** با رفتن به برنامه دیگر، دانلود با یک نوتیفیکیشن پیشرفت ادامه پیدا می‌کند؛ اگر برنامه کامل بسته شود، دفعه بعد
  از همان‌جا ادامه می‌دهد.
- **fa:** تنظیمات › به‌روزرسانی تاریخ انتشار و گزینه دریافت نسخه‌های آزمایشی (Pre-release) را دارد؛ پیش‌فرض خاموش.
- **fa:** کد قدیمی آپدیت که از نسخه دسکتاپ مانده بود و روی اندروید استفاده نمی‌شد حذف شد؛ حالا فقط یک سیستم آپدیت هست.

### Release / انتشار

- **en:** CI fails a release whose APKs are not signed with the certificate the app pins.

## 2.4.0 — 2026-12-04

### Updates / به‌روزرسانی

- **en:** In-app updates. When a new version is published on GitHub Releases, a card on the home page shows its
  number, what changed, Download and install, and × to close it until the next version. The APK for the phone's
  processor downloads inside the app with its progress, size, Cancel and resume, and is checked before it is ever
  offered: GitHub's SHA-256 of the file (or the release's SHA256SUMS.txt), its size, that it is ArshiaVPN, newer, and
  signed with the same key as the installed app. Android's own installer then asks you to confirm; your accounts and
  settings stay, and a VPN that was on reconnects after the update.
- **en:** Settings › Updates: the installed and the latest version, the last check, Check for updates, the new
  version's changes, and the automatic check (on by default: when the app opens, at most twice a day, nothing in the
  background). Drafts and pre-releases are never offered.
- **fa:** به‌روزرسانی داخل برنامه: وقتی نسخه‌ی جدیدی در GitHub Releases منتشر شود، کارتی در صفحه‌ی اصلی شماره‌ی نسخه،
  تغییرات، دکمه‌ی «دانلود و نصب» و دکمه‌ی × را نشان می‌دهد. APK مناسب پردازنده‌ی گوشی داخل برنامه دانلود می‌شود (درصد،
  حجم، لغو و ادامه‌ی دانلود) و پیش از نصب، هش SHA-256، حجم، نام بسته، جدیدتر بودن و امضای آن بررسی می‌شود. نصب با تایید
  خودتان در پنجره‌ی اندروید انجام می‌شود، حساب‌ها و تنظیمات می‌مانند و VPN روشن دوباره وصل می‌شود.
- **fa:** بخش «تنظیمات › به‌روزرسانی»: نسخه‌ی نصب‌شده و آخرین نسخه، زمان آخرین بررسی، دکمه‌ی بررسی، تغییرات نسخه‌ی جدید
  و بررسی خودکار (حداکثر دو بار در روز هنگام باز شدن برنامه، بدون کار در پس‌زمینه).

### Release / انتشار

- **en:** The release job publishes this version's CHANGELOG section as the release notes (the app shows it as
  "What's new"), checks SHA256SUMS.txt, and fails a release the in-app update could not use.

## 2.3.1 — 2026-12-04

### Updates / به‌روزرسانی

- **en:** Every APK of a release now has the same versionCode (23100 for 2.3.1). Flutter added 1000/2000/4000 per
  ABI to the split APKs, so 2.3.0's universal APK (and `ArshiaVPN.apk`, 2300) could not be installed over an
  arm64 2.2.0 (4005) or 2.3.0 (4300) - Android refused it as a downgrade. 2.3.1 installs as an update over every
  earlier release from any of its APKs, keeps the signature, the accounts and the settings, and CI fails a build
  whose APKs disagree.
- **fa:** همه‌ی APKهای یک نسخه حالا versionCode یکسان دارند (۲۳۱۰۰ برای 2.3.1). Flutter به APKهای هر معماری
  ۱۰۰۰/۲۰۰۰/۴۰۰۰ اضافه می‌کرد، پس APK همگانی 2.3.0 (و `ArshiaVPN.apk`) روی نسخه‌ی arm64 قبلی نصب نمی‌شد
  (اندروید آن را پایین‌آوردن نسخه می‌دانست). 2.3.1 از هر APK خودش روی همه‌ی نسخه‌های قبلی به‌روزرسانی می‌شود و
  حساب و تنظیمات می‌مانند.

### Fixes / رفع اشکال

- **en:** The watchdog no longer restarts a healthy core after the phone slept: it compared the core's wall-clock
  heartbeat with now, which counts sleep; it now checks that the beat moves, on the uptime clock (which, like the
  core's ticker, stops in sleep). A stopped core reports no beat, the poll keeps running after a restart (it used to
  stop for good), a restart in progress is not taken for a stopped core, and a hung daemon can no longer hold the
  app's worker thread for ever (`Mobile.Stop` waits a bounded time).
- **en:** A tunnel that is up but unconfirmed is no longer "retried" while a connect is still being tried: on a slow
  network every retry ended the connect under way, so none finished.
- **en:** A connect asked for while the session is already up tests the connection again; before, it cleared the
  last test and nothing ran another, so the tunnel was never confirmed and the phone kept asking.
- **en:** The notification shows the exit country only for a confirmed tunnel; otherwise "Connecting…".
- **en:** The VPN is marked not metered again, which on Android means it inherits the meteredness of the network
  under it and follows every Wi-Fi/mobile switch. 2.3.0 marked it metered whenever it started on mobile data, which
  kept it metered on Wi-Fi too.
- **en:** A keystore that fails for a moment no longer replaces the password seed (which lost every stored
  password); only a key that is really gone, or a damaged file, makes a new one.
- **fa:** نگهبان دیگر بعد از خواب گوشی هسته‌ی سالم را راه‌اندازی مجدد نمی‌کند؛ حرکت ضربان با ساعت uptime سنجیده
  می‌شود. بعد از راه‌اندازی مجدد پایش ادامه دارد و `Mobile.Stop` بی‌پایان منتظر نمی‌ماند.
- **fa:** وقتی اتصالی در حال تلاش است، «تلاش دوباره» آن را قطع نمی‌کند (روی شبکه‌ی کند هیچ اتصالی تمام نمی‌شد).
- **fa:** اتصال روی نشستی که بالا است، دوباره تست می‌شود تا تونل تایید شود.
- **fa:** اعلان فقط برای تونل تاییدشده کشور را نشان می‌دهد.
- **fa:** VPN دوباره «غیر metered» علامت می‌خورد، یعنی از شبکه‌ی زیرش پیروی می‌کند (Wi-Fi یا داده‌ی موبایل).
- **fa:** خطای لحظه‌ای keystore دیگر بذر رمزها را عوض نمی‌کند و رمزهای ذخیره‌شده از دست نمی‌روند.

### Tests / تست‌ها

- **en:** `TestUpgradeFrom220KeepsTheSignIn` (an account written by 2.2.0 keeps its tokens and password across two
  starts under the keystore seed), `TestConnectOnALiveSessionTestsAgain`, `TestLastBeatIsZeroWithoutACore`.
- **fa:** تست مهاجرت از 2.2.0، تست اتصال روی نشست زنده، و تست ضربان بدون هسته.

## 2.3.0 — 2026-12-03

### Security / امنیت

- **en:** The accounts folder is out of Android's Auto Backup, cloud backup and device-to-device transfer: it holds
  the Firefox Account's OAuth tokens, the encrypted password and the key that decrypts it. Settings still travel; a
  sign-in does not.
- **en:** Stored passwords no longer sit under a key file beside them: the core derives the key from a seed the app
  keeps wrapped by the Android Keystore (`SecretSeed`), so a copy of the data folder - a backup, a pulled app
  directory - cannot decrypt them. A password written before this is re-encrypted the first time it is read; losing
  the keystore key (a factory reset) asks for the password again instead of exposing it.
- **fa:** پوشه‌ی حساب‌ها از پشتیبان خودکار اندروید، پشتیبان ابری و انتقال دستگاه بیرون رفت: توکن‌های OAuth، رمز
  رمزشده و کلید رمزگشایی در آن هستند. تنظیمات منتقل می‌شوند، ورود نه.
- **fa:** رمزهای ذخیره‌شده دیگر زیر کلیدِ کنار خودشان نیستند: هسته کلید را از بذری می‌سازد که برنامه با Android
  Keystore می‌پیچد (`SecretSeed`)، پس یک کپی از پوشه‌ی داده نمی‌تواند رمزها را باز کند. رمزهای قبلی در نخستین
  خواندن دوباره رمز می‌شوند؛ از دست رفتن کلید keystore یعنی پرسیدن دوباره‌ی رمز، نه افشای آن.

### Fixes / رفع اشکال

- **en:** The notification, the home-screen widget and the Quick Settings tile show *connected* only when the tunnel
  actually carries traffic (`Daemon.TunnelConnected`, the same rule the app's screens use), not because the exit
  country was known - that country stays set while a session is replaced, which kept the widget green through an
  outage.
- **en:** A tunnel that is up but confirmed by nothing is retried with a growing pause instead of staying silent until
  the user notices, and the core's switch (`isOn`) is no longer read as the tunnel's state.
- **en:** A core that stops answering (a deadlock, not a crash) is restarted by a watchdog fed by its own lock, and
  after two failed restarts the VPN turns itself off and says so rather than holding traffic it cannot carry.
- **en:** The app stops polling while it is off screen, and the notification service polls a quiet notification every
  15 s instead of every 3 s: the two pollers were the app's steady background cost.
- **en:** The VPN is as metered as the network under it, so a mobile-data VPN is no longer treated as Wi-Fi by Android
  and the apps.
- **en:** The tunnel's MTU follows the underlying network's (less the tunnel's overhead) instead of a fixed 1500,
  which lost the big packets under a 1492 path and left pages half-loaded.
- **en:** Auto-connect tells Wi-Fi networks apart without a location permission (the network's handle), so moving from
  one untrusted network to another connects again.
- **en:** A pending system dialog (the VPN consent, save, open) is answered when the screen goes away, instead of
  leaving the app waiting on a future that never completes.
- **en:** Proxy mode accepts 1024 connections instead of 256, which a browser with many tabs reached.
- **en:** `proguard-rules.pro` is wired into the release build, so the rules that keep `Tun2Socks`'s JNI names cannot
  be forgotten when shrinking is turned on.
- **fa:** نوتیفیکیشن، ویجت و کاشی تنظیمات سریع فقط وقتی «متصل» را نشان می‌دهند که تونل واقعاً ترافیک می‌برد، نه
  به‌خاطر دانستن کشور خروج.
- **fa:** تونلی که بالا است ولی چیزی تاییدش نمی‌کند با فاصله‌ی روبه‌رشد دوباره تلاش می‌شود؛ کلید روشن/خاموش هسته
  دیگر به‌جای وضعیت تونل خوانده نمی‌شود.
- **fa:** هسته‌ای که پاسخ نمی‌دهد (قفل‌شدن، نه کرش) با یک نگهبان که از قفل خودش تغذیه می‌شود راه‌اندازی مجدد
  می‌شود و پس از دو تلاش، VPN خودش را خاموش می‌کند و می‌گوید.
- **fa:** برنامه بیرون از صفحه polling نمی‌کند و سرویس اعلان یک اعلان بی‌تغییر را هر ۱۵ ثانیه می‌پرسد، نه هر ۳
  ثانیه.
- **fa:** VPN به‌اندازه‌ی شبکه‌ی زیرش metered است؛ MTU از شبکه‌ی زیرین می‌آید، نه ۱۵۰۰ ثابت؛ auto-connect شبکه‌های
  Wi-Fi را بدون مجوز موقعیت از هم جدا می‌کند؛ پاسخ دیالوگ‌های معلق هنگام بسته شدن صفحه داده می‌شود؛ سقف حالت
  پروکسی ۱۰۲۴ شد؛ و `proguard-rules.pro` به بیلد وصل شد.

### Build / ساخت

- **en:** `intl` is pinned to the version the lock file had; the version is 2.3.0 (versionCode 2300).
- **fa:** نسخه `intl` پین شد؛ نسخه 2.3.0 (versionCode 2300).

### Tests / تست‌ها

- **en:** `TestTunnelConfirmed` pins every branch of the connected rule; `hostkey_test.go` pins that the host key
  encrypts, that the key file cannot open what it wrote, and that a password written under the old key is
  re-encrypted on read.
- **fa:** `TestTunnelConfirmed` شاخه‌های قاعده‌ی «متصل» را ثابت می‌کند و `hostkey_test.go` رمزنگاری با کلید میزبان
  و مهاجرت رمزهای قدیمی را.

## 2.2.0 — 2026-12-03

### Per-app data usage / مصرف داده‌ی هر برنامه

- **en:** Statistics → *Per-app usage*: the data each app used on the phone, today, in the last 7 days or this month,
  on Wi-Fi and mobile data, download and upload, largest first, with a search (Persian/Arabic letters folded). The
  figures are Android's own count (`NetworkStatsManager.querySummary`), read on the phone only. They are
  **device-wide** and labelled so: Android counts a VPN's traffic to the app that made it, on the network under the
  VPN, and has no public per-app count of the VPN's share (no `TYPE_VPN` template; the tunnel engine sees SOCKS
  connections, not app UIDs), so no VPN-only split is shown or estimated. System UIDs and uninstalled apps are one
  line, hotspot/tethering another. Needs *Usage access* (`PACKAGE_USAGE_STATS`), which only the user can turn on: the
  page explains it, opens the setting and notices the grant (or its removal) on return; without it nothing is read.
  Android 9 and older: mobile data needs the phone-state permission, which the app does not ask for, so it is shown
  as not available rather than zero. Read off the UI thread, kept per range while the app runs, refreshed when the
  page opens and on pull-to-refresh only (no polling).
- **fa:** آمار ← *مصرف هر برنامه*: حجمی که هر برنامه روی گوشی مصرف کرده، امروز، ۷ روز اخیر یا این ماه، روی Wi-Fi و
  داده همراه، دانلود و آپلود، به ترتیب بیشترین مصرف، با جستجو. اعداد شمارش خود اندروید است و فقط روی گوشی خوانده
  می‌شود. این آمار **کل دستگاه** است و همین روی صفحه نوشته شده: اندروید ترافیک VPN را به برنامه‌ی سازنده‌اش روی
  شبکه‌ی زیرین می‌شمارد و سهم VPN هر برنامه را جدا نمی‌کند، پس هیچ عدد تخمینی برای VPN نشان داده نمی‌شود. برنامه‌های
  سیستمی و حذف‌شده یک ردیف‌اند و هات‌اسپات ردیفی دیگر. به «دسترسی به داده‌های استفاده» نیاز دارد که فقط کاربر
  می‌تواند روشن کند: صفحه توضیح می‌دهد، تنظیمات را باز می‌کند و هنگام برگشت اجازه را تشخیص می‌دهد. در اندروید ۹ و
  قدیمی‌تر داده همراه «در دسترس نیست» نوشته می‌شود، نه صفر. خواندن بیرون از رشته‌ی UI، نگهداری برای هر بازه، و
  تازه‌سازی فقط با باز کردن صفحه یا کشیدن به پایین.

### Fixes (debug pass) / رفع اشکال

- **en:** A core that cannot start is now reported (the app's error, the tile/widget open the app) before the VPN
  service starts, instead of a VPN briefly holding the phone's traffic with nothing behind it. A preferences file
  with a value of the wrong type (damaged or hand-edited) no longer stops the app from starting every time; it falls
  back to defaults. The Security tab asked Android for its state twice each time it was built.
- **fa:** اگر هسته راه نیفتد، خطا پیش از روشن شدن سرویس VPN گزارش می‌شود و VPN بی‌پشتوانه ترافیک را نگه نمی‌دارد.
  فایل تنظیماتی که مقدار نوع‌اشتباه دارد دیگر باعث نمی‌شود برنامه هر بار باز نشود. تب امنیت هر بار دو بار وضعیت را
  از اندروید می‌پرسید.

### New app icon / آیکون جدید برنامه

- **en:** A new mark everywhere on Android: a bold geometric "A" of two glowing emerald strokes with a keyhole in
  its crossbar, on a polished black/graphite glass tile with a neon green underglow. Adaptive launcher icon as
  vectors (foreground in the 66 dp safe zone, glass background, monochrome layer for Android 13 themed icons),
  legacy and round PNGs for every density, Play Store 512 px icon, notification and Quick Settings icons (a
  simplified silhouette whose keyhole still reads at 24 dp), the launch screen and Android 12+ splash, the
  home-screen widget's buttons, the Android TV banner, and the in-app logo (header, About, sign-in dialog), which
  replaces the globe-in-shield. Vector masters in `app/assets/branding/`; all made by `app/tool/arshia_icons.py`.
  Screenshots regenerated.
- **fa:** نشان تازه در همه‌جای اندروید: حرف «A» هندسی و پررنگ از دو خط زمردی درخشان که در میله‌ی وسطش یک سوراخ
  کلید است، روی کاشی شیشه‌ای براق مشکی/گرافیتی با درخشش نئونی سبز از پایین. آیکون تطبیقی لانچر به‌صورت برداری
  (پیش‌زمینه در محدوده‌ی امن ۶۶dp، پس‌زمینه‌ی شیشه‌ای، لایه‌ی تک‌رنگ برای آیکون‌های تم‌دار اندروید ۱۳)، PNGهای
  قدیمی و گرد برای همه‌ی تراکم‌ها، آیکون ۵۱۲ پیکسلی Play Store، آیکون اعلان و کاشی تنظیمات سریع (نسخه‌ی ساده‌شده
  که سوراخ کلیدش در ۲۴dp هم دیده می‌شود)، صفحه‌ی شروع و اسپلش اندروید ۱۲ به بعد، دکمه‌های ویجت صفحه‌ی اصلی، بنر
  Android TV و لوگوی داخل برنامه (سربرگ، درباره، پنجره‌ی ورود) به‌جای کره‌ی داخل سپر. فایل‌های برداری اصلی در
  `app/assets/branding/`؛ همه با `app/tool/arshia_icons.py` ساخته می‌شوند. اسکرین‌شات‌ها دوباره ساخته شدند.

### Tests

- `go test -race` found two more test-only data races: a test shortening the UDP keepalive times
  (`proxy/udp_h2.go`) or the adapter check (`tunservice/session.go`) while an earlier test's connection or session
  still read them. Those durations are now atomic.
- One more, in `tunservice`: a test restored the egress hooks (`setEgress`/`clearEgress`) while an earlier
  session was still closing and calling them. The hooks are now read through an atomic pointer.

## 2.1.0 — 2026-12-02

### From upstream Arman VPN 1.0.21 (2026-12-01)

Compared: upstream `48228f9` (1.0.20 update notice, the commit ArshiaVPN was imported from) → tag `v1.0.21`
(`feb27ff`), 142 files.

Ported:

- **Cloudflare WARP as a backup way to Mozilla** — `core/internal/warp` (runs the Aether engine as a separate
  process, SOCKS5 on loopback, restart with backoff, gateway search), `core/internal/service/warp*.go` (direct
  first, WARP after a 5 s head start and a failed direct connect; `GET /api/warp`, `POST /api/warp/test`,
  `POST /api/warp/clear`; `warp` in `/api/status`), `proxy/warp_session.go`, `network.warp_enabled` (on by default),
  the WARP page (`app/lib/ui/warp_details.dart`), Cloudflare logo, `SetWarpEngine` / `libaether.so` packaging.
- Upstream proxy: SOCKS5/HTTP auto-detection (`resolver/detect.go`, `resolver/httpconnect.go`) and a test endpoint
  (`POST /api/upstream-proxy/test`).
- Guardian route remembered per network (by operator, apart through a proxy), `netstate` network label.
- Edge scan sends a probe request to prove data flows; edge/route fixes; bursts of refusals at the connection limit
  are reported once (`proxy/repeated.go`, `proxy/socks.go`); renewal starts a new session when there is no pass.
- `localhost` never asked of DNS (`egress`); stale temporary files removed (`securefile.RemoveStale`).
- The phone's time zone in the core (`mobile.SetTimeZone`): data-usage days start at local midnight, not 03:30
  Tehran time.
- App: update-notice snooze (3 days), WARP failure texts, `warp` connection route colour, new flags (ir, az, bd, cn,
  hu, id, ru, sa, tr, tw, vn), translations for the new strings (Persian included), Android 13 themed (monochrome)
  launcher icon — redrawn from ArshiaVPN's own logo.

Changed for ArshiaVPN (Mozilla stays the only engine and the only exit):

- `network.warp_only` ("WARP alone, never Mozilla") is ignored by the core and not offered in the app.
- `network.warp_always` is not offered; the switch writes it off.
- `routing.warp` rules (upstream sends Telegram, Instagram, WhatsApp and YouTube through WARP *instead of* Mozilla)
  never reach the router.
- The WARP engine stops when the VPN is turned off (upstream keeps it while the core runs).

Skipped: desktop-only changes (Windows/macOS/Linux build scripts and installers, `desktop_integration.dart`,
desktop web dashboard pages beyond the core's embedded files), the upstream `overview_page`/`mobile_shell`/
`welcome_page` UI (replaced by ArshiaVPN's own screens), the optional private build profile (`build-profile`
action, needs upstream's secrets), `.github/updates.json`.

### ArshiaVPN

- Settings → **Backup connection (Cloudflare WARP)** (en/fa) with *WARP backup details*; disabled with "Not part of
  this build" when the engine is missing.
- Home and Security Center show the engine in use: *Mozilla · direct*, *Trying the WARP backup…*, or
  *Mozilla · via WARP backup*. Statistics show the session's engine and how many sessions used WARP; History marks
  WARP sessions (`engine` in `arshia_history.json`).
- Attribution: NOTICE, README, About → Open-source licenses (Aether, AGPLv3).
- CI: pinned WARP engine download (SHA-256 checked) into `jniLibs`, APKs checked for `libaether.so`,
  `go test -race`, staticcheck (correctness checks).

### Bugs found and fixed in the debug pass

1. **Connected while the WARP backup had no tunnel** — `coreReportsConnected` now also requires WARP's tunnel when
   the connections go through it (test: `a WARP backup without its tunnel is never shown connected`).
2. **WARP engine kept running after disconnect** — the core stays up with the proxy off while the app is open, and
   the Aether process kept its Cloudflare tunnel; turning the proxy off now stops it (`TestProxyOffDropsWarp`).
3. **Overlapping history writes** — two saves could write the same `.tmp` file at once and corrupt or lose the
   history; saves are now serialized.
4. **Possible ANR on closing the app** — `MainActivity.onDestroy` stopped the core on the UI thread (waits up to
   15 s plus the WARP engine); now on a background thread. `startCore` runs off the UI thread, `startCore`/`stopCore`
   are synchronized, and a stop is skipped when the VPN was turned on meanwhile.
5. **Thread leak** — each `MainActivity` created an executor that was never shut down; now shut down in
   `onDestroy`, and late channel calls are refused cleanly instead of throwing `RejectedExecutionException`.
6. **Long status lines** on Home (WARP messages, Persian) could overflow on small phones — centred, two lines max,
   ellipsis.
7. `update_manifest_test` failed on arm64 hosts (the fixture had no Linux arm64 archive); it was wrongly blamed on
   the sandbox proxy in TESTING.md.
8. Strict analysis (`strict-casts`, `strict-inference`, `strict-raw-types`) enabled; two inference issues fixed.
9. staticcheck: no correctness bug in the core; two intentional patterns annotated.
10. Test harness: settings taps under the navigation bar (now scrolled into view).
11. **Data race in the core's network watcher** (found by the new `go test -race` step) — `watchNetwork` read the
    test-replaceable `networkNow`/`networkWatchInterval` from a goroutine that can outlive `Daemon.Run`; Run now
    passes them in.

## 2.0.0 — 2026-12-02

5-tab UI (Home orbit, Servers list + world map, Security Center, Statistics, Settings), History, Automation, Split
tunnel, Persian/English, new release key (uninstall 1.x first). See the README.

## 1.0.0 — 2026-12-01

First ArshiaVPN release: Android-only rebrand of Arman VPN 1.0.20.
