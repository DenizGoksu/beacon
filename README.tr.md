<p align="center">
  🇬🇧 <a href="README.md"><b>English</b></a> &nbsp;·&nbsp; 🇹🇷 <b>Türkçe</b>
</p>

<p align="center">
  <img src="docs/media/beacon-tr.gif" alt="Beacon: MacBook çentiğinde müzik, AirPods şarjı, AirDrop ve yapay zeka asistanı" width="720">
</p>

<h1 align="center">Beacon</h1>

<p align="center">
  <b>MacBook çentiği için ücretsiz ve açık kaynak Dynamic Island.</b><br>
  <a href="../../releases/latest"><b>İndir</b></a> ·
  <a href="#kurulum">Kurulum</a> ·
  <a href="#gizlilik">Gizlilik</a>
</p>

<p align="center">
  macOS 14 ve sonrası · Apple Silicon ve Intel · Apple tarafından imzalı ve onaylı · MIT lisansı
</p>

---

MacBook'unda bir çentik var. Beacon onu küçük, canlı bir adaya çeviriyor: çalan şarkıyı, AirPods şarjını ve
AirDrop ilerlemesini gösteriyor. Fareyi çentiğe götürünce arama, yapay zeka asistanı, takvim, odak zamanlayıcısı
ve daha fazlasının olduğu bir panele dönüşüyor. Hesap yok, abonelik yok, takip yok.

▶️ **40 saniyelik videoyu izle:** [Türkçe](../../releases/latest/download/beacon-tr.mp4) ·
[English](../../releases/latest/download/beacon-en.mp4)

## Özellikler

- **Çalan müzik:** Spotify ve Apple Müzik. Albüm kapağı, kapağa uyan renkler, ilerleme çubuğu, kontroller ve
  şarkı değişince küçük bir kart.
- **Sistem göstergeleri:** ses, parlaklık, şarj ve düşük pil, ses çıkışı değişimi; mikrofon ya da kamera
  kullanılırken küçük bir nokta.
- **Kulaklık:** AirPods ve Beats için sol, sağ ve kutu şarjı; diğer Bluetooth kulaklıkların adı ve şarjı.
- **AirDrop ve indirmeler:** ilerleme doğrudan çentikte, bitince *Rafa koy · Finder'da göster · Aç*.
- **Sekmeler** (adayı açınca görünür):
  - **Arama** (⌥ Boşluk): uygulamalar, hızlı hesap, sistem komutları ya da web
  - **Yapay zeka asistanı:** Claude, ChatGPT, Gemini ya da Grok. Yazarak ya da konuşarak, kendi API anahtarınla
  - **Takvim:** sıradaki toplantıların; Zoom, Meet, Teams, Webex ve FaceTime için *Katıl* düğmesi
  - **Odak zamanlayıcısı**, **notlar**, **dosya rafı** (dosyaları çentiğe sürükle), **pano ve ekran görüntüsü
    geçmişi** ve **kamera aynası**
- **Kendi betiklerinden canlı etkinlikler:** `beacon://activity?…` (bkz. [`scripts/beacon-activity`](scripts/beacon-activity))
- **Sana uyar:** siyah, buzlu cam ya da renkli tema; sekmeleri sırala ya da gizle; Türkçe ve İngilizce.

## Kurulum

1. [Son sürüm](../../releases/latest) sayfasından **`Beacon-x.y.z.dmg`** dosyasını indir.
2. DMG'yi aç, **Beacon**'ı **Uygulamalar** klasörüne sürükle.
3. Beacon'ı Uygulamalar'dan ya da Spotlight'tan aç (⌘ Boşluk, *Beacon* yaz).
   Apple tarafından imzalı ve onaylı olduğu için güvenlik uyarısı çıkmadan açılır.
4. Kısa bir karşılama ekranı her izni tek tek anlatır. **Hepsi isteğe bağlı**: istemediğini atla.
5. Fareyi çentiğe götür. Bu kadar.

Beacon menü çubuğunda yaşar (kapsül simgesi). Ayarlar, *Güncellemeleri Denetle* ve *Sorun Bildir* oradadır.

### İzinler

| İzin | Ne işe yarar | Vermezsen |
|---|---|---|
| **Otomasyon** (Spotify / Müzik) | Çalan şarkıyı okumak ve kontrol etmek. macOS ilk müzik çaldığında sorar. | Çalan şarkı görünmez |
| **Erişilebilirlik** | Sistemin ses ve parlaklık göstergesi yerine adayı göstermek. Beacon yalnızca bu tuşlara bakar. | Sistem göstergesi her zamanki gibi çıkar |
| **Takvim** | Sıradaki toplantı ve *Katıl* düğmesi. Yalnızca okunur. | Takvim sekmesi boş kalır |
| **Bluetooth** | Kulaklık adı ve şarjı | Kulaklık şarjı görünmez |
| **Mikrofon ve Konuşma Tanıma** | Yapay zeka asistanıyla konuşmak; yalnızca mikrofona dokununca | Yazarak kullanmaya devam edebilirsin |
| **Kamera** | Ayna sekmesi; yalnızca *Aynayı aç*'a basınca | Ayna çalışmaz |

Bunların hepsini sonradan **Sistem Ayarları › Gizlilik ve Güvenlik** bölümünden değiştirebilirsin.

### Güncelleme

Beacon günde bir kez güncelleme olup olmadığına bakar ve kurmadan önce sorar. Menü çubuğu simgesinden
*Güncellemeleri Denetle…* ile elle de bakabilirsin. Güncellemeler imzalıdır; imzası tutmayan güncellemeyi Beacon kurmaz.

### Kaldırma

Menü çubuğundan Beacon'dan çık, sonra Uygulamalar'daki **Beacon**'ı Çöp Sepeti'ne taşı.
Ayarlarını da silmek için `~/Library/Containers/dev.denizgoksu.Beacon` klasörünü sil.

## Gizlilik

Beacon hiçbir veri toplamaz, analiz aracı yoktur. Yalnızca şunlar için internete çıkar:

- **Spotify albüm kapakları** (HTTPS, Spotify'ın sunucularından)
- **Hava durumu**, açarsan ([Open-Meteo](https://open-meteo.com); yalnızca şehir adı gönderilir)
- **Yapay zeka asistanı**, kurarsan: yazdıkların doğrudan seçtiğin sağlayıcıya, senin API anahtarınla gider;
  anahtar Anahtar Zinciri'nde saklanır
- **Güncelleme denetimi**, GitHub üzerinden

Pano geçmişi **varsayılan olarak kapalıdır**, yalnızca bellekte tutulur; şifre uygulamalarını ve hariç tuttuğun
uygulamaları atlar. Uygulama macOS App Sandbox içinde çalışır. Ayrıntılar: [SECURITY.md](SECURITY.md).

## Sık sorulanlar

**Çentiği olmayan Mac'te ya da harici ekranda çalışır mı?**
Beacon çentikli MacBook'lar için yapıldı. Diğer ekranlarda *Ayarlar › Çentiksiz ekranlarda da göster*
seçeneğini açarsan ada ekranın üst ortasında görünür.

**Gerçekten ücretsiz mi?** Evet, MIT lisanslı, ücretsiz ve açık kaynak. Reklam yok, ücretli sürüm yok.

**Bir sorun var, nasıl bildiririm?**
Menü çubuğu simgesi › **Sorun Bildir…** Beacon ve macOS sürümün önceden doldurulmuş bir GitHub formu açar.
İstersen [kendin de issue açabilirsin](../../issues/new/choose), Türkçe ya da İngilizce yazabilirsin.
Güvenlik açıkları için lütfen bunun yerine [gizli bildirim](../../security/advisories/new) kullan.

## Kaynak koddan derleme

```sh
swift test                 # testler
./scripts/build.sh         # build/Beacon.app (universal, geçici imzalı)
./scripts/make-dmg.sh      # build/Beacon-<sürüm>.dmg + SHA-256
```

Xcode 26 / Swift 6.2 ya da sonrası gerekir. Sürümler [`scripts/release.sh`](scripts/release.sh) ile derlenir,
imzalanır ve notarize edilir. Yayınlanan her DMG, özetini, imzasını ve Apple onayını denetleyen
[herkese açık bir iş akışıyla](.github/workflows/verify-release.yml) doğrulanır.

## İletişim

Geliştiren: **Murat Deniz Demir** · [muratdenizdemir.dev@gmail.com](mailto:muratdenizdemir.dev@gmail.com) ·
[GitHub](https://github.com/DenizGoksu)

Hata ve fikirler için lütfen [issue aç](../../issues/new/choose), böylece başkaları da takip edebilir.

## Lisans

[MIT](LICENSE) © 2026 Murat Deniz Demir
