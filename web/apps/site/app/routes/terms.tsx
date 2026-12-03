import type { Route } from "./+types/terms";
import { LegalPage } from "../components/legal";
import { useI18n } from "../i18n";
import { langFromRouteId, pageMeta } from "../seo";

export const meta: Route.MetaFunction = ({ matches }) => pageMeta("terms", langFromRouteId(matches.at(-1)?.id ?? ""));

export default function Terms() {
  const { lang } = useI18n();
  return lang === "tr" ? (
    <LegalPage title="Kullanım koşulları" updated="Son güncelleme: 1 Aralık 2026">
      <section>
        <h2>1. Amaç</h2>
        <p>SpaceLink, bir cihazı Windows bilgisayar için ikinci ekran olarak kullanmaya ve bir Android telefonun ekranını başka bir cihazla paylaşmaya yarar. Uygulamaları veya bu siteyi kullanarak bu koşulları kabul etmiş olursun.</p>
      </section>
      <section>
        <h2>2. Kabul edilebilir kullanım</h2>
        <ul>
          <li>Yalnızca sana ait ya da kullanma iznin olan cihazların ekranlarını paylaş ve kontrol et.</li>
          <li>Başkasının cihazına izinsiz erişmek, onu izlemek veya kontrol etmek için kullanma.</li>
          <li>Siteye, API'ye veya indirme bağlantılarına aşırı yük bindirme, otomatik toplu istek gönderme.</li>
        </ul>
      </section>
      <section>
        <h2>3. Üçüncü taraf bileşenler</h2>
        <p>Genişlet modu, kendi lisansına (MIT) tabi açık kaynaklı Virtual Display Driver'ı kurar. Diğer açık kaynak bileşenlerin lisansları repoda listelenmiştir.</p>
      </section>
      <section>
        <h2>4. Garanti yok</h2>
        <p>SpaceLink "olduğu gibi" sunulur. Kesintisiz veya hatasız çalışacağını garanti etmeyiz. Yasaların izin verdiği ölçüde, kullanımından doğan zararlardan sorumlu değiliz.</p>
      </section>
      <section>
        <h2>5. Değişiklikler</h2>
        <p>Bu koşulları güncelleyebiliriz; tarih sayfanın üstünde gösterilir.</p>
      </section>
    </LegalPage>
  ) : (
    <LegalPage title="Terms of service" updated="Last updated: 1 December 2026">
      <section>
        <h2>1. Purpose</h2>
        <p>SpaceLink lets you use a device as a second screen for a Windows PC and share an Android phone's screen with another device. By using the apps or this website you accept these terms.</p>
      </section>
      <section>
        <h2>2. Acceptable use</h2>
        <ul>
          <li>Share and control only devices you own or are allowed to use.</li>
          <li>Do not use SpaceLink to access, watch or control someone else's device without their permission.</li>
          <li>Do not overload the website, the API or the download links, or send automated bulk requests.</li>
        </ul>
      </section>
      <section>
        <h2>3. Third-party components</h2>
        <p>Extend mode installs the open-source Virtual Display Driver, which comes under its own licence (MIT). Licences of other open-source components are listed in the repository.</p>
      </section>
      <section>
        <h2>4. No warranty</h2>
        <p>SpaceLink is provided "as is". We do not guarantee that it works without interruption or errors. To the extent the law allows, we are not liable for damage arising from its use.</p>
      </section>
      <section>
        <h2>5. Changes</h2>
        <p>We may update these terms; the date is shown at the top of the page.</p>
      </section>
    </LegalPage>
  );
}
