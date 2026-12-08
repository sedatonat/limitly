# LimitJar

Claude aboneliğinin kalan limit bakiyesini ve token kullanımını Mac üst barında / Windows sistem tepsisinde gösterir.

- **Mac, iPhone, iPad:** Swift (`apple/`). Üst bar uygulaması ve widget tek uygulamada; App Store kapalı kutusunda çalışır.
- **Windows:** Electron (`src/`).

## Ne gösterir
- **Bakiye:** 5 saatlik ve haftalık pencerelerin kalan yüzdesi, yenilenmeye kalan süre ve bu hızla yetip yetmeyeceğinin tahmini.
- **Token:** bugün, son 5 saat, 7 gün, 30 gün; modele göre pay ve son 7 günün grafiği. Girdi / çıktı / önbellek ayrıntısı toplamın üzerine gelince görünür.
- **Gündüz / gece:** panelin üstünde `Oto`, `☀︎`, `☾`.
- **Üst bar seçimi (Mac):** `⚙︎` altında `%`, `Token` ya da `İkisi de`.

## Veri nereden gelir
- Token: bu bilgisayardaki Claude Code kayıtları (`~/.claude/projects`). claude.ai sohbetleri ve başka bilgisayarlar dahil değildir.
- Limit: Claude Code'un durum satırı betiğine verdiği resmî `rate_limits` bilgisi. Uygulama oturum anahtarı okumaz ve internete bağlanmaz.

## İlk açılış (Mac)
1. Üst bardaki LimitJar simgesine tıkla → **Klasörü seç** → açılan pencerede `.claude` klasörü seçili gelir → **Bu klasörü kullan**. (App Store uygulamaları klasörleri ancak kullanıcı seçince okuyabilir; bu bir kez yapılır.)
2. Limit verisi yoksa panelde **Kurulum komutunu kopyala** → Terminal'e yapıştır. Komut, durum satırı betiğini `~/.claude/limitjar/` klasörüne yazar ve `~/.claude/settings.json` dosyasına `statusLine` ekler (önce `settings.json.limitjar-yedek` yedeği alınır; zaten bir `statusLine` varsa dokunmaz).
3. Terminalde `claude` açıp bir mesaj gönder.

Veri yalnız Claude Code çalışırken yenilenir. Claude masaüstü uygulaması durum satırını çalıştırmayabilir. Windows için betik henüz yok.

## Widget
- Eklemek: Mac'te masaüstüne sağ tıkla → Widget'ları Düzenle → LimitJar.
- Açık/koyu: widget cihazın görünümünü izler. Elle seçmek için widget'a sağ tıkla (iPhone'da basılı tut) → Widget'ı Düzenle → Görünüm.
- iPhone ve iPad'de henüz veri bağlantısı yoktur; "ÖRNEK veri" gösterilir.
- Mac widget'ı, uygulamanın yazdığı özeti okur. App Store sürümünde bu, ortak alan (App Group) ile olacak; o Apple hesabında kaydedilene kadar `~/.claude/limitjar/snapshot.json` kullanılır.

## Mac / iPhone (Swift)
```bash
cd apple && xcodegen
xcodebuild -project LimitJar.xcodeproj -scheme Mac -configuration Release -derivedDataPath build/mac build
xcodebuild -project LimitJar.xcodeproj -scheme Mac -derivedDataPath build/mac test       # testler
TEST_RUNNER_LIMITJAR_BENCH=1 xcodebuild -project LimitJar.xcodeproj -scheme Mac -derivedDataPath build/mac test -only-testing:CoreTests/CoreTests/testRealLogsSpeed   # gerçek kayıtlarla hız
open -n -a /Applications/LimitJar.app --args -render-panel   # paneli resim olarak kaydeder
```

## Windows (Electron)
```bash
npm install
npm start          # uygulamayı aç
npm test           # çekirdek ve çakışma testleri
npm run bench      # hız ölçümü (gerçek kayıtları yalnız okur)
npm run report     # arayüzsüz özet
npm run dist:win   # Windows x64 .zip  (dist/) · açıp "LimitJar.exe" çalıştır
```

Paketler imzasızdır: Windows ilk açılışta uyarı gösterebilir.
