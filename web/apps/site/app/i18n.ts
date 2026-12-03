import { useLocation } from "react-router";
import type { PageKey } from "./pages";

export type Lang = "en" | "tr";

export function langFromPath(pathname: string): Lang {
  return pathname === "/tr" || pathname.startsWith("/tr/") ? "tr" : "en";
}

/** Path of a page in a language. */
export function localePath(path: string, lang: Lang): string {
  if (lang === "en") return path;
  return path === "/" ? "/tr" : `/tr${path}`;
}

/** Path of the current page in the other language. */
export function switchLanguagePath(pathname: string, to: Lang): string {
  const base = langFromPath(pathname) === "tr" ? pathname.replace(/^\/tr/, "") || "/" : pathname;
  return localePath(base, to);
}

const en = {
  meta: {
    siteName: "SpaceLink",
    tagline: "A second screen for your Windows PC",
    pages: {
      home: { title: "SpaceLink — Use your phone or tablet as a second screen for Windows", description: "Stream your Windows desktop to an Android device or a browser: mirror it, extend it or make the device your only screen, with touch, pen and keyboard. Free, encrypted, no account." },
      features: { title: "Features — SpaceLink", description: "Mirror, extend or second screen only, a virtual monitor per device, touch, pen and keyboard, PIN and QR pairing, TLS, a browser client and phone-to-phone control." },
      how: { title: "How it works — SpaceLink", description: "Install SpaceLink Host on Windows, open the app or a browser on your device, pair with a PIN or QR code and choose a display mode." },
      about: { title: "About — SpaceLink", description: "Why SpaceLink exists and how it is built: a .NET host, a Flutter client and an open protocol." },
      faq: { title: "FAQ — SpaceLink", description: "Answers about requirements, security, the virtual display driver, the Windows SmartScreen warning and phone-to-phone control." },
      contact: { title: "Contact — SpaceLink", description: "Questions, bug reports or feedback — we read every message." },
      privacy: { title: "Privacy policy — SpaceLink", description: "SpaceLink sends your screen only to devices you paired, encrypted. What this website stores, and why." },
      terms: { title: "Terms of service — SpaceLink", description: "The rules for using SpaceLink and this website." },
    } satisfies Record<PageKey, { title: string; description: string }>,
  },
  nav: { home: "Home", features: "Features", how: "How it works", about: "About", faq: "FAQ", contact: "Contact", privacy: "Privacy", terms: "Terms", download: "Download", menu: "Menu", close: "Close menu", skip: "Skip to content" },
  theme: { system: "Theme: system", light: "Theme: light", dark: "Theme: dark" },
  hero: {
    eyebrow: "Windows · Android · Browser",
    title: "Your phone or tablet, as a second screen.",
    body: "SpaceLink streams your Windows desktop to an Android device or a browser over Wi-Fi or USB. Mirror it, extend it, or make the device your only screen — and use it with touch, pen and keyboard. An Android phone can also share its own screen with another device.",
    primary: "Download",
    secondary: "See how it works",
    status: "Connected",
    statusDetail: "1080p · 30 fps · 18 ms",
  },
  highlights: [
    { title: "Encrypted and paired", body: "TLS on every connection, PIN or QR pairing, and the host's certificate pinned on your device." },
    { title: "Hardware video", body: "H.264 from the GPU's encoder; bitrate adapts when Wi-Fi gets slow, and dropped links reconnect by themselves." },
    { title: "A real extra monitor", body: "Extend mode gives each device a virtual monitor of its own that takes its shape and turns with it." },
  ],
  features: {
    title: "Everything a second screen needs",
    intro: "Each feature below works today and was tried on real devices.",
    items: [
      { title: "Duplicate, Extend, Second screen only", body: "The same three modes as Windows' Win+P menu, chosen on the host and applied to every connected device." },
      { title: "A monitor per device", body: "In Extend mode each device gets its own virtual monitor at its own resolution, side by side, and it follows rotation." },
      { title: "Touch, pen and keyboard", body: "Direct touch or trackpad mode, pen with pressure, a hardware keyboard or an on-screen key bar with Ctrl, Alt, Win and arrows." },
      { title: "Pairing you control", body: "Pair once with the PIN or QR code shown on the PC, or approve on the PC. By default the host asks again for every connection." },
      { title: "Fast, adaptive video", body: "Hardware H.264 (Intel, NVIDIA, AMD), about 55 ms from screen to screen on a local link, lower bitrate instead of stalls on weak Wi-Fi." },
      { title: "Works in a browser", body: "No install on the viewing device: open https://your-pc:47800 in Chrome or Edge, accept the certificate once, pair." },
      { title: "Phone to phone", body: "An Android phone can share its own screen; another phone, a tablet, a browser or a PC views it and controls it by touch." },
      { title: "USB when Wi-Fi is weak", body: "USB tethering or adb port forwarding give a stable, low-latency link with a cable." },
      { title: "Turkish and English", body: "Both apps follow the system language and can switch at runtime. Screenshots of the PC save straight to the device." },
    ],
  },
  how: {
    title: "Ready in a few minutes",
    intro: "Everything stays on your network: the PC streams straight to the devices you paired.",
    steps: [
      { title: "Install SpaceLink Host on Windows", body: "Run the setup; no administrator rights are needed. Allow it through Windows Firewall on private networks when asked." },
      { title: "Open SpaceLink on the device", body: "Install the Android app, or open the address SpaceLink Host shows in a browser (see below). The PC shows up in the list by itself." },
      { title: "Pair and pick a mode", body: "Type the PIN or scan the QR code from the PC, then choose Duplicate, Extend or Second screen only on the host." },
    ],
    noteTitle: "Good to know",
    note: "Extend and Second screen only use the open-source Virtual Display Driver, installed from the host with one Windows prompt. Duplicate works without it.",
    browser: {
      title: "Use it in a browser",
      intro: "No app on the viewing device: SpaceLink Host serves the client itself. Chrome or Edge on a phone, tablet or another PC.",
      steps: [
        { title: "Find the address", body: "In SpaceLink Host, open Connections. \"Connect from a Browser\" shows the address, for example https://192.168.1.20:47800, and a QR code." },
        { title: "Open it on the device", body: "Scan the QR code with the camera, or type the address into Chrome or Edge. The device must be on the same Wi-Fi as the PC." },
        { title: "Accept the certificate once", body: "The browser says the connection is not private, because the PC signs its own certificate. Choose Advanced, then Continue. The picture is still encrypted." },
        { title: "Pair", body: "The PC is already in the list. Tap it and type the PIN shown on the PC, or approve the request on the PC." },
      ],
      tips: [
        "https is required: browsers only decode video (WebCodecs) on secure pages.",
        "Firefox and Safari may lack the video decoder; use Chrome or Edge.",
        "Page does not open? Allow SpaceLink Host through Windows Firewall on private networks (port 47800).",
      ],
    },
  },
  limits: {
    title: "Where it runs",
    windows: { title: "Windows (host)", body: "Windows 10 version 2004 or newer, or Windows 11, 64-bit. Any GPU with a hardware H.264 encoder; a software encoder is used otherwise." },
    android: { title: "Android and browsers", body: "Android 7.0 or newer. Chrome or Edge on any device, including phones and tablets (WebCodecs). Sharing a phone's own screen needs Android 7.0 or newer too." },
    apple: { title: "iPhone, iPad and Mac", body: "Not supported. SpaceLink focuses on Windows and Android." },
  },
  faq: {
    title: "Frequently asked questions",
    items: [
      { q: "Is SpaceLink free?", a: "Yes. There are no accounts, ads or subscriptions, and the source code is on GitHub." },
      { q: "Does my screen go through a server?", a: "No. The PC sends the picture directly to the devices you paired, encrypted with TLS. This website only counts downloads (without IP addresses) and stores messages you send through the contact form." },
      { q: "Why does Windows say \"unknown publisher\"?", a: "The setup is not code-signed yet, so SmartScreen warns about it. Choose More info → Run anyway. You can compare the file's SHA-256 with the one shown next to the download button." },
      { q: "What is the virtual display driver?", a: "Extend and Second screen only need Windows to see a monitor that does not physically exist. SpaceLink installs the open-source Virtual Display Driver (MIT, signed by the SignPath Foundation) for that, with one prompt, and works without it in Duplicate mode." },
      { q: "Does it work over the internet?", a: "It is made for your local network (Wi-Fi or Ethernet) and for USB. Both devices must reach each other on TCP port 47800." },
      { q: "Can I control one phone from another?", a: "Yes. On the phone to share, open SpaceLink → Share this phone and switch on \"SpaceLink remote control\" in Accessibility settings. The other device pairs with the phone's PIN or QR code like with a PC." },
      { q: "How good is the picture?", a: "Up to the PC's native resolution, typically 1080p at 30 fps on 5 GHz Wi-Fi. On a slow 2.4 GHz network the host lowers the bitrate instead of freezing; a USB cable helps most." },
      { q: "Does it work on iPhone or Mac?", a: "No. SpaceLink supports Windows PCs as hosts and Android devices and browsers as screens." },
    ],
  },
  download: {
    title: "Download SpaceLink",
    body: "Free. Install SpaceLink Host on your PC and the app on your Android device — or use a browser instead of the app.",
    platforms: {
      windows: { name: "SpaceLink Host for Windows", requirement: "Windows 10 (2004) or 11 · 64-bit · setup", button: "Download for Windows", note: "If SmartScreen warns about an unknown publisher: More info → Run anyway." },
      android: { name: "SpaceLink for Android", requirement: "Android 7.0 or newer · APK", button: "Download for Android", note: "When Android asks, allow your browser to install apps." },
    },
    version: "Version {version} · build {build}",
    size: "{size} MB",
    sha: "SHA-256",
    loading: "Checking the latest version…",
    unavailable: "Not published yet.",
    paused: "Downloads are paused for a moment. Please try again later.",
    error: "Couldn't load release information. Please try again later.",
    notes: "What's new",
  },
  maintenance: "SpaceLink's website is under maintenance. Downloads may be unavailable for a while.",
  about: {
    title: "About SpaceLink",
    paragraphs: [
      "SpaceLink started with a simple wish: use the tablet on the desk as a second monitor for a Windows laptop, without ads, accounts or a cloud in between.",
      "It is three parts that speak one open protocol: SpaceLink Host on Windows (.NET 10, WPF, Desktop Duplication and Media Foundation), a Flutter app for Android, Windows and the web, and an Android host that shares a phone's own screen. The protocol, its tests and every design decision are documented in the repository.",
      "The picture never leaves your network. This website exists to download the apps and to reach us.",
    ],
    values: [
      { title: "No account, no cloud", body: "Devices pair with each other directly. Nothing is uploaded." },
      { title: "Secure by default", body: "TLS everywhere, PIN or QR pairing, certificate pinning, and approval for every connection unless you turn it off." },
      { title: "Open source", body: "Code, protocol and documentation are public on GitHub." },
    ],
  },
  contact: {
    title: "Contact",
    intro: "Bug reports, feature ideas or questions — we read every message.",
    name: "Name",
    email: "Email",
    subject: "Subject",
    message: "Message",
    send: "Send message",
    sent: "Thanks! Your message has been sent. We usually reply within two working days.",
    errors: { name: "Enter your name.", email: "Enter a valid email address.", subject: "Enter a subject.", message: "Write at least 10 characters.", rateLimited: "Too many messages. Please try again in a few minutes.", network: "Could not reach the server. Check your connection and try again.", generic: "Something went wrong. Please try again." },
    direct: "Or email us at",
  },
  footer: { rights: "All rights reserved.", madeFor: "Open source on GitHub.", attribution: "Not affiliated with Microsoft or Google." },
  notFound: { title: "Page not found", body: "The page you are looking for does not exist.", back: "Back to home" },
};

type Dict = typeof en;

const tr: Dict = {
  meta: {
    siteName: "SpaceLink",
    tagline: "Windows bilgisayarın için ikinci ekran",
    pages: {
      home: { title: "SpaceLink — Telefonunu veya tabletini Windows için ikinci ekran yap", description: "Windows masaüstünü bir Android cihaza ya da tarayıcıya aktar: çoğalt, genişlet ya da cihazı tek ekran yap; dokunma, kalem ve klavyeyle kullan. Ücretsiz, şifreli, hesap gerektirmez." },
      features: { title: "Özellikler — SpaceLink", description: "Çoğalt, genişlet veya yalnızca ikinci ekran, cihaz başına sanal monitör, dokunma, kalem ve klavye, PIN ve QR ile eşleşme, TLS, tarayıcı istemcisi ve telefondan telefona kontrol." },
      how: { title: "Nasıl çalışır — SpaceLink", description: "SpaceLink Host'u Windows'a kur, cihazında uygulamayı ya da tarayıcıyı aç, PIN veya QR kodla eşleş ve ekran modunu seç." },
      about: { title: "Hakkında — SpaceLink", description: "SpaceLink neden var ve nasıl yapıldı: .NET host, Flutter istemci ve açık bir protokol." },
      faq: { title: "SSS — SpaceLink", description: "Gereksinimler, güvenlik, sanal ekran sürücüsü, Windows SmartScreen uyarısı ve telefondan telefona kontrol hakkında yanıtlar." },
      contact: { title: "İletişim — SpaceLink", description: "Sorular, hata bildirimleri veya geri bildirim — her mesajı okuyoruz." },
      privacy: { title: "Gizlilik politikası — SpaceLink", description: "SpaceLink ekranını yalnızca eşleştirdiğin cihazlara, şifreli gönderir. Bu sitenin neleri sakladığı ve nedeni." },
      terms: { title: "Kullanım koşulları — SpaceLink", description: "SpaceLink'i ve bu siteyi kullanma kuralları." },
    },
  },
  nav: { home: "Ana sayfa", features: "Özellikler", how: "Nasıl çalışır", about: "Hakkında", faq: "SSS", contact: "İletişim", privacy: "Gizlilik", terms: "Koşullar", download: "İndir", menu: "Menü", close: "Menüyü kapat", skip: "İçeriğe geç" },
  theme: { system: "Tema: sistem", light: "Tema: açık", dark: "Tema: koyu" },
  hero: {
    eyebrow: "Windows · Android · Tarayıcı",
    title: "Telefonun ya da tabletin, ikinci ekranın olsun.",
    body: "SpaceLink, Windows masaüstünü Wi-Fi veya USB üzerinden bir Android cihaza ya da tarayıcıya aktarır. Çoğalt, genişlet ya da cihazı tek ekran yap; dokunma, kalem ve klavyeyle kullan. Bir Android telefon kendi ekranını başka bir cihazla da paylaşabilir.",
    primary: "İndir",
    secondary: "Nasıl çalıştığını gör",
    status: "Bağlı",
    statusDetail: "1080p · 30 fps · 18 ms",
  },
  highlights: [
    { title: "Şifreli ve eşleşmeli", body: "Her bağlantıda TLS, PIN veya QR ile eşleşme ve cihazında sabitlenen host sertifikası." },
    { title: "Donanımsal görüntü", body: "Ekran kartının kodlayıcısıyla H.264; Wi-Fi yavaşlayınca bit hızı düşer, kopan bağlantı kendiliğinden yeniden kurulur." },
    { title: "Gerçek bir ek monitör", body: "Genişlet modunda her cihaz, kendi şeklini alan ve onunla dönen kendi sanal monitörünü alır." },
  ],
  features: {
    title: "İkinci ekranın ihtiyacı olan her şey",
    intro: "Aşağıdaki her özellik bugün çalışıyor ve gerçek cihazlarda denendi.",
    items: [
      { title: "Çoğalt, Genişlet, Yalnızca ikinci ekran", body: "Windows'un Win+P menüsündeki üç mod; host'ta seçilir ve bağlı her cihaza uygulanır." },
      { title: "Cihaz başına bir monitör", body: "Genişlet modunda her cihaz kendi çözünürlüğünde, yan yana duran kendi sanal monitörünü alır; ekran dönünce o da döner." },
      { title: "Dokunma, kalem ve klavye", body: "Doğrudan dokunma ya da touchpad modu, basınca duyarlı kalem, donanım klavyesi veya Ctrl, Alt, Win ve oklu ekran tuş çubuğu." },
      { title: "Kontrol sende", body: "Bilgisayarda gösterilen PIN veya QR kodla bir kez eşleş ya da bilgisayardan onayla. Varsayılan olarak host her bağlantıda yeniden sorar." },
      { title: "Hızlı, uyumlu görüntü", body: "Donanımsal H.264 (Intel, NVIDIA, AMD), yerel bağlantıda ekrandan ekrana yaklaşık 55 ms; zayıf Wi-Fi'da donmak yerine bit hızını düşürür." },
      { title: "Tarayıcıda çalışır", body: "İzleyen cihaza kurulum gerekmez: Chrome veya Edge'de https://bilgisayarın:47800 adresini aç, sertifikayı bir kez kabul et, eşleş." },
      { title: "Telefondan telefona", body: "Bir Android telefon kendi ekranını paylaşabilir; başka bir telefon, tablet, tarayıcı veya bilgisayar onu görür ve dokunarak kontrol eder." },
      { title: "Wi-Fi zayıfsa USB", body: "USB tethering veya adb port yönlendirme, kabloyla kararlı ve düşük gecikmeli bağlantı sağlar." },
      { title: "Türkçe ve İngilizce", body: "İki uygulama da sistem dilini izler ve çalışırken değiştirilebilir. Bilgisayarın ekran görüntüleri doğrudan cihaza kaydedilir." },
    ],
  },
  how: {
    title: "Birkaç dakikada hazır",
    intro: "Her şey ağında kalır: bilgisayar görüntüyü doğrudan eşleştirdiğin cihazlara gönderir.",
    steps: [
      { title: "SpaceLink Host'u Windows'a kur", body: "Kurulumu çalıştır; yönetici izni gerekmez. Windows Güvenlik Duvarı sorduğunda özel ağlarda izin ver." },
      { title: "Cihazda SpaceLink'i aç", body: "Android uygulamasını kur ya da SpaceLink Host'un gösterdiği adresi tarayıcıda aç (aşağıda). Bilgisayar listede kendiliğinden görünür." },
      { title: "Eşleş ve modu seç", body: "Bilgisayardaki PIN'i yaz veya QR kodu tara, sonra host'ta Çoğalt, Genişlet ya da Yalnızca ikinci ekran'ı seç." },
    ],
    noteTitle: "Bilmekte fayda var",
    note: "Genişlet ve Yalnızca ikinci ekran, host'tan tek bir Windows onayıyla kurulan açık kaynaklı Virtual Display Driver'ı kullanır. Çoğalt modu onsuz çalışır.",
    browser: {
      title: "Tarayıcıdan kullan",
      intro: "İzleyen cihaza uygulama kurmana gerek yok: istemciyi SpaceLink Host'un kendisi sunar. Telefonda, tablette ya da başka bir bilgisayarda Chrome veya Edge yeterli.",
      steps: [
        { title: "Adresi bul", body: "SpaceLink Host'ta Bağlantılar'ı aç. \"Tarayıcıdan Bağlan\" kartında adres (örneğin https://192.168.1.20:47800) ve bir QR kod var." },
        { title: "Cihazda aç", body: "QR kodu kamerayla okut ya da adresi Chrome veya Edge'e yaz. Cihaz, bilgisayarla aynı Wi-Fi'da olmalı." },
        { title: "Sertifikayı bir kez kabul et", body: "Bilgisayar kendi sertifikasını imzaladığı için tarayıcı \"bağlantı gizli değil\" der. Gelişmiş'e, ardından Devam et'e bas. Görüntü yine şifreli gider." },
        { title: "Eşleş", body: "Bilgisayar listede hazır. Ona dokun ve bilgisayarda görünen PIN'i yaz ya da isteği bilgisayardan onayla." },
      ],
      tips: [
        "https şart: tarayıcılar videoyu (WebCodecs) yalnızca güvenli sayfalarda çözer.",
        "Firefox ve Safari'de video çözücü eksik olabilir; Chrome veya Edge kullan.",
        "Sayfa açılmıyor mu? Windows Güvenlik Duvarı'nda SpaceLink Host'a özel ağlarda izin ver (port 47800).",
      ],
    },
  },
  limits: {
    title: "Nerelerde çalışır",
    windows: { title: "Windows (host)", body: "Windows 10 sürüm 2004 veya üzeri ya da Windows 11, 64 bit. Donanımsal H.264 kodlayıcılı herhangi bir ekran kartı; yoksa yazılım kodlayıcı kullanılır." },
    android: { title: "Android ve tarayıcılar", body: "Android 7.0 veya üzeri. Telefon ve tabletler dahil her cihazda Chrome veya Edge (WebCodecs). Telefonun kendi ekranını paylaşmak için de Android 7.0 veya üzeri gerekir." },
    apple: { title: "iPhone, iPad ve Mac", body: "Desteklenmiyor. SpaceLink Windows ve Android'e odaklanır." },
  },
  faq: {
    title: "Sıkça sorulan sorular",
    items: [
      { q: "SpaceLink ücretsiz mi?", a: "Evet. Hesap, reklam ya da abonelik yok; kaynak kodu GitHub'da." },
      { q: "Ekranım bir sunucudan geçiyor mu?", a: "Hayır. Bilgisayar görüntüyü TLS ile şifreleyip doğrudan eşleştirdiğin cihazlara gönderir. Bu site yalnızca indirmeleri sayar (IP adresi olmadan) ve iletişim formundan gönderdiğin mesajları saklar." },
      { q: "Windows neden \"tanınmayan yayıncı\" diyor?", a: "Kurulum dosyası henüz kod imzalı değil, bu yüzden SmartScreen uyarır. Ek bilgi → Yine de çalıştır'ı seç. Dosyanın SHA-256 değerini indirme düğmesinin yanındakiyle karşılaştırabilirsin." },
      { q: "Sanal ekran sürücüsü nedir?", a: "Genişlet ve Yalnızca ikinci ekran için Windows'un fiziksel olarak olmayan bir monitörü görmesi gerekir. SpaceLink bunun için açık kaynaklı Virtual Display Driver'ı (MIT, SignPath Foundation imzalı) tek bir onayla kurar; Çoğalt modunda onsuz çalışır." },
      { q: "İnternet üzerinden çalışır mı?", a: "Yerel ağın (Wi-Fi veya Ethernet) ve USB için yapıldı. İki cihazın TCP 47800 portundan birbirine ulaşabilmesi gerekir." },
      { q: "Bir telefonu başka bir telefondan kontrol edebilir miyim?", a: "Evet. Paylaşılacak telefonda SpaceLink → Bu telefonu paylaş'ı aç ve Erişilebilirlik ayarlarında \"SpaceLink uzaktan kontrol\"ü aç. Diğer cihaz, bilgisayardaki gibi telefonun PIN'i veya QR koduyla eşleşir." },
      { q: "Görüntü kalitesi nasıl?", a: "Bilgisayarın kendi çözünürlüğüne kadar; 5 GHz Wi-Fi'da genellikle 1080p ve 30 fps. Yavaş 2.4 GHz ağda host donmak yerine bit hızını düşürür; en çok USB kablo yardımcı olur." },
      { q: "iPhone veya Mac'te çalışır mı?", a: "Hayır. SpaceLink host olarak Windows bilgisayarları, ekran olarak Android cihazları ve tarayıcıları destekler." },
    ],
  },
  download: {
    title: "SpaceLink'i indir",
    body: "Ücretsiz. Bilgisayarına SpaceLink Host'u, Android cihazına uygulamayı kur — ya da uygulama yerine tarayıcı kullan.",
    platforms: {
      windows: { name: "Windows için SpaceLink Host", requirement: "Windows 10 (2004) veya 11 · 64 bit · kurulum", button: "Windows için indir", note: "SmartScreen tanınmayan yayıncı uyarısı verirse: Ek bilgi → Yine de çalıştır." },
      android: { name: "Android için SpaceLink", requirement: "Android 7.0 veya üzeri · APK", button: "Android için indir", note: "Android sorduğunda tarayıcının uygulama yüklemesine izin ver." },
    },
    version: "Sürüm {version} · derleme {build}",
    size: "{size} MB",
    sha: "SHA-256",
    loading: "Son sürüm kontrol ediliyor…",
    unavailable: "Henüz yayımlanmadı.",
    paused: "İndirmeler kısa bir süre için durduruldu. Lütfen daha sonra tekrar dene.",
    error: "Sürüm bilgisi yüklenemedi. Lütfen daha sonra tekrar dene.",
    notes: "Yenilikler",
  },
  maintenance: "SpaceLink'in sitesi bakımda. İndirmeler bir süre kullanılamayabilir.",
  about: {
    title: "SpaceLink hakkında",
    paragraphs: [
      "SpaceLink basit bir istekle başladı: masadaki tableti, reklam, hesap ya da araya giren bir bulut olmadan Windows dizüstü bilgisayar için ikinci monitör olarak kullanmak.",
      "Tek bir açık protokolle konuşan üç parçadan oluşur: Windows'ta SpaceLink Host (.NET 10, WPF, Desktop Duplication ve Media Foundation), Android, Windows ve web için bir Flutter uygulaması ve bir telefonun kendi ekranını paylaşan Android host. Protokol, testleri ve her tasarım kararı repoda belgelenmiştir.",
      "Görüntü ağından hiç çıkmaz. Bu site uygulamaları indirmek ve bize ulaşmak için var.",
    ],
    values: [
      { title: "Hesap yok, bulut yok", body: "Cihazlar doğrudan birbirleriyle eşleşir. Hiçbir şey yüklenmez." },
      { title: "Varsayılan olarak güvenli", body: "Her yerde TLS, PIN veya QR ile eşleşme, sertifika sabitleme ve kapatmadıkça her bağlantı için onay." },
      { title: "Açık kaynak", body: "Kod, protokol ve belgeler GitHub'da herkese açık." },
    ],
  },
  contact: {
    title: "İletişim",
    intro: "Hata bildirimleri, özellik fikirleri veya sorular — her mesajı okuyoruz.",
    name: "Ad",
    email: "E-posta",
    subject: "Konu",
    message: "Mesaj",
    send: "Mesajı gönder",
    sent: "Teşekkürler! Mesajın gönderildi. Genellikle iki iş günü içinde yanıtlıyoruz.",
    errors: { name: "Adını gir.", email: "Geçerli bir e-posta adresi gir.", subject: "Bir konu gir.", message: "En az 10 karakter yaz.", rateLimited: "Çok fazla mesaj gönderildi. Birkaç dakika sonra tekrar dene.", network: "Sunucuya ulaşılamadı. Bağlantını kontrol edip tekrar dene.", generic: "Bir şeyler ters gitti. Lütfen tekrar dene." },
    direct: "Ya da e-posta gönder:",
  },
  footer: { rights: "Tüm hakları saklıdır.", madeFor: "Açık kaynak, GitHub'da.", attribution: "Microsoft veya Google ile bağlantılı değildir." },
  notFound: { title: "Sayfa bulunamadı", body: "Aradığın sayfa mevcut değil.", back: "Ana sayfaya dön" },
};

export const dictionaries: Record<Lang, Dict> = { en, tr };

export function useI18n() {
  const { pathname } = useLocation();
  const lang = langFromPath(pathname);
  return { lang, t: dictionaries[lang], path: (p: string) => localePath(p, lang) };
}

export function format(template: string, values: Record<string, string | number>): string {
  return template.replace(/\{(\w+)\}/g, (_, k: string) => String(values[k] ?? ""));
}
