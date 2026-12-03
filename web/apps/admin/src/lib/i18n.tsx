import { createContext, useContext, useState, type ReactNode } from "react";

const en = {
  appName: "SpaceLink Admin",
  common: { save: "Save", cancel: "Cancel", delete: "Delete", edit: "Edit", create: "Create", retry: "Try again", loading: "Loading…", search: "Search", all: "All", yes: "Yes", no: "No", close: "Close", saved: "Saved", deleted: "Deleted", confirm: "Are you sure?", previous: "Previous", next: "Next", pageOf: "Page {page} of {pages}", total: "{count} total", actions: "Actions", empty: "Nothing here yet.", noMatch: "No results match your filters." },
  nav: { dashboard: "Dashboard", users: "Accounts", admins: "Administrators", roles: "Roles & permissions", settings: "System settings", versions: "Releases", announcements: "Announcements", audit: "Audit log", messages: "Messages", signOut: "Sign out", language: "Türkçe" },
  theme: { system: "Theme: system", light: "Theme: light", dark: "Theme: dark" },
  login: { title: "Sign in to admin", subtitle: "Only accounts with an administrator role can continue.", email: "Email", password: "Password", submit: "Sign in", invalid: "Email or password is incorrect.", noAccess: "This account has no administrator permissions.", disabled: "This account has been disabled.", configMissing: "Admin is not configured. Missing: {keys}", showPassword: "Show password", hidePassword: "Hide password", waking: "Waking up the server… the first sign-in can take up to a minute." },
  errors: { network: "Cannot reach the API. Check that it is running.", forbidden: "You don't have permission for this action.", generic: "Something went wrong. Please try again.", notFound: "Not found." },
  dashboard: { title: "Dashboard", totalDownloads: "Downloads (all time)", downloadsToday: "Downloads today", downloads30d: "Downloads (30 days)", androidDownloads: "Android downloads", windowsDownloads: "Windows downloads", latestAndroid: "Latest Android", latestWindows: "Latest Windows", published: "Published versions", announcements: "Active announcements", newMessages: "New messages", chart: "Downloads", metrics: { downloads: "All", android_downloads: "Android", windows_downloads: "Windows" }, daily: "Daily (30 days)", monthly: "Monthly (12 months)", byVersion: "Downloads by version", draft: "Draft", health: "System health", healthy: "Healthy", degraded: "Degraded", unhealthy: "Unavailable", uptime: "Uptime", maintenance: "Maintenance mode is ON" },
  users: { title: "Accounts", searchHint: "Search email or name", status: "Status", active: "Active", disabled: "Disabled", role: "Role", email: "Email", name: "Name", roles: "Roles", created: "Added", lastSeen: "Last seen", never: "Never", detail: "Account details", deactivate: "Disable account", activate: "Enable account", reason: "Reason (optional, saved in audit log)", deactivateConfirm: "The account is signed out and cannot sign in until re-enabled.", editRoles: "Edit roles", rolesSaved: "Roles updated", statusSaved: "Status updated", hint: "Only admin panel users have accounts; SpaceLink's apps have none. Add accounts in Supabase (Authentication → Add user), then give them a role here." },
  roles: { title: "Roles & permissions", name: "Name", description: "Description", permissions: "Permissions", members: "Members", system: "System role", new: "New role", deleteConfirm: "Delete role \"{name}\"? Members lose its permissions.", perms: { "dashboard.read": "View dashboard", "users.read": "View accounts", "users.manage": "Enable / disable accounts", "roles.manage": "Manage roles & permissions", "settings.manage": "Change system settings", "versions.manage": "Manage releases", "announcements.manage": "Manage announcements", "audit.read": "View audit log", "messages.manage": "Manage contact messages" } as Record<string, string> },
  settings: { title: "System settings", keys: { maintenance_mode: "Maintenance mode (website notice)", downloads_enabled: "Downloads enabled", support_email: "Support email" } as Record<string, string>, updated: "Last changed", on: "On", off: "Off" },
  versions: { title: "Releases", platform: "Platform", platforms: { android: "Android app", windows: "Windows host" } as Record<string, string>, version: "Version", build: "Build", minBuild: "Minimum supported build", minBuildHint: "Apps older than this are told to update.", url: "External download URL (optional)", urlHint: "Leave empty when you upload the file above.", apkFile: "File", apkChoose: "Choose file", apkHint: "Android: the release .apk. Windows: SpaceLinkHost-Setup-*.exe from host\\tools\\build-installer.ps1. Uploaded when you save.", apkCurrent: "Current file", needFile: "Choose a file (or enter a download URL) before publishing.", notes: "Release notes (Turkish)", notesEn: "Release notes (English)", notesHint: "Shown on the website in the page language; if one is empty, the other is shown.", published: "Published", draft: "Draft", publish: "Publish", upload: "Upload file", uploading: "Uploading…", size: "Size", sha: "SHA-256", downloads: "Downloads", new: "New release", deleteConfirm: "Delete version {version} ({build})? Its download count is deleted too." },
  announcements: { title: "Announcements", new: "New announcement", titleField: "Title", body: "Message", level: "Level", audience: "Audience", starts: "Starts", ends: "Ends (optional)", active: "Active", levels: { info: "Info", warning: "Warning", critical: "Critical" } as Record<string, string>, audiences: { all: "Everywhere", web: "Website", android: "Android app", windows: "Windows host" } as Record<string, string>, deleteConfirm: "Delete this announcement?" },
  audit: { title: "Audit log", time: "Time", actor: "Actor", action: "Action", entity: "Entity", description: "Description", from: "From", to: "To", deletedUser: "Deleted user", system: "System" },
  messages: { title: "Contact messages", from: "From", subject: "Subject", received: "Received", status: "Status", statuses: { new: "New", read: "Read", archived: "Archived" } as Record<string, string>, markRead: "Mark as read", archive: "Archive", reply: "Reply by email" },
  notFound: "Page not found",
};

export type Dict = typeof en;

const tr: Dict = {
  appName: "SpaceLink Yönetim",
  common: { save: "Kaydet", cancel: "Vazgeç", delete: "Sil", edit: "Düzenle", create: "Oluştur", retry: "Tekrar dene", loading: "Yükleniyor…", search: "Ara", all: "Tümü", yes: "Evet", no: "Hayır", close: "Kapat", saved: "Kaydedildi", deleted: "Silindi", confirm: "Emin misin?", previous: "Önceki", next: "Sonraki", pageOf: "Sayfa {page} / {pages}", total: "Toplam {count}", actions: "İşlemler", empty: "Henüz kayıt yok.", noMatch: "Filtrelere uyan sonuç yok." },
  nav: { dashboard: "Panel", users: "Hesaplar", admins: "Yöneticiler", roles: "Roller ve yetkiler", settings: "Sistem ayarları", versions: "Sürümler", announcements: "Duyurular", audit: "Denetim kaydı", messages: "Mesajlar", signOut: "Çıkış yap", language: "English" },
  theme: { system: "Tema: sistem", light: "Tema: açık", dark: "Tema: koyu" },
  login: { title: "Yönetim paneline giriş", subtitle: "Yalnızca yönetici rolüne sahip hesaplar devam edebilir.", email: "E-posta", password: "Şifre", submit: "Giriş yap", invalid: "E-posta veya şifre hatalı.", noAccess: "Bu hesabın yönetici yetkisi yok.", disabled: "Bu hesap devre dışı bırakıldı.", configMissing: "Yönetim paneli yapılandırılmamış. Eksik: {keys}", showPassword: "Şifreyi göster", hidePassword: "Şifreyi gizle", waking: "Sunucu uyanıyor… ilk giriş bir dakikayı bulabilir." },
  errors: { network: "API'ye ulaşılamıyor. Çalıştığını kontrol et.", forbidden: "Bu işlem için yetkin yok.", generic: "Bir şeyler ters gitti. Lütfen tekrar dene.", notFound: "Bulunamadı." },
  dashboard: { title: "Panel", totalDownloads: "İndirme (tümü)", downloadsToday: "Bugünkü indirme", downloads30d: "İndirme (30 gün)", androidDownloads: "Android indirme", windowsDownloads: "Windows indirme", latestAndroid: "Son Android", latestWindows: "Son Windows", published: "Yayındaki sürüm", announcements: "Aktif duyuru", newMessages: "Yeni mesaj", chart: "İndirmeler", metrics: { downloads: "Tümü", android_downloads: "Android", windows_downloads: "Windows" }, daily: "Günlük (30 gün)", monthly: "Aylık (12 ay)", byVersion: "Sürüme göre indirme", draft: "Taslak", health: "Sistem durumu", healthy: "Sağlıklı", degraded: "Sorunlu", unhealthy: "Erişilemiyor", uptime: "Çalışma süresi", maintenance: "Bakım modu AÇIK" },
  users: { title: "Hesaplar", searchHint: "E-posta veya ad ara", status: "Durum", active: "Aktif", disabled: "Devre dışı", role: "Rol", email: "E-posta", name: "Ad", roles: "Roller", created: "Eklendi", lastSeen: "Son görülme", never: "Hiç", detail: "Hesap detayı", deactivate: "Hesabı devre dışı bırak", activate: "Hesabı etkinleştir", reason: "Gerekçe (isteğe bağlı, denetim kaydına yazılır)", deactivateConfirm: "Hesabın oturumu kapanır ve yeniden etkinleştirilene kadar giriş yapamaz.", editRoles: "Rolleri düzenle", rolesSaved: "Roller güncellendi", statusSaved: "Durum güncellendi", hint: "Yalnızca yönetim paneli kullanıcılarının hesabı var; SpaceLink uygulamalarında hesap yok. Hesapları Supabase'te ekle (Authentication → Add user), sonra burada rol ver." },
  roles: { title: "Roller ve yetkiler", name: "Ad", description: "Açıklama", permissions: "Yetkiler", members: "Üye", system: "Sistem rolü", new: "Yeni rol", deleteConfirm: "\"{name}\" rolü silinsin mi? Üyeleri bu yetkileri kaybeder.", perms: { "dashboard.read": "Paneli görüntüleme", "users.read": "Hesapları görüntüleme", "users.manage": "Hesabı etkinleştirme / devre dışı bırakma", "roles.manage": "Rol ve yetki yönetimi", "settings.manage": "Sistem ayarlarını değiştirme", "versions.manage": "Sürümleri yönetme", "announcements.manage": "Duyuruları yönetme", "audit.read": "Denetim kaydını görüntüleme", "messages.manage": "İletişim mesajlarını yönetme" } },
  settings: { title: "Sistem ayarları", keys: { maintenance_mode: "Bakım modu (sitede uyarı)", downloads_enabled: "İndirmeler açık", support_email: "Destek e-postası" }, updated: "Son değişiklik", on: "Açık", off: "Kapalı" },
  versions: { title: "Sürümler", platform: "Platform", platforms: { android: "Android uygulaması", windows: "Windows host" }, version: "Sürüm", build: "Derleme", minBuild: "Desteklenen en eski derleme", minBuildHint: "Bundan eski uygulamalara güncelleme gerektiği söylenir.", url: "Harici indirme bağlantısı (isteğe bağlı)", urlHint: "Yukarıdan dosya yüklüyorsan boş bırak.", apkFile: "Dosya", apkChoose: "Dosya seç", apkHint: "Android: release .apk. Windows: host\\tools\\build-installer.ps1 ile üretilen SpaceLinkHost-Setup-*.exe. Kaydettiğinde yüklenir.", apkCurrent: "Mevcut dosya", needFile: "Yayımlamadan önce bir dosya seç (veya indirme bağlantısı gir).", notes: "Sürüm notları (Türkçe)", notesEn: "Sürüm notları (İngilizce)", notesHint: "Sitede sayfanın dilinde gösterilir; biri boşsa diğeri gösterilir.", published: "Yayında", draft: "Taslak", publish: "Yayımla", upload: "Dosya yükle", uploading: "Yükleniyor…", size: "Boyut", sha: "SHA-256", downloads: "İndirme", new: "Yeni sürüm", deleteConfirm: "{version} ({build}) sürümü silinsin mi? İndirme sayısı da silinir." },
  announcements: { title: "Duyurular", new: "Yeni duyuru", titleField: "Başlık", body: "Mesaj", level: "Seviye", audience: "Hedef", starts: "Başlangıç", ends: "Bitiş (isteğe bağlı)", active: "Aktif", levels: { info: "Bilgi", warning: "Uyarı", critical: "Kritik" }, audiences: { all: "Her yerde", web: "Site", android: "Android uygulaması", windows: "Windows host" }, deleteConfirm: "Bu duyuru silinsin mi?" },
  audit: { title: "Denetim kaydı", time: "Zaman", actor: "Yapan", action: "İşlem", entity: "Kayıt türü", description: "Açıklama", from: "Başlangıç", to: "Bitiş", deletedUser: "Silinmiş kullanıcı", system: "Sistem" },
  messages: { title: "İletişim mesajları", from: "Gönderen", subject: "Konu", received: "Alındı", status: "Durum", statuses: { new: "Yeni", read: "Okundu", archived: "Arşivlendi" }, markRead: "Okundu işaretle", archive: "Arşivle", reply: "E-postayla yanıtla" },
  notFound: "Sayfa bulunamadı",
};

export type Lang = "en" | "tr";
export const dictionaries: Record<Lang, Dict> = { en, tr };

const KEY = "spacelink.admin.lang";
const I18nContext = createContext<{ lang: Lang; t: Dict; setLang: (l: Lang) => void }>({ lang: "en", t: en, setLang: () => {} });

function initialLang(): Lang {
  try {
    const saved = localStorage.getItem(KEY);
    if (saved === "tr" || saved === "en") return saved;
  } catch {
    /* ignore */
  }
  return navigator.language.toLowerCase().startsWith("tr") ? "tr" : "en";
}

export function I18nProvider({ children, lang: forced }: { children: ReactNode; lang?: Lang }) {
  const [lang, setLangState] = useState<Lang>(forced ?? initialLang);
  const setLang = (l: Lang) => {
    setLangState(l);
    document.documentElement.lang = l;
    try {
      localStorage.setItem(KEY, l);
    } catch {
      /* ignore */
    }
  };
  return <I18nContext.Provider value={{ lang, t: dictionaries[lang], setLang }}>{children}</I18nContext.Provider>;
}

export const useI18n = () => useContext(I18nContext);

export function format(template: string, values: Record<string, string | number>): string {
  return template.replace(/\{(\w+)\}/g, (_, k: string) => String(values[k] ?? ""));
}

export function formatDate(value: string | null | undefined, lang: Lang, withTime = true): string {
  if (!value) return "—";
  const d = new Date(value);
  return new Intl.DateTimeFormat(lang === "tr" ? "tr-TR" : "en-GB", withTime ? { dateStyle: "medium", timeStyle: "short" } : { dateStyle: "medium" }).format(d);
}

export function formatNumber(n: number, lang: Lang): string {
  return new Intl.NumberFormat(lang === "tr" ? "tr-TR" : "en-GB").format(n);
}
