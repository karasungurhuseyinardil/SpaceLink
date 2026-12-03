import type { Route } from "./+types/privacy";
import { LegalPage } from "../components/legal";
import { useI18n } from "../i18n";
import { langFromRouteId, pageMeta } from "../seo";

export const meta: Route.MetaFunction = ({ matches }) => pageMeta("privacy", langFromRouteId(matches.at(-1)?.id ?? ""));

export default function Privacy() {
  const { lang } = useI18n();
  return lang === "tr" ? <PrivacyTr /> : <PrivacyEn />;
}

function PrivacyEn() {
  return (
    <LegalPage title="Privacy policy" updated="Last updated: 1 December 2026">
      <section>
        <h2>Summary</h2>
        <ul>
          <li>Your screen, touches and keystrokes go only from your PC (or phone) to the devices you paired, encrypted with TLS. They never pass through our servers.</li>
          <li>The apps have no accounts, ads, analytics or tracking SDKs.</li>
          <li>This website counts downloads without IP addresses and stores only what you send through the contact form.</li>
        </ul>
      </section>
      <section>
        <h2>The apps</h2>
        <ul>
          <li><strong>Pairing:</strong> each device keeps a random identifier and the tokens hosts issued to it; hosts keep a hash of each token, the device name and when it last connected. All of this stays on your devices and can be removed there (Forget).</li>
          <li><strong>Screen sharing:</strong> the picture, pointer and input are sent directly between your devices over your network or a USB cable, and are not stored.</li>
          <li><strong>Screenshots</strong> you take are saved on the viewing device only.</li>
          <li><strong>Network discovery</strong> uses mDNS on your local network so devices can find each other.</li>
        </ul>
      </section>
      <section>
        <h2>This website</h2>
        <ul>
          <li><strong>Downloads:</strong> each click on a download button stores the platform, release and time. No IP address, browser or account is stored with it.</li>
          <li><strong>Contact form:</strong> name, email and message, used only to answer you, and deleted when no longer needed.</li>
          <li><strong>Server logs:</strong> IP address, request path and status for security and troubleshooting, kept for 14 days.</li>
          <li>Downloads are served from Supabase Storage; like any web server, it receives your IP address when you download.</li>
          <li>The site sets no cookies. Your theme choice is kept in your browser's local storage.</li>
        </ul>
      </section>
      <section>
        <h2>Your rights</h2>
        <p>You can ask us which contact messages we hold from you and have them deleted, by writing through the contact page.</p>
      </section>
    </LegalPage>
  );
}

function PrivacyTr() {
  return (
    <LegalPage title="Gizlilik politikası" updated="Son güncelleme: 1 Aralık 2026">
      <section>
        <h2>Özet</h2>
        <ul>
          <li>Ekranın, dokunuşların ve tuş vuruşların yalnızca bilgisayarından (veya telefonundan) eşleştirdiğin cihazlara, TLS ile şifrelenmiş olarak gider. Sunucularımızdan hiç geçmez.</li>
          <li>Uygulamalarda hesap, reklam, analiz veya izleme SDK'sı yoktur.</li>
          <li>Bu site indirmeleri IP adresi olmadan sayar ve yalnızca iletişim formundan gönderdiklerini saklar.</li>
        </ul>
      </section>
      <section>
        <h2>Uygulamalar</h2>
        <ul>
          <li><strong>Eşleşme:</strong> her cihaz rastgele bir kimlik ve host'ların ona verdiği token'ları tutar; host'lar her token'ın özetini, cihaz adını ve son bağlantı zamanını tutar. Bunların hepsi cihazlarında kalır ve oradan silinebilir (Unut).</li>
          <li><strong>Ekran paylaşımı:</strong> görüntü, imleç ve girdiler ağın veya USB kablo üzerinden doğrudan cihazların arasında gider ve saklanmaz.</li>
          <li><strong>Ekran görüntüleri</strong> yalnızca izleyen cihaza kaydedilir.</li>
          <li><strong>Ağ keşfi</strong>, cihazların birbirini bulması için yerel ağında mDNS kullanır.</li>
        </ul>
      </section>
      <section>
        <h2>Bu site</h2>
        <ul>
          <li><strong>İndirmeler:</strong> indirme düğmesine her tıklamada platform, sürüm ve zaman saklanır. Yanında IP adresi, tarayıcı veya hesap saklanmaz.</li>
          <li><strong>İletişim formu:</strong> ad, e-posta ve mesaj; yalnızca sana yanıt vermek için kullanılır ve gerek kalmayınca silinir.</li>
          <li><strong>Sunucu kayıtları:</strong> güvenlik ve sorun giderme için IP adresi, istek yolu ve durum; 14 gün saklanır.</li>
          <li>İndirmeler Supabase Storage'dan sunulur; her web sunucusu gibi indirirken IP adresini görür.</li>
          <li>Site çerez kullanmaz. Tema tercihin tarayıcının yerel depolamasında tutulur.</li>
        </ul>
      </section>
      <section>
        <h2>Hakların</h2>
        <p>İletişim sayfasından yazarak elimizde senden hangi mesajlar olduğunu sorabilir ve silinmesini isteyebilirsin.</p>
      </section>
    </LegalPage>
  );
}
