<p align="center">
  <img src="docs/images/logo.png" width="128" alt="ArshiaVPN logo">
</p>

<h1 align="center">ArshiaVPN 2.0</h1>

<p align="center">
  Android VPN client for Mozilla's VPN network — sign in with a free Firefox Account, no server of your own.<br>
  <a href="https://github.com/arshia8058/ArshiaVPN/releases/latest"><b>Download the latest APK</b></a>
  · <a href="#فارسی">فارسی</a>
</p>

<p align="center">
  <img src="docs/screenshots/v2/home_connected_en_large.png" width="250" alt="Home">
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
talks only to Mozilla's services and the proxies Mozilla runs.

It is a fork of [armanlife/arman-vpn-client](https://github.com/armanlife/arman-vpn-client) (GPLv3) with an
Android-only focus, a new name and a redesigned interface.

**About "Fenix".** Fenix is Mozilla's codename for Firefox for Android. ArshiaVPN is *not* Firefox, *not* Fenix and
*not* the paid Mozilla VPN app (WireGuard). It contains no Firefox code; its Go core signs in to Firefox Accounts as a
Firefox client and uses the same proxy service that Firefox's built-in VPN uses. Where the app says "Mozilla VPN
network (Fenix)" it means that engine.

### What's new in 2.0

| Area | What you get |
|---|---|
| Home | Orbit connect button, real status (Connected only after the engine's connection test passes), timer, live download/upload speed, public IP, favorites |
| Servers | List and dotted world map, cities per country, real delay tests ("Test ping"), favorites, Smart select (delay + this phone's own success history; Mozilla publishes no server load) |
| Security Center | Encrypted tunnel, kill switch (Always-on + Block connections without VPN, read from Android), DNS through the tunnel, IPv6 leak protection, public IP and exit location — each marked Verified, Configured, Unavailable or Off; never guessed |
| Statistics | Session and total traffic from the engine's counters, speed chart, connection-test history |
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

1. **Uninstall ArshiaVPN 1.x first.** 2.0 is signed with a new release key, so Android refuses to install it over
   1.x ("App not installed" / "package conflicts"). You will sign in again after installing.
2. Download from [Releases](https://github.com/arshia8058/ArshiaVPN/releases/latest):
   `ArshiaVPN-2.0.0-arm64-v8a.apk` (most phones from the last ~8 years) or `ArshiaVPN-2.0.0-universal.apk`
   (any phone). `ArshiaVPN-2.0.0-debug.apk` (arm64-v8a, debuggable, debug key) is for testing only.
3. Open it and allow "Install unknown apps" for your browser / file manager when asked.
4. Open ArshiaVPN → sign in with your Firefox Account → tap the big button → accept Android's VPN request (and the
   notification permission on Android 13+).

Check the signature (optional): `apksigner verify --print-certs ArshiaVPN-2.0.0-arm64-v8a.apk` must show the
certificate SHA-256 given in the release notes.

### Build

CI does it: every push to `main` runs `go vet`/`go test` and `flutter analyze`/`flutter test`, then builds the APKs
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
  --out ArshiaVPN-2.0.0-arm64-v8a.apk ArshiaVPN-2.0.0-arm64-v8a-unsigned.apk
apksigner verify --verbose --print-certs ArshiaVPN-2.0.0-arm64-v8a.apk
```

Alternatively add `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` (and optionally `ANDROID_KEY_ALIAS`) as
repository secrets, or `app/android/key.properties` locally. Never commit a keystore or its password.

### Tests

```bash
cd core && go vet ./... && go test ./...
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
- History and statistics stay on the phone. Updates are only offered (from this repository's releases), never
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
Inter and Vazirmatn fonts (SIL OFL 1.1).

### Disclaimer

Unofficial software, without warranty. Not affiliated with or endorsed by Mozilla. "Firefox" and "Mozilla" are
trademarks of the Mozilla Foundation. You are responsible for following Mozilla's terms and the laws where you live.

---

<div dir="rtl">

## فارسی

### این برنامه چیست؟

ArshiaVPN یک برنامه اندرویدی (اندروید ۸ به بالا، بسته `com.arshia.vpn`) است که ترافیک گوشی را از شبکه پروکسی
موزیلا عبور می‌دهد؛ همان شبکه‌ای که VPN داخلی فایرفاکس استفاده می‌کند. **فقط یک موتور دارد: موتور موزیلا/فایرفاکس**
(حساب فایرفاکس ← مجوز Guardian ← پروکسی‌های TLS / HTTP/2 / HTTP/3 MASQUE موزیلا). هیچ پروتکل دیگری مثل VLESS،
VMess، Reality یا sing-box ندارد و هیچ سرور یا پنل مدیریتی از طرف ما در کار نیست.

این برنامه فورکی از [armanlife/arman-vpn-client](https://github.com/armanlife/arman-vpn-client) با مجوز GPLv3 است.

**درباره «Fenix».** Fenix نام رمز فایرفاکس اندروید است. ArshiaVPN نه فایرفاکس است، نه Fenix و نه برنامه پولی
Mozilla VPN. کدی از فایرفاکس ندارد؛ هسته Go آن مثل یک کلاینت فایرفاکس وارد حساب می‌شود و از همان سرویس پروکسی
VPN داخلی فایرفاکس استفاده می‌کند. هر جا در برنامه «شبکه Mozilla VPN (Fenix)» آمده، منظور همین موتور است.

### امکانات نسخه ۲

- **خانه:** دکمه اتصال مداری، وضعیت واقعی («متصل» فقط بعد از موفقیت تست اتصال موتور)، زمان‌سنج، سرعت دانلود و
  آپلود، IP عمومی و علاقه‌مندی‌ها
- **سرورها:** فهرست و نقشه جهان، شهرهای هر کشور، تست تاخیر واقعی، انتخاب هوشمند بر اساس تاخیر و سابقه موفقیت
  همین گوشی (موزیلا بار سرورها را منتشر نمی‌کند)
- **مرکز امنیت:** تونل رمزگذاری‌شده، کیل‌سوییچ، DNS داخل تونل، جلوگیری از نشت IPv6، IP و موقعیت خروجی؛ هر مورد با
  وضعیت «تایید شده»، «تنظیم شده»، «نامشخص» یا «خاموش»؛ هیچ چیزی حدسی نشان داده نمی‌شود
- **آمار و تاریخچه:** حجم و سرعت از شمارنده‌های خود موتور، تاریخچه نشست‌ها فقط روی گوشی
- **خودکارسازی:** اتصال روی Wi-Fi ناامن یا داده همراه، فهرست Wi-Fi مطمئن، اتصال مجدد با فاصله افزایشی
- **تونل‌زنی تفکیکی:** همه برنامه‌ها، فقط برنامه‌های انتخابی یا همه به جز برنامه‌های انتخابی
- ناوبری پنج‌بخشی، فارسی (راست‌به‌چپ) و انگلیسی

### پیش‌نیاز: حساب رایگان فایرفاکس

یک حساب رایگان فایرفاکس لازم است (<https://accounts.firefox.com>). موزیلا برای هر حساب سهمیه ماهانه داده می‌دهد.

### نصب

۱. **اول نسخه ۱ را حذف کنید.** نسخه ۲ با کلید امضای جدید امضا شده و اندروید آن را روی نسخه ۱ نصب نمی‌کند. بعد از
نصب دوباره وارد حساب شوید.
۲. از [صفحه Releases](https://github.com/arshia8058/ArshiaVPN/releases/latest) فایل
`ArshiaVPN-2.0.0-arm64-v8a.apk` (بیشتر گوشی‌ها) یا `ArshiaVPN-2.0.0-universal.apk` (همه گوشی‌ها) را دانلود کنید.
فایل debug (فقط arm64-v8a) برای آزمایش است.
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
armanlife و [hev-socks5-tunnel](https://github.com/heiher/hev-socks5-tunnel) (MIT).

### سلب مسئولیت

این نرم‌افزار غیررسمی است، بدون ضمانت ارائه می‌شود و وابسته به Mozilla نیست. رعایت شرایط استفاده موزیلا و قوانین
محل زندگی بر عهده خودتان است.

</div>
