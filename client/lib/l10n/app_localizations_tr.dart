// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get soon => 'Yakında';

  @override
  String get connect => 'Bağlan';

  @override
  String get close => 'Kapat';

  @override
  String get retry => 'Yeniden Dene';

  @override
  String get disconnect => 'Bağlantıyı Kes';

  @override
  String get connected => 'Bağlı';

  @override
  String get tabDiscover => 'Keşfet';

  @override
  String get tabHistory => 'Geçmiş';

  @override
  String get tabPerformance => 'Performans';

  @override
  String get tabSettings => 'Ayarlar';

  @override
  String get historyBody =>
      'Daha önce bağlandığınız bilgisayarlar tek dokunuşla yeniden bağlanmak için burada listelenecek.';

  @override
  String get performanceBody =>
      'Ekran aktarımı eklendiğinde gecikme, kare hızı ve aktarım grafikleri burada görünecek.';

  @override
  String clientVersionLine(String version) {
    return 'v$version İstemci';
  }

  @override
  String get scanning => 'Ağ Taranıyor…';

  @override
  String get scanUnsupported => 'Otomatik arama yok';

  @override
  String get scanFailed => 'Arama başarısız';

  @override
  String get usbTitle => 'Doğrudan kablo hattı';

  @override
  String get usbBody =>
      'USB kablo ile bağlantı henüz desteklenmiyor. Wi-Fi veya yerel ağı kullanın.';

  @override
  String get qrTitle => 'QR Kodu Tara';

  @override
  String get qrSubtitle => 'Monitörden hızlı eşle';

  @override
  String get qrAction => 'Kamerayı Aç';

  @override
  String get manualCardTitle => 'Manuel IP';

  @override
  String get manualCardSubtitle => 'Adres / Port';

  @override
  String get manualCardAction => 'Adres Gir';

  @override
  String get manualTitle => 'Yerel Ağdaki Bilgisayarı Bul veya Manuel IP Gir';

  @override
  String get manualHelp =>
      'Bilgisayardaki SpaceLink Host uygulamasında görünen adresi girin.';

  @override
  String get manualHostLabel => 'Host IP / Bilgisayar Adı';

  @override
  String get manualPortLabel => 'Bağlantı Portu';

  @override
  String get manualInvalid => '192.168.1.20 gibi bir adres girin';

  @override
  String get pinLabel => 'Eşleşme PIN Kodu (Host Ekranında Görüntülenen)';

  @override
  String get hostsTitle => 'Keşfedilen Windows Bilgisayarları';

  @override
  String hostsReadyCount(int count) {
    return '$count Hazır';
  }

  @override
  String get hostsSearching => 'SpaceLink Host çalışan bilgisayarlar aranıyor…';

  @override
  String get hostsUnsupported =>
      'Tarayıcıda otomatik arama kullanılamaz. SpaceLink Host uygulamasında görünen adresi girin.';

  @override
  String get hostsSearchFailed =>
      'Ağ aranamadı. Adres girerek yine de bağlanabilirsiniz.';

  @override
  String get hostSubtitle => 'SpaceLink Host';

  @override
  String get hostReady => 'Hazır & Dinlemede';

  @override
  String get tipsTitle => 'İkinci Ekran İpuçları';

  @override
  String get tipsBody =>
      'Bağlantı kurulduğunda bu cihaz Windows bilgisayarınıza bağlanır. Masaüstünün burada ikinci monitör olarak gösterilmesi sonraki bir sürümde gelecek.';

  @override
  String get wideEyebrow => 'Bağlantı merkezi';

  @override
  String get wideHeadline => 'Windows Bilgisayarınıza Bağlanın';

  @override
  String get capabilitiesTitle => 'İstemci Özellikleri & Sistem Uyumluluğu';

  @override
  String get capabilityDecoder => 'H.264 Donanım Çözücü';

  @override
  String get capabilityInput => 'Fare & Klavye Girişi';

  @override
  String get recentTitle => 'Son Bağlanılan Bilgisayarlar';

  @override
  String get recentBody =>
      'Daha önce bağlandığınız bilgisayarlar burada listelenecek.';

  @override
  String get notVisibleTitle => 'Host Ağda Görünmüyor mu?';

  @override
  String notVisibleBody(int port) {
    return 'Bilgisayarın açık ve SpaceLink Host uygulamasının çalıştığından emin olun. Güvenlik duvarının yerel ağda $port TCP portuna izin verdiğini doğrulayın.';
  }

  @override
  String connectingTitle(String host) {
    return '$host Bilgisayarına Bağlanılıyor…';
  }

  @override
  String get connectingSubtitle => 'Host ile bağlantı açılıyor';

  @override
  String get stepHandshake => 'Bağlantı ve el sıkışma';

  @override
  String get stepInProgress => 'İşleniyor';

  @override
  String get stepEncryption => 'Uçtan uca şifreleme';

  @override
  String get stepVideo => 'Görüntü akışı';

  @override
  String get cancelConnect => 'Bağlantıyı Durdur';

  @override
  String get problemOfflineTitle => 'Bağlantı Kurulamadı / Host Çevrimdışı';

  @override
  String problemTimeoutBody(String address) {
    return '$address adresinden yanıt gelmedi. Adresi ve SpaceLink Host uygulamasının çalıştığını kontrol edin.';
  }

  @override
  String problemUnreachableBody(String address, int port) {
    return '$address adresine ulaşılamıyor. Bilgisayar kapalı ya da başka bir ağda olabilir veya güvenlik duvarı $port portunu engelliyor olabilir.';
  }

  @override
  String get problemNotSpaceLinkTitle => 'SpaceLink Host Değil';

  @override
  String problemNotSpaceLinkBody(String address) {
    return '$address adresinde bir şey yanıt verdi ama SpaceLink Host değil. Adresi ve portu kontrol edin.';
  }

  @override
  String get problemRejectedTitle => 'İzin Reddedildi';

  @override
  String problemVersionBody(int hostVersion, int clientVersion) {
    return 'Host protokol v$hostVersion, bu uygulama v$clientVersion kullanıyor. İki cihazda da SpaceLink\'i aynı sürüme güncelleyin.';
  }

  @override
  String get problemEndedTitle => 'Bağlantı Kesildi';

  @override
  String get problemHostEndedBody => 'Host oturumu sonlandırdı.';

  @override
  String get problemProtocolBody =>
      'Host bu uygulamanın anlamadığı bir veri gönderdi. İki cihazın da güncellenmesi gerekebilir.';

  @override
  String get problemLostBody =>
      'Host ile bağlantı koptu. Ağı ve bilgisayarın hâlâ açık olduğunu kontrol edin.';

  @override
  String get errorCode => 'HATA_KODU';

  @override
  String get diagnose => 'Ağ Teşhisini Başlat';

  @override
  String get chooseOther => 'Farklı Bir Bilgisayar Seç';

  @override
  String get latencyMeasuring => 'Gecikme ölçülüyor…';

  @override
  String latencyValue(String value) {
    return '$value Gecikme';
  }

  @override
  String connectedTo(String host) {
    return '$host bilgisayarına bağlı';
  }

  @override
  String get noVideoYet =>
      'Ekranın tarayıcıda gösterilmesi sonraki bir sürümde gelecek.';

  @override
  String get inputMouse => 'Fare';

  @override
  String get inputPen => 'Kalem';

  @override
  String get pairingTitle => 'Cihaz Eşleştirme';

  @override
  String get pairingSubtitle => 'Host arama kanalı';

  @override
  String get pairingSoonBody =>
      'QR kod ile eşleştirme henüz kullanılamıyor. Listeden veya adresle yeni bir bilgisayara bağlandığınızda, o bilgisayarda görünen PIN istenir.';

  @override
  String get pairingAlign =>
      'Monitörünüzdeki SpaceLink QR kodunu kare içine hizalayın';

  @override
  String get pairingOrPin => 'Veya 6 haneli PIN ile bağlan';

  @override
  String get pairingCode => 'Oturum Doğrulama Kodu';

  @override
  String get pairingConnect => 'PIN ile Bağlan';

  @override
  String get pairingManual => 'Manuel IP ile Bağlan';

  @override
  String get settingsTitle => 'Ayarlar';

  @override
  String get settingsApp => 'Uygulama';

  @override
  String get settingsLanguage => 'Arayüz Dili';

  @override
  String get settingsLanguageHelp =>
      'Uygulama kapanana kadar geçerlidir; açılışta sistem dili kullanılır.';

  @override
  String get languageSystem => 'Sistem';

  @override
  String get settingsDeviceName => 'Cihaz adı';

  @override
  String get settingsDeviceNameHelp => 'Bağlanınca host üzerinde görünür.';

  @override
  String get settingsVersion => 'Sürüm';

  @override
  String get settingsProtocol => 'Protokol';

  @override
  String get settingsQuality => 'Görüntü & Yayın Kalitesi';

  @override
  String get settingsResolution => 'Çözünürlük Skalası';

  @override
  String get settingsResolutionHelp =>
      'Host\'un bu cihaz için oluşturduğu çözünürlük.';

  @override
  String get settingsFrameRate => 'Hedef Kare Hızı';

  @override
  String get settingsFrameRateHelp => 'Akışın saniyedeki kare sayısı.';

  @override
  String get settingsLowLatency => 'Düşük Gecikme Modu';

  @override
  String get settingsLowLatencyHelp =>
      'Görüntü kalitesi yerine tepki süresini öne alır.';

  @override
  String get settingsBattery => 'Pil Tasarrufu';

  @override
  String get settingsBatteryHelp =>
      'Isınmayı ve güç tüketimini azaltmak için kare hızını düşürür.';

  @override
  String get settingsInput => 'Giriş ve Etkileşim Yöntemleri';

  @override
  String get settingsTouch => 'Dokunmatik Ekran (Doğrudan Dokunma)';

  @override
  String get settingsTouchHelp => 'Dokunduğunuz noktada tıklama yapılır.';

  @override
  String get settingsTrackpad => 'Sanal İzleme Dörtgeni (Trackpad Modu)';

  @override
  String get settingsTrackpadHelp => 'İmleci bağıl hareketle yönlendirin.';

  @override
  String get settingsStylus => 'Stylus & Kalem Basınç Algılama';

  @override
  String get settingsStylusHelp => 'Kalem basıncını host\'a iletir.';

  @override
  String get settingsWakelock => 'Ekranı Açık Tut';

  @override
  String get settingsWakelockHelp => 'Bağlıyken uyku moduna geçmeyi önler.';

  @override
  String get settingsUsb => 'USB Doğrudan Bağlantı Rehberi';

  @override
  String pinScreenSubtitle(String host) {
    return '$host üzerindeki SpaceLink Host\'ta görünen 6 haneli kodu girin.';
  }

  @override
  String pinWrong(int count) {
    return 'Kod yanlış. Kalan deneme: $count.';
  }

  @override
  String get pinOrApprove =>
      'Veya bu cihazı bilgisayarda, SpaceLink Host > Bağlantılar sayfasından onaylayın.';

  @override
  String get pairHostRejectedBody => 'Bilgisayar bu cihazı reddetti.';

  @override
  String get pairTooManyBody =>
      'Çok fazla yanlış kod girildi. Bilgisayarda eşleştirme bir dakikalığına kapandı; sonra tekrar deneyin.';

  @override
  String get pairTimeoutBody =>
      'Eşleştirme süresi doldu. Tekrar deneyin ve kodu iki dakika içinde girin.';

  @override
  String get pairCooldownBody =>
      'Çok fazla yanlış kod nedeniyle bilgisayarda eşleştirme geçici olarak kapalı. Bir dakika sonra tekrar deneyin.';

  @override
  String get videoWaiting => 'Host ekranı bekleniyor…';
}
