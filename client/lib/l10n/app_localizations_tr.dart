// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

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
      'Bu cihazın bağlandığı bilgisayarlar. Yeniden bağlanmak için Bağlan\'a dokunun.';

  @override
  String get performanceBody =>
      'Canlı gecikme, kare hızı ve bit hızı grafiklerini görmek için bir bilgisayara bağlanın.';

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
      'USB kabloyla USB tethering veya adb port yönlendirme ile bağlanın.';

  @override
  String get qrTitle => 'QR Kodu Tara';

  @override
  String get qrSubtitle => 'Ekrandan tek adımda eşleş';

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
  String get hostsTitle => 'Keşfedilen Bilgisayarlar ve Telefonlar';

  @override
  String hostsReadyCount(int count) {
    return '$count Hazır';
  }

  @override
  String get hostsSearching =>
      'SpaceLink Host çalışan bilgisayarlar ve ekranını paylaşan telefonlar aranıyor…';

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
      'Bağlandığınızda bu cihaz Windows bilgisayarınızın ekranını gösterir. Hangi monitörün ve hangi kalitede yayınlanacağını SpaceLink Host\'ta seçin.';

  @override
  String get wideEyebrow => 'Bağlantı merkezi';

  @override
  String get wideHeadline => 'Windows Bilgisayarınıza Bağlanın';

  @override
  String get capabilitiesTitle => 'İstemci Özellikleri & Sistem Uyumluluğu';

  @override
  String get capabilityDecoder => 'H.264 Donanım Çözücü';

  @override
  String get recentTitle => 'Son Bağlanılan Bilgisayarlar';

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
      'Bu tarayıcı ekranı çözemiyor. SpaceLink\'i bilgisayardan (https://<bilgisayar adresi>:47800) güncel bir Chrome, Edge veya Safari ile açın ya da Windows veya Android uygulamasını kullanın.';

  @override
  String get pairingTitle => 'Cihaz Eşleştirme';

  @override
  String get pairingSubtitle => 'Host arama kanalı';

  @override
  String get pairingAlign =>
      'Monitörünüzdeki SpaceLink QR kodunu kare içine hizalayın';

  @override
  String get pairingConnect => 'Bağlan ve Eşleş';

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
      'Bu cihazda saklanır. Sistem, cihazın dilini kullanır.';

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
  String get settingsWakelock => 'Ekranı Açık Tut';

  @override
  String get settingsWakelockHelp =>
      'Bağlıyken bu ekranın uyku moduna geçmesini engeller.';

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

  @override
  String get historyEmpty =>
      'Henüz bilgisayar yok. Bağlandığınız bilgisayarlar burada görünür.';

  @override
  String get historyRemove => 'Geçmişten kaldır';

  @override
  String get agoNow => 'az önce';

  @override
  String agoMinutes(int count) {
    return '$count dk önce';
  }

  @override
  String agoHours(int count) {
    return '$count sa önce';
  }

  @override
  String agoDays(int count) {
    return '$count gün önce';
  }

  @override
  String get perfLive => 'Canlı';

  @override
  String get perfLastSession => 'Son oturum';

  @override
  String get perfNotConnected => 'Bağlı değil';

  @override
  String get perfFindHost => 'Bilgisayar Bul';

  @override
  String get perfLatency => 'Gecikme (gidiş-dönüş)';

  @override
  String get perfFrameRate => 'Kare hızı';

  @override
  String get perfBitrate => 'Video bit hızı';

  @override
  String get perfHost => 'Bilgisayar';

  @override
  String get perfResolution => 'Yayın';

  @override
  String get perfTarget => 'Hedef bit hızı';

  @override
  String get perfDuration => 'Oturum süresi';

  @override
  String get perfFrames => 'Gösterilen kare';

  @override
  String get perfData => 'Alınan video';

  @override
  String get perfDecoder => 'Çözücü';

  @override
  String get perfDecoderNone => 'Yok';

  @override
  String get usbGuideTitle => 'USB ile Bağlantı';

  @override
  String get usbGuideIntro =>
      'SpaceLink Host bilgisayarın tüm ağ bağlantılarını dinler; bu yüzden USB kablosu bir ağ bağlantısı taşıdığında çalışır. Aşağıdaki iki yoldan birini seçin.';

  @override
  String get usbTetherTitle => 'USB tethering (USB ile internet paylaşımı)';

  @override
  String get usbRecommended => 'Önerilen';

  @override
  String get usbTetherBody =>
      'Kablo, telefonla bilgisayar arasında küçük, özel bir ağa dönüşür. Wi-Fi olmadan çalışır.';

  @override
  String get usbTetherStep1 => 'Cihazı USB kablosuyla bilgisayara bağlayın.';

  @override
  String get usbTetherStep2Android =>
      'Telefonda Ayarlar > Ağ ve internet > Hotspot ve tethering bölümünü açıp USB tethering\'i açın.';

  @override
  String get usbTetherStep3 =>
      'Keşfet\'e dönün: bilgisayar birkaç saniye içinde listede görünür. Her zamanki gibi bağlanın.';

  @override
  String get usbAdbTitle => 'adb port yönlendirme';

  @override
  String get usbAdbBody =>
      'USB hata ayıklaması açık Android cihazlar için. Telefon, kablo üzerinden bilgisayara 127.0.0.1 adresiyle ulaşır.';

  @override
  String get usbAdbStep1 =>
      'Geliştirici seçenekleri > USB hata ayıklama\'yı açın ve telefon sorduğunda bilgisayara izin verin.';

  @override
  String get usbAdbStep2 =>
      'Bilgisayarda, Android platform araçları kuruluyken şunu çalıştırın:';

  @override
  String get usbAdbStep3 =>
      'Sonra buradan bağlanın. Kabloyu yeniden takınca komutu tekrar çalıştırın.';

  @override
  String usbAdbConnect(int port) {
    return '127.0.0.1:$port Adresine Bağlan';
  }

  @override
  String get usbFirewallNote =>
      'Windows, USB ağını yeni bir ortak ağ olarak görebilir. Bilgisayar görünmezse SpaceLink Host > Ayarlar\'dan güvenlik duvarı kuralını ekleyin.';

  @override
  String get diagnosisTitle => 'Ağ Teşhisi';

  @override
  String get diagnosisAgain => 'Tekrar Çalıştır';

  @override
  String get diagnosisSameNetwork => 'Aynı yerel ağ';

  @override
  String get diagnosisResolve => 'Adres bulundu';

  @override
  String get diagnosisPort => 'Port açık';

  @override
  String get diagnosisWebSocket => 'SpaceLink yanıt veriyor';

  @override
  String get diagnosisOk => 'TAMAM';

  @override
  String get diagnosisFail => 'HATA';

  @override
  String get diagnosisAdviceNetwork =>
      'Bu cihaz bilgisayarla aynı ağ aralığında değil. İkisini aynı Wi-Fi ağına bağlayın veya USB kullanın.';

  @override
  String get diagnosisAdviceResolve =>
      'Bilgisayar adı çözülemedi. Bunun yerine SpaceLink Host\'ta görünen IP adresini girin.';

  @override
  String get diagnosisAdvicePort =>
      'Bu portta bağlantı kabul eden yok. SpaceLink Host\'un çalıştığını ve güvenlik duvarı kuralının eklendiğini kontrol edin (SpaceLink Host > Ayarlar).';

  @override
  String get diagnosisAdviceWebSocket =>
      'Port açık ama SpaceLink yanıt vermedi. Bu portu başka bir program kullanıyor olabilir.';

  @override
  String get diagnosisAdviceOk =>
      'Tüm kontroller geçti. Yeniden bağlanmayı deneyin.';

  @override
  String get stepAuth => 'Kimlik ve eşleşme';

  @override
  String get stepQueued => 'Sırada';

  @override
  String get pinAfterConnect =>
      'Bu cihaz bilgisayar için yeniyse, bağlandıktan sonra SpaceLink Host\'ta görünen PIN sorulur.';

  @override
  String get capabilityDecoderMissing => 'Bu tarayıcıda yok';

  @override
  String get capabilityDiscovery => 'Otomatik bilgisayar arama';

  @override
  String get capabilityDiscoveryMissing => 'Adresi elle girin';

  @override
  String get capabilityAvailable => 'Kullanılabilir';

  @override
  String get capabilityWakelockMissing => 'Bu platformda yok';

  @override
  String get orientationAuto => 'Otomatik döndür';

  @override
  String get orientationLandscape => 'Yatay';

  @override
  String get orientationPortrait => 'Dikey';

  @override
  String get pictureOptions => 'Görüntü';

  @override
  String get pictureFitTitle => 'Görüntü yerleşimi';

  @override
  String get pictureFitHelp =>
      'Sığdır tüm ekranı gösterir; Doldur tüm alanı kullanır ve kenarları kırpar.';

  @override
  String get pictureFitContain => 'Sığdır';

  @override
  String get pictureFitCover => 'Doldur';

  @override
  String get settingsStreamOnHost => 'Çözünürlük, kare hızı ve bit hızı';

  @override
  String get settingsStreamOnHostHelp =>
      'Bilgisayarda SpaceLink Host > Ayarlar > Yayın ve Performans bölümünden seçilir; tek yayın tüm cihazlara gider.';

  @override
  String get settingsConnection => 'Bağlantı';

  @override
  String get settingsClearHistory => 'Bağlantı geçmişi';

  @override
  String settingsClearHistoryHelp(int count) {
    return 'Bu cihazda kayıtlı $count bilgisayar.';
  }

  @override
  String get settingsClear => 'Temizle';

  @override
  String get touchModeTitle => 'Dokunma';

  @override
  String get touchModeHelp =>
      'Doğrudan: parmağınız bilgisayar ekranına dokunduğunuz yerden dokunur. Trackpad: fare imlecini dizüstü touchpad\'i gibi hareket ettirin; dokunma tıklar, iki parmakla dokunma sağ tıklar, iki parmak kaydırır, dokunup sürükleme sürükler.';

  @override
  String get touchModeDirect => 'Doğrudan dokunma';

  @override
  String get touchModeTrackpad => 'Trackpad';

  @override
  String get keyboard => 'Klavye';

  @override
  String get keyboardShowDevice => 'Bu cihazın klavyesini göster';

  @override
  String get keyDelete => 'Sil';

  @override
  String get viewOnly => 'Yalnızca izleme';

  @override
  String get viewOnlyHelp =>
      'Bilgisayar bu cihazın kontrol etmesine izin vermedi. SpaceLink Host > Cihazlar bölümünde bu cihaz için Kontrol\'ü açın.';

  @override
  String get pairingLinkTitle => 'Eşleştirme bağlantısı';

  @override
  String get pairingLinkHelp =>
      'Kamera yok mu? SpaceLink Host > Bağlantılar\'da \"Eşleştirme Bağlantısını Kopyala\"yı seçip buraya yapıştırın.';

  @override
  String get pairingLinkHelpNoCamera =>
      'SpaceLink Host > Bağlantılar\'da \"Eşleştirme Bağlantısını Kopyala\"yı seçip buraya yapıştırın. Bağlanır ve PIN\'i sizin yerinize girer.';

  @override
  String get pairingLinkInvalid =>
      'Bu bir SpaceLink eşleştirme bağlantısı değil.';

  @override
  String get pairingNotSpaceLink =>
      'Bu kod bir SpaceLink eşleştirme kodu değil. SpaceLink Host > Bağlantılar\'daki kodu okutun.';

  @override
  String get pairingPinLater =>
      'Adresle mi bağlanıyorsunuz? Bu cihaz bilgisayar için yeniyse, SpaceLink Host\'ta görünen 6 haneli PIN\'i bağlandıktan hemen sonra girersiniz.';

  @override
  String get pairingWithLink =>
      'QR kod okut veya eşleştirme bağlantısı yapıştır';

  @override
  String get paste => 'Yapıştır';

  @override
  String get cameraDenied =>
      'Kamera izni verilmedi. Sistem ayarlarından izin verin veya aşağıya eşleştirme bağlantısını yapıştırın.';

  @override
  String get cameraUnavailable =>
      'Kamera burada kullanılamıyor. Tarayıcıda https gerekir; bunun yerine aşağıya eşleştirme bağlantısını yapıştırın.';

  @override
  String get pairingCode => 'Oturum doğrulama kodu';

  @override
  String get fingerprintTitle => 'Bilgisayarın sertifika parmak izi';

  @override
  String get fingerprintHelp =>
      'SpaceLink Host > Ayarlar > Güvenlik\'teki ile aynı olmalı. Değilse eşleştirmeyin.';

  @override
  String get problemCertificateTitle => 'Bilgisayarın Kimliği Değişti';

  @override
  String get problemCertificateBody =>
      'Bu bilgisayar, bu cihazın eşleştiği zamankinden farklı bir sertifika sundu; bağlantı durduruldu. SpaceLink Host yeniden kurulduysa veya sertifikası yenilendiyse bu bilgisayarı burada unutup yeniden eşleştirin. Aksi hâlde ağdaki biri onun yerine geçiyor olabilir: devam etmeyin.';

  @override
  String get forgetAndPair => 'Unut ve Yeniden Eşleştir';

  @override
  String get trustCertificate => 'Bu Bilgisayarın Sertifikasına Güven';

  @override
  String get problemUnreachableWeb =>
      'Tarayıcıda bilgisayarı bir kez https ile açıp sertifikasını kabul edin (aşağıdaki düğme), sonra yeniden deneyin.';

  @override
  String get capabilityDiscoveryOrigin => 'Bu sayfayı sunan bilgisayar';

  @override
  String reconnectingTitle(String host) {
    return '$host Bilgisayarına Yeniden Bağlanılıyor…';
  }

  @override
  String reconnectingSubtitle(int count) {
    return 'Bağlantı koptu. Deneme $count; en fazla beş dakika denenecek.';
  }

  @override
  String get settingsAutoReconnect => 'Otomatik yeniden bağlan';

  @override
  String get settingsAutoReconnectHelp =>
      'Bağlantı koptuğunda veya bilgisayar SpaceLink Host\'u yeniden başlattığında beş dakikaya kadar yeniden bağlanır.';

  @override
  String get approvalWaitingTitle => 'Bilgisayarda onay bekleniyor';

  @override
  String approvalWaitingBody(String host) {
    return '$host üzerindeki SpaceLink Host her bağlantıda onay istiyor. Bu cihazı Bağlantılar sayfasından kabul edin.';
  }

  @override
  String get screenshot => 'Ekran görüntüsü';

  @override
  String screenshotSaved(String where) {
    return 'Ekran görüntüsü kaydedildi: $where';
  }

  @override
  String get screenshotFailed => 'Bilgisayar ekran görüntüsü göndermedi.';

  @override
  String get screenshotNotSaved =>
      'Bu cihazda ekran görüntüsü kaydetme henüz yok.';

  @override
  String get approvalTitle => 'Bağlantı Onayı';

  @override
  String approvalSubtitle(String host) {
    return 'Bu cihaz $host ile eşleşmiş.';
  }

  @override
  String get shareCardTitle => 'Bu telefonu paylaş';

  @override
  String get shareCardBody =>
      'Başka bir telefon, tablet ya da bilgisayar bu ekranı görsün ve kontrol etsin.';

  @override
  String get shareTitle => 'Bu ekranı paylaş';

  @override
  String get shareIntro =>
      'SpaceLink\'li diğer cihazlar bu telefonu görebilir ve izin verirsen dokunarak kontrol edebilir. Listelerinde bulur, QR kodu tarar ya da adresi ve PIN\'i yazarlar.';

  @override
  String get shareStart => 'Paylaşmayı başlat';

  @override
  String get shareStop => 'Paylaşmayı durdur';

  @override
  String get shareStarting => 'Başlatılıyor…';

  @override
  String get shareLive => 'Paylaşılıyor';

  @override
  String get shareAddress => 'Adres';

  @override
  String get sharePin => 'Yeni cihazlar için PIN';

  @override
  String get shareQrHint =>
      'Diğer cihazda SpaceLink ile tara: tek adımda bağlanır ve eşleşir.';

  @override
  String get shareFingerprint => 'Sertifika';

  @override
  String get shareControlTitle => 'Uzaktan kontrol';

  @override
  String get shareControlOff =>
      'Android, diğer cihazların bu telefona dokunmasına yalnızca bir erişilebilirlik hizmetiyle izin verir. Ayarlar > Erişilebilirlik\'te \"SpaceLink uzaktan kontrol\"ü açıp geri dön.';

  @override
  String get shareControlOpen => 'Erişilebilirlik ayarlarını aç';

  @override
  String get shareControlReady =>
      'Açık: izleyenler dokunabilir, kaydırabilir, Geri ve Ana ekrana gidebilir, seçili alana yazabilir.';

  @override
  String get shareAllowControl => 'Kontrole izin ver';

  @override
  String get shareAllowControlBody => 'Kapalıyken izleyenler yalnızca izler.';

  @override
  String get shareAsk => 'Her bağlantıda sor';

  @override
  String get shareAskBody =>
      'Eşleşmiş cihazlar her seferinde senin onayını bekler.';

  @override
  String get shareRequests => 'Seni bekleyenler';

  @override
  String get shareRequestNew => 'bu telefonla eşleşmek istiyor';

  @override
  String get shareRequestKnown => 'bağlanmak istiyor';

  @override
  String get shareApprove => 'Kabul et';

  @override
  String get shareReject => 'Reddet';

  @override
  String get shareViewers => 'Bağlı';

  @override
  String get shareNoViewers => 'Bu telefonu izleyen cihaz yok.';

  @override
  String get shareDisconnect => 'Bağlantıyı kes';

  @override
  String get sharePaired => 'Eşleşmiş cihazlar';

  @override
  String get shareForget => 'Unut';

  @override
  String get shareProblemDenied => 'Ekran kaydına izin verilmedi.';

  @override
  String shareProblemPort(int port) {
    return '$port portu kullanımda; başka bir uygulama paylaşıyor olabilir.';
  }

  @override
  String get shareProblemCapture =>
      'Bu telefon ekranını yakalayamadı ya da kodlayamadı.';

  @override
  String get shareProblemSystem => 'Paylaşım sistemden durduruldu.';

  @override
  String get shareBackgroundNote =>
      'Uygulamadan çıksan da paylaşım sürer; bir bildirim bunu gösterir. SpaceLink\'i son uygulamalardan kaydırıp kapatmak durdurur.';
}
