<p align="center">
  <img src="docs/images/logo.png" width="128" alt="ArshiaVPN logo">
</p>

<h1 align="center">ArshiaVPN 2.3</h1>

<p align="center">
  Android VPN client for Mozilla's VPN network — sign in with a free Firefox Account, no server of your own.<br>
  <a href="https://github.com/arshia8058/ArshiaVPN/releases/latest"><b>Download the latest APK</b></a>
  · <a href="#فارسی">فارسی</a>
</p>

<p align="center">
  <img src="docs/screenshots/v2/home_connected_en_large.png" width="250" alt="Home">
  <img src="docs/screenshots/v2/home_warp_en_large.png" width="250" alt="Home via the WARP backup">
  <img src="docs/screenshots/v2/servers_map_en_large.png" width="250" alt="Servers map">
  <img src="docs/screenshots/v2/security_en_large.png" width="250" alt="Security Center">
</p>
<p align="center"><sub>Screenshots are rendered by the widget tests (<code>app/test/screenshots_test.dart</code>) with a
fake engine; the figures in them are test fixtures, not a real session.</sub></p>

> **Unofficial.** ArshiaVPN is not affiliated with, endorsed by, or supported by Mozilla.
> Using Mozilla's service may be subject to [Mozilla's terms](https://www.mozilla.org/about/legal/terms/).

---

## English

### What it is

ArshiaVPN is an Android app (Android 8.0+, package `com.arshia.vpn`) that carries your phone's traffic through
Mozilla's VPN proxy network — the network Firefox's built-in VPN uses. **It has one engine only: the
Mozilla/Firefox engine** (Firefox Account → Guardian proxy pass → Mozilla's TLS / HTTP/2 / HTTP/3 MASQUE proxies).
There is no VLESS, VMess, Reality, sing-box or any other protocol, and no admin backend or server of ours: the app
talks only to Mozilla's services and the proxies Mozilla runs — and, only as an optional backup when Mozilla is
blocked on your network, to Cloudflare WARP (see below).

It is a fork of [armanlife/arman-vpn-client](https://github.com/armanlife/arman-vpn-client) (GPLv3) with an
Android-only focus, a new name and a redesigned interface.

**About "Fenix".** Fenix is Mozilla's codename for Firefox for Android. ArshiaVPN is *not* Firefox, *not* Fenix and
*not* the paid Mozilla VPN app (WireGuard). It contains no Firefox code; its Go core signs in to Firefox Accounts as a
Firefox client and uses the same proxy service that Firefox's built-in VPN uses. Where the app says "Mozilla VPN
network (Fenix)" it means that engine.

### What's new in 2.1

- **Backup connection (Cloudflare WARP)** — ported from upstream Arman VPN 1.0.21. When Mozilla's servers do not
  answer directly on your network, the core starts Cloudflare WARP (the [Aether](https://github.com/CluvexStudio/Aether)
  engine, bundled as `libaether.so`) and reaches Mozilla *through* it. Mozilla stays the engine and the exit: sites
  still see Mozilla's address. Settings → *Backup connection (Cloudflare WARP)*, on by default as upstream; details,
  a WARP test and its log under *WARP backup details*. There is no "WARP only" mode and no site is sent past Mozilla.
- Home and the Security Center show which engine is in use: *Mozilla · direct* or *Mozilla · via WARP backup*;
  Statistics and History record it per session. Connected is never shown while the WARP backup has lost its tunnel.
- Upstream 1.0.21 fixes: upstream-proxy detection (SOCKS5/HTTP) and test, Guardian route remembered per network,
  edge-scan and repeated-failure fixes, the phone's time zone in the core (data usage days start at local midnight),
  Android 13 themed launcher icon, more flags.
- Debug pass: see [CHANGELOG.md](CHANGELOG.md).
- **Updates in place over 2.0** (same signing key).

#### How the WARP backup works (and what it means for privacy)

1. A connection to Mozilla is tried directly first. If it has not got through after a few seconds, the WARP engine
   starts beside it; if the direct one fails, the connection is made again through WARP.
2. On first use the engine registers a free WARP device identity with Cloudflare's API and keeps it in the app's
   private storage.
3. Through WARP, Cloudflare sees that you connect, and to which Mozilla server — but only encrypted TLS/MASQUE
   traffic to Mozilla, never the sites you visit. Mozilla sees the same as without WARP.
4. WARP stops when you disconnect, when you change networks (the next connection tries Mozilla directly again), or
   when you turn the switch off. An upstream proxy you set yourself takes precedence over WARP.

### What's new in 2.0

| Area | What you get |
|---|---|
| Home | Orbit connect button, real status (Connected only after the engine's connection test passes), timer, live download/upload speed, public IP, favorites |
| Servers | List and dotted world map, cities per country, real delay tests ("Test ping"), favorites, Smart select (delay + this phone's own success history; Mozilla publishes no server load) |
| Security Center | Encrypted tunnel, kill switch (Always-on + Block connections without VPN, read from Android), DNS through the tunnel, IPv6 leak protection, public IP and exit location — each marked Verified, Configured, Unavailable or Off; never guessed |
| Statistics | Session and total traffic from the engine's counters, speed chart, connection-test history |
| Per-app usage | Each app's data (Wi-Fi + mobile; today / 7 days / this month) from Android's own count, after the user allows Usage access. Device-wide: Android does not split out the VPN's share |
| History | Local session log (start, end, duration, location, data) |
| Automation | Connect on untrusted Wi-Fi / on mobile data, trusted Wi-Fi list, reconnect with backoff, restart watch after boot |
| Split tunnel | All apps / only selected apps / bypass selected apps |
| Everywhere | 5-tab navigation, English and Persian (RTL), small-phone layouts tested |

### Architecture

```mermaid
flowchart LR
  subgraph Phone
    UI[Flutter UI<br/>Home · Servers · Security · Statistics · Settings]
    Logic[lib/engine · servers · monitor · security · storage]
    K[Kotlin: MainActivity channels,<br/>CoreService VpnService, Automation]
    T[hev-socks5-tunnel<br/>TUN → SOCKS5]
    Core[Go core (gomobile aar)<br/>SOCKS5, DoH, H2/H3 sessions]
  end
  FxA[(Firefox Accounts)]
  G[(Guardian<br/>vpn.mozilla.org)]
  RS[(Remote Settings<br/>server list)]
  P[(Mozilla proxies<br/>TLS · HTTP/2 · HTTP/3 MASQUE)]
  UI --> Logic --> K
  K -->|VpnService fd| T --> Core
  Logic <-->|local API| Core
  Core --> FxA
  Core --> G
  Core --> RS
  Core ==>|your traffic| P
```

More detail: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). What is tested where: [docs/TESTING.md](docs/TESTING.md).

### Requirement: a Firefox Account

You need a free Firefox Account (create one at <https://accounts.firefox.com>). Mozilla grants a monthly data
allowance per account; the app shows how much is used. No server, subscription or config file.

### Install

1. **From 2.0:** 2.1 installs over it in place (same signing key); your accounts and settings stay.
   **From 1.x:** uninstall 1.x first — 2.x is signed with a new release key, so Android refuses to install it over
   1.x ("App not installed" / "package conflicts"). You will sign in again after installing.
2. Download from [Releases](https://github.com/arshia8058/ArshiaVPN/releases/latest):
   `ArshiaVPN-2.3.0-arm64-v8a.apk` (most phones from the last ~8 years) or `ArshiaVPN-2.3.0-universal.apk`
   (any phone).
3. Open it and allow "Install unknown apps" for your browser / file manager when asked.
4. Open ArshiaVPN → sign in with your Firefox Account → tap the big button → accept Android's VPN request (and the
   notification permission on Android 13+).

Check the signature (optional): `apksigner verify --print-certs ArshiaVPN-2.3.0-arm64-v8a.apk` must show the
certificate SHA-256 `e02de6134662ca6ec24dcd3184300a3d5f44c3a84cd3cd720abc011219bff48c`.

### Build

CI does it: every push to `main` runs `go vet`/`go test -race`/staticcheck and `flutter analyze`/`flutter test`,
downloads the pinned WARP engine (`.github/actions/warp-engine`, SHA-256 checked) and builds the APKs
(`.github/workflows/android.yml`). Artifacts:

- `ArshiaVPN-android` — release APKs per ABI and universal, plus `ArshiaVPN-<v>-debug.apk` (arm64-v8a)
- `ArshiaVPN-android-unsigned` — universal and arm64-v8a release APKs with the signature removed and zipaligned

Locally (x86_64 Linux/macOS with Go from `core/go.mod`, Flutter 3.50.1, JDK 17+, Android SDK and the NDK named in
`app/android/app/build.gradle.kts`): `scripts/build-android.sh`.

### Signing

Without repository signing secrets, CI signs with its throwaway debug key and a tag does **not** publish those APKs.
Releases are signed outside CI from the unsigned artifact:

```bash
apksigner sign --ks arshiavpn-release.jks --ks-key-alias arshiavpn \
  --out ArshiaVPN-2.3.0-arm64-v8a.apk ArshiaVPN-2.3.0-arm64-v8a-unsigned.apk
apksigner verify --verbose --print-certs ArshiaVPN-2.3.0-arm64-v8a.apk
```

Alternatively add `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` (and optionally `ANDROID_KEY_ALIAS`) as
repository secrets, or `app/android/key.properties` locally. Never commit a keystore or its password.

### Tests

```bash
cd core && go vet ./... && go test ./...          # CI also: go test -race, staticcheck
cd app && flutter analyze && flutter test
ARSHIA_SHOTS=1 flutter test test/screenshots_test.dart --update-goldens   # docs/screenshots/v2
```

### Security notes

- Your Firefox Account password goes only to Mozilla's account servers at sign-in; afterwards the core keeps OAuth
  tokens in the app's private storage.
- Traffic to Mozilla's proxies is encrypted (TLS 1.3 / QUIC). Mozilla, as the proxy operator, can see which sites
  you connect to (not HTTPS contents) — the same trust model as Firefox's built-in VPN.
- Connected is shown only when the engine is running **and** a connection test through it passed. The Security
  Center marks what Android or the engine does not report as *Unavailable* instead of guessing.
- The upstream shared relay list is disabled. A relay or upstream proxy you configure yourself sees your traffic
  metadata.
- The WARP backup (on by default) involves Cloudflare only when Mozilla is not reachable directly; see "How the
  WARP backup works". Turn it off in Settings if you never want Cloudflare in the path.
- History, statistics and per-app usage stay on the phone. Updates are only offered (from this repository's releases), never
  installed silently.

### Android limitations

- **Kill switch:** apps cannot turn it on. Use Android Settings → Network → VPN → ⚙ ArshiaVPN → *Always-on VPN* +
  *Block connections without VPN*. The Security Center reads whether it is on (Android 10+).
- **Auto-connect:** Android 12+ restricts starting services from the background. When Android refuses, ArshiaVPN shows
  a notification that opens the app to connect. The VPN permission must have been granted once in the app.
- **Wi-Fi name** (trusted networks) needs the location permission and location turned on; without it, every Wi-Fi
  counts as untrusted.
- **City:** you pick a country (location); the engine chooses the city/server inside it from Mozilla's list and what
  works. The app shows the city actually in use.
- Real VPN traffic, kill switch and automation were verified on CI by build and unit/widget tests only — see
  [docs/TESTING.md](docs/TESTING.md) for what still needs a real device.

### License and attribution

GNU General Public License v3 ([LICENSE](LICENSE)). Based on
[armanlife/arman-vpn-client](https://github.com/armanlife/arman-vpn-client) (GPLv3). Bundled:
[hev-socks5-tunnel](https://github.com/heiher/hev-socks5-tunnel) (MIT), lwIP (BSD), libyaml (MIT), flag-icons (MIT),
Inter and Vazirmatn fonts (SIL OFL 1.1), and the WARP backup's engine
[Aether](https://github.com/CluvexStudio/Aether) (GNU AGPLv3) as a separate program (`libaether.so`), built by
[arman-org/Aether](https://github.com/arman-org/Aether) release `arman-v2.4.0-1` (source there). See [NOTICE](NOTICE).

### Disclaimer

Unofficial software, without warranty. Not affiliated with or endorsed by Mozilla or Cloudflare. "Firefox" and
"Mozilla" are trademarks of the Mozilla Foundation; "Cloudflare" and "WARP" are trademarks of Cloudflare, Inc. You are responsible for following Mozilla's terms and the laws where you live.

---

<div dir="rtl">

## فارسی

### این برنامه چیست؟

ArshiaVPN یک برنامه اندرویدی (اندروید ۸ به بالا، بسته `com.arshia.vpn`) است که ترافیک گوشی را از شبکه پروکسی
موزیلا عبور می‌دهد؛ همان شبکه‌ای که VPN داخلی فایرفاکس استفاده می‌کند. **فقط یک موتور دارد: موتور موزیلا/فایرفاکس**
(حساب فایرفاکس ← مجوز Guardian ← پروکسی‌های TLS / HTTP/2 / HTTP/3 MASQUE موزیلا). هیچ پروتکل دیگری مثل VLESS،
VMess، Reality یا sing-box ندارد و هیچ سرور یا پنل مدیریتی از طرف ما در کار نیست. فقط به‌عنوان پشتیبان اختیاری،
وقتی موزیلا در اینترنت شما مسدود باشد، از Cloudflare WARP برای رسیدن به موزیلا استفاده می‌شود.

این برنامه فورکی از [armanlife/arman-vpn-client](https://github.com/armanlife/arman-vpn-client) با مجوز GPLv3 است.

**درباره «Fenix».** Fenix نام رمز فایرفاکس اندروید است. ArshiaVPN نه فایرفاکس است، نه Fenix و نه برنامه پولی
Mozilla VPN. کدی از فایرفاکس ندارد؛ هسته Go آن مثل یک کلاینت فایرفاکس وارد حساب می‌شود و از همان سرویس پروکسی
VPN داخلی فایرفاکس استفاده می‌کند. هر جا در برنامه «شبکه Mozilla VPN (Fenix)» آمده، منظور همین موتور است.

### تازه‌های نسخه ۲.۱

- **اتصال پشتیبان (Cloudflare WARP)** از نسخه ۱.۰.۲۱ آرمان VPN: اگر سرورهای موزیلا مستقیم جواب ندهند، هسته WARP
  کلودفلر (موتور [Aether](https://github.com/CluvexStudio/Aether)) را روشن می‌کند و از راه آن به موزیلا وصل می‌شود.
  موتور و خروجی همچنان موزیلاست و سایت‌ها آدرس موزیلا را می‌بینند. تنظیمات ← «اتصال پشتیبان (Cloudflare WARP)»؛ مثل
  نسخه اصلی به‌طور پیش‌فرض روشن است. حالت «فقط WARP» وجود ندارد.
- خانه و مرکز امنیت نشان می‌دهند کدام موتور فعال است: «موزیلا · مستقیم» یا «موزیلا · از راه پشتیبان WARP»؛ آمار و
  تاریخچه هم آن را ثبت می‌کنند. وقتی تونل WARP قطع است، «متصل» نمایش داده نمی‌شود.
- اصلاحات نسخه ۱.۰.۲۱ و رفع اشکال‌ها (جزئیات در [CHANGELOG.md](CHANGELOG.md)).
- **روی نسخه ۲.۰ مستقیم نصب می‌شود** (همان کلید امضا).

درباره حریم خصوصی: در اولین استفاده یک شناسه رایگان WARP از کلودفلر گرفته می‌شود. از راه WARP، کلودفلر فقط
ترافیک رمزگذاری‌شده شما به موزیلا را می‌بیند، نه سایت‌هایی که باز می‌کنید. با قطع اتصال یا عوض شدن شبکه، WARP خاموش
می‌شود. اگر نمی‌خواهید کلودفلر در مسیر باشد، این گزینه را در تنظیمات خاموش کنید.

### امکانات نسخه ۲

- **خانه:** دکمه اتصال مداری، وضعیت واقعی («متصل» فقط بعد از موفقیت تست اتصال موتور)، زمان‌سنج، سرعت دانلود و
  آپلود، IP عمومی و علاقه‌مندی‌ها
- **سرورها:** فهرست و نقشه جهان، شهرهای هر کشور، تست تاخیر واقعی، انتخاب هوشمند بر اساس تاخیر و سابقه موفقیت
  همین گوشی (موزیلا بار سرورها را منتشر نمی‌کند)
- **مرکز امنیت:** تونل رمزگذاری‌شده، کیل‌سوییچ، DNS داخل تونل، جلوگیری از نشت IPv6، IP و موقعیت خروجی؛ هر مورد با
  وضعیت «تایید شده»، «تنظیم شده»، «نامشخص» یا «خاموش»؛ هیچ چیزی حدسی نشان داده نمی‌شود
- **آمار و تاریخچه:** حجم و سرعت از شمارنده‌های خود موتور، تاریخچه نشست‌ها فقط روی گوشی
- **مصرف هر برنامه:** حجم Wi-Fi و داده همراه هر برنامه (امروز / ۷ روز / این ماه) از شمارش خود اندروید، پس از اجازه «دسترسی به داده‌های استفاده»؛ کل دستگاه است و اندروید سهم VPN را جدا نمی‌کند
- **خودکارسازی:** اتصال روی Wi-Fi ناامن یا داده همراه، فهرست Wi-Fi مطمئن، اتصال مجدد با فاصله افزایشی
- **تونل‌زنی تفکیکی:** همه برنامه‌ها، فقط برنامه‌های انتخابی یا همه به جز برنامه‌های انتخابی
- ناوبری پنج‌بخشی، فارسی (راست‌به‌چپ) و انگلیسی

### پیش‌نیاز: حساب رایگان فایرفاکس

یک حساب رایگان فایرفاکس لازم است (<https://accounts.firefox.com>). موزیلا برای هر حساب سهمیه ماهانه داده می‌دهد.

### نصب

۱. **از نسخه ۲.۰:** نسخه ۲.۱ مستقیم روی آن نصب می‌شود و حساب‌ها و تنظیمات می‌مانند. **از نسخه ۱:** اول نسخه ۱ را
حذف کنید؛ نسخه ۲ با کلید امضای جدید امضا شده و اندروید آن را روی نسخه ۱ نصب نمی‌کند.
۲. از [صفحه Releases](https://github.com/arshia8058/ArshiaVPN/releases/latest) فایل
`ArshiaVPN-2.3.0-arm64-v8a.apk` (بیشتر گوشی‌ها) یا `ArshiaVPN-2.3.0-universal.apk` (همه گوشی‌ها) را دانلود کنید.
۳. فایل را باز کنید و اجازه نصب از منبع ناشناس را بدهید.
۴. برنامه را باز کنید ← با حساب فایرفاکس وارد شوید ← دکمه بزرگ را بزنید ← درخواست VPN اندروید را تایید کنید.

### ساخت و امضا

GitHub Actions با هر push تست‌ها را اجرا می‌کند و APKها را می‌سازد؛ آرتیفکت `ArshiaVPN-android-unsigned` شامل
APKهای بدون امضا و zipalign‌شده است که بیرون از CI با `apksigner` و کلید انتشار امضا می‌شوند. کلید و رمز آن هرگز
نباید وارد مخزن شوند.

### نکات امنیتی

- رمز حساب فایرفاکس فقط هنگام ورود به سرورهای حساب موزیلا فرستاده می‌شود.
- ترافیک تا سرورهای موزیلا رمزگذاری می‌شود؛ موزیلا به‌عنوان اپراتور می‌بیند به چه سایت‌هایی وصل می‌شوید (نه محتوای
HTTPS را).
- «متصل» فقط وقتی نمایش داده می‌شود که موتور روشن باشد و تست اتصال از داخل آن موفق شده باشد.
- تاریخچه و آمار فقط روی گوشی می‌ماند.

### محدودیت‌های اندروید

- **کیل‌سوییچ** را برنامه نمی‌تواند روشن کند: تنظیمات اندروید ← شبکه ← VPN ← چرخ‌دنده کنار ArshiaVPN ←
«Always-on VPN» و «Block connections without VPN».
- **اتصال خودکار** در اندروید ۱۲ به بالا از پس‌زمینه محدود است؛ اگر اندروید اجازه ندهد، یک اعلان برای باز کردن برنامه
و اتصال نمایش داده می‌شود.
- **نام Wi-Fi** فقط با اجازه موقعیت مکانی خوانده می‌شود.
- **شهر:** شما کشور را انتخاب می‌کنید و موتور شهر و سرور داخل آن را انتخاب می‌کند.

### مجوز و منبع

نرم‌افزار آزاد تحت **GNU GPL v3**، بر پایه [arman-vpn-client](https://github.com/armanlife/arman-vpn-client) از
armanlife و [hev-socks5-tunnel](https://github.com/heiher/hev-socks5-tunnel) (MIT). موتور پشتیبان WARP برنامه
جداگانه [Aether](https://github.com/CluvexStudio/Aether) با مجوز GNU AGPLv3 است (کد منبع نسخه همراه برنامه:
[arman-org/Aether](https://github.com/arman-org/Aether)، نسخه `arman-v2.4.0-1`). جزئیات در [NOTICE](NOTICE).

### سلب مسئولیت

این نرم‌افزار غیررسمی است، بدون ضمانت ارائه می‌شود و وابسته به Mozilla یا Cloudflare نیست. رعایت شرایط استفاده موزیلا و قوانین
محل زندگی بر عهده خودتان است.

</div>
