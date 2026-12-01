<p align="center">
  <img src="docs/images/logo.png" width="128" alt="ArshiaVPN logo">
</p>

<h1 align="center">ArshiaVPN</h1>

<p align="center">
  Android VPN client for Mozilla's VPN network — sign in with a free Firefox Account, no server of your own.<br>
  <a href="https://github.com/arshia8058/ArshiaVPN/releases/latest"><b>Download the latest APK</b></a>
  · <a href="#فارسی">فارسی</a>
</p>

<p align="center">
  <img src="docs/screenshots/arshiavpn-home.png" width="780" alt="ArshiaVPN home: disconnected, connecting, connected">
</p>

> **Unofficial.** ArshiaVPN is not affiliated with, endorsed by, or supported by Mozilla.
> Using Mozilla's service may be subject to [Mozilla's terms](https://www.mozilla.org/about/legal/terms/).

---

## English

### What it is

ArshiaVPN is an Android app (Android 8.0+, `com.arshia.vpn`) that turns your phone's traffic into a VPN connection to
Mozilla's proxy network — the same network Firefox's built-in VPN uses. It is a fork of
[armanlife/arman-vpn-client](https://github.com/armanlife/arman-vpn-client) (GPLv3) with an Android-only focus,
a new name and a redesigned interface. The VPN engine is the upstream Go core, unchanged in how it connects.

### How it works

1. **Sign in** with a Firefox Account inside the app (Settings → Accounts). The core performs the Firefox Accounts
   OAuth flow and keeps the refresh token in the app's private storage.
2. The core asks Mozilla's VPN service (Guardian, `vpn.mozilla.org`) for **short-lived proxy passes**.
3. Android's `VpnService` hands all (or the selected) apps' traffic to `hev-socks5-tunnel`, which feeds it into the
   core's local SOCKS proxy.
4. The core carries it to Mozilla's proxy servers over **TLS (HTTP/1.1, HTTP/2)** or **QUIC / HTTP/3 (MASQUE)**,
   resolving names with **DNS over HTTPS**.
5. The app shows **Connected** only after the core confirms the running proxy with a passing connection test.

Features: server list with real delay tests and details, "Recommended" and "Fastest" automatic choice, per-app split
tunnelling (all apps / selected apps / proxy only), DoH, IPv4/IPv6 preference, MTU, TLS ClientHello fragmentation,
optional user-run API relay and upstream SOCKS proxy, data-usage view, connection timer, public IP, local connection
history, Quick Settings tile and home-screen widget, English and Persian (plus the upstream languages).

### Requirement: a Firefox Account

You need a free Firefox Account (create one at <https://accounts.firefox.com>). Mozilla grants a monthly data
allowance per account; the app shows how much is used. Nothing else — no server, subscription or config file.

### Install

1. Download `ArshiaVPN.apk` (universal) or `ArshiaVPN-<version>-arm64-v8a.apk` (most modern phones) from
   [Releases](https://github.com/arshia8058/ArshiaVPN/releases/latest).
2. Open it on the phone and allow "Install unknown apps" for your browser/file manager when asked.
3. Open ArshiaVPN → sign in with your Firefox Account → tap the big button → accept Android's VPN request
   (and the notification permission on Android 13+).

### Build

CI does it for you: every push to `main` builds APKs (workflow artifact), every `v*` tag publishes a release
(`.github/workflows/android.yml`). Locally on an x86_64 Linux/macOS machine:

```bash
# Go (version in core/go.mod), Flutter 3.50.1, JDK 17+, Android SDK (ANDROID_HOME),
# NDK version from app/android/app/build.gradle.kts
scripts/build-android.sh          # APKs end up in dist/
```

The script runs `gomobile bind -target=android -androidapi 26 -javapkg=com.arshia.vpn.core` for the core and
`flutter build apk` (Gradle builds `hev-socks5-tunnel` with the NDK).

**Signing.** Put `app/android/key.properties` (storeFile, storePassword, keyAlias, keyPassword) next to your keystore,
or add the repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` (and optionally
`ANDROID_KEY_ALIAS`) so CI signs with your release key. Without them, APKs are signed with a debug key — they install
fine, but an APK signed with a different key cannot update them in place. Never commit keystores (`.gitignore`
excludes `*.jks`, `*.keystore`, `key.properties`).

### Tests

```bash
cd core && go vet ./... && go test ./...
cd app && flutter analyze && flutter test
```

### Security notes

- Your Firefox Account password is sent only to Mozilla's account servers during sign-in; afterwards the core keeps
  OAuth tokens in the app's private storage (not readable by other apps). Android's own backup, when enabled on your
  phone, includes them so a reinstall stays signed in; logs, caches and the local API token are excluded.
- Traffic to Mozilla's proxies is encrypted (TLS 1.3 / QUIC). Mozilla, as the proxy operator, sees which sites you
  connect to (not the contents of HTTPS traffic) — the same trust model as Firefox's built-in VPN.
- The upstream project's automatic shared relay list (relays run by its maintainers) is **disabled** in ArshiaVPN.
  If you configure an API relay or upstream proxy yourself, that operator can see your traffic metadata.
- The connection history (start, end, duration, server location) is stored only on the phone; no IPs or account data.
- Updates: the app checks this repository's latest GitHub release; it never installs anything silently.
- Per-region "direct apps" lists for split tunnelling are still fetched from the upstream project's public
  `arman-org/android-direct-apps` data repository (plain JSON lists of app package names).

### License and attribution

ArshiaVPN is free software under the **GNU General Public License v3** ([LICENSE](LICENSE)).
It is based on [arman-vpn-client](https://github.com/armanlife/arman-vpn-client) by armanlife (GPLv3), imported at
commit `48228f9` (v1.0.20). Bundled components keep their own licenses: hev-socks5-tunnel (MIT), lwIP (BSD),
libyaml (MIT), flag-icons (MIT), Inter and Vazirmatn fonts (SIL OFL 1.1).

### Disclaimer

Unofficial software, provided without warranty. Not affiliated with or endorsed by Mozilla. "Firefox" and "Mozilla"
are trademarks of the Mozilla Foundation. Using Mozilla's service may be subject to Mozilla's terms; you are
responsible for complying with them and with the laws where you live.

---

<div dir="rtl">

## فارسی

### این برنامه چیست؟

ArshiaVPN یک برنامه اندرویدی (اندروید ۸ به بالا) است که ترافیک گوشی را از طریق شبکه پروکسی موزیلا — همان شبکه‌ای
که VPN داخلی فایرفاکس استفاده می‌کند — عبور می‌دهد. این برنامه فورکی از
[armanlife/arman-vpn-client](https://github.com/armanlife/arman-vpn-client) با مجوز GPLv3 است که فقط روی اندروید
تمرکز دارد، نام و ظاهر جدید دارد و موتور VPN آن (هسته Go) همان هسته اصلی است.

### چطور کار می‌کند؟

۱. داخل برنامه با **حساب فایرفاکس (Firefox Account)** وارد می‌شوید (تنظیمات ← حساب‌ها).
۲. هسته برنامه از سرویس VPN موزیلا (Guardian) **مجوزهای کوتاه‌مدت پروکسی** می‌گیرد.
۳. سرویس VPN اندروید ترافیک برنامه‌ها را به `hev-socks5-tunnel` و سپس به پروکسی محلی هسته می‌دهد.
۴. هسته ترافیک را با **TLS (HTTP/1.1 و HTTP/2)** یا **QUIC / HTTP/3** و **DNS روی HTTPS** به سرورهای موزیلا می‌برد.
۵. وضعیت «متصل» فقط وقتی نمایش داده می‌شود که هسته اتصال را با آزمایش موفق تأیید کند.

امکانات: فهرست سرورها با آزمایش تاخیر واقعی و جزئیات هر سرور، انتخاب خودکار «پیشنهادی» و «سریع‌ترین»، تونل‌زنی
تفکیکی برای برنامه‌ها، DoH، ترجیح IPv4/IPv6، MTU، تکه‌تکه کردن TLS، رله و پروکسی بالادستی اختیاری، نمایش حجم مصرفی،
زمان‌سنج اتصال، IP عمومی، تاریخچه محلی اتصال‌ها، کاشی تنظیمات سریع و ویجت، فارسی و انگلیسی.

### پیش‌نیاز: حساب رایگان فایرفاکس

فقط به یک حساب رایگان فایرفاکس نیاز دارید (ساخت از <https://accounts.firefox.com>). موزیلا برای هر حساب سهمیه
ماهانه داده می‌دهد و برنامه میزان مصرف را نشان می‌دهد. به سرور شخصی یا اشتراک نیازی نیست.

### نصب

۱. فایل `ArshiaVPN.apk` (همه گوشی‌ها) یا `ArshiaVPN-<نسخه>-arm64-v8a.apk` (بیشتر گوشی‌های جدید) را از
[صفحه Releases](https://github.com/arshia8058/ArshiaVPN/releases/latest) دانلود کنید.
۲. فایل را باز کنید و در صورت درخواست، اجازه «نصب برنامه‌های ناشناس» را بدهید.
۳. برنامه را باز کنید ← با حساب فایرفاکس وارد شوید ← دکمه بزرگ را بزنید ← درخواست VPN اندروید (و در اندروید ۱۳ به بالا
اجازه اعلان) را تأیید کنید.

### ساخت (Build)

با هر push روی شاخه `main`، GitHub Actions فایل‌های APK را می‌سازد و با هر تگ `v*` یک Release منتشر می‌کند.
برای ساخت محلی روی لینوکس/مک x86_64 دستور `scripts/build-android.sh` را اجرا کنید (Go، Flutter 3.50.1، JDK 17،
Android SDK و NDK لازم است). برای امضا با کلید خودتان فایل `app/android/key.properties` یا Secretهای
`ANDROID_KEYSTORE_BASE64` و `ANDROID_KEYSTORE_PASSWORD` را تنظیم کنید؛ در غیر این صورت APK با کلید debug امضا می‌شود.
هرگز keystore را در مخزن commit نکنید.

### نکات امنیتی

- رمز حساب فایرفاکس فقط هنگام ورود به سرورهای حساب موزیلا فرستاده می‌شود؛ پس از آن توکن‌ها در حافظه خصوصی برنامه
نگهداری می‌شوند.
- ترافیک تا سرورهای موزیلا رمزگذاری می‌شود. موزیلا به‌عنوان اپراتور پروکسی می‌بیند به چه سایت‌هایی وصل می‌شوید
(نه محتوای ترافیک HTTPS را).
- فهرست رله‌های اشتراکی خودکار پروژه اصلی در ArshiaVPN **غیرفعال** است. اگر خودتان رله یا پروکسی بالادستی تنظیم
کنید، اپراتور آن متادیتای ترافیک شما را می‌بیند.
- تاریخچه اتصال فقط روی گوشی ذخیره می‌شود و شامل IP یا اطلاعات حساب نیست.

### مجوز و منبع

ArshiaVPN نرم‌افزار آزاد تحت **GNU GPL v3** است و بر پایه
[arman-vpn-client](https://github.com/armanlife/arman-vpn-client) از armanlife ساخته شده است.

### سلب مسئولیت

این نرم‌افزار غیررسمی است، بدون هیچ ضمانتی ارائه می‌شود و وابسته به Mozilla نیست و از سوی آن تأیید نشده است.
استفاده از سرویس موزیلا ممکن است تابع شرایط استفاده Mozilla باشد و رعایت آن و قوانین محل زندگی‌تان بر عهده خودتان است.

</div>
