# LimitJar

Claude token harcamasını ve abonelik limit doluluğunu Mac üst barında / Windows sistem tepsisinde gösterir.

## Ne gösterir
- **Kalan limit:** 5 saatlik ve haftalık pencereler, yenilenmeye kalan süre ve bu hızla yetip yetmeyeceğinin tahmini.
- **Token:** bugün, son 5 saat, 7 gün, 30 gün; modele göre dağılım ve son 7 günün grafiği. Girdi / çıktı / önbellek ayrıntısı toplamın üzerine gelince görünür.
- **Gündüz / gece:** panelin üstünde `Oto`, `☀︎`, `☾`.
- **Üst bar seçimi (Mac):** `⚙︎` altında `%`, `Token` ya da `İkisi de`.
- **Maliyet:** API liste fiyatıyla tahmin. Abonelikte ödenen tutar değildir.

## Veri nereden gelir
- Token: bu bilgisayardaki Claude Code kayıtları (`~/.claude/projects`). claude.ai sohbetleri ve başka bilgisayarlar dahil değildir.
- Limit: Claude Code'un durum satırı betiğine verdiği resmî `rate_limits` bilgisi. Uygulama oturum anahtarı okumaz ve internete bağlanmaz.

## Limit yüzdesini bağlamak (Mac)
1. `scripts/statusline.sh` dosyasını `~/.claude/limitjar/` klasörüne kopyala.
2. `~/.claude/settings.json` içine ekle (zaten bir `statusLine` varsa üzerine yazma):
```json
"statusLine": { "type": "command", "command": "/bin/sh \"$HOME/.claude/limitjar/statusline.sh\"" }
```
3. Terminalde `claude` açıp bir mesaj gönder.

Veri yalnız Claude Code çalışırken yenilenir. Claude masaüstü uygulaması durum satırını çalıştırmayabilir. Windows için betik henüz yok.

## Widget (Mac, iPhone, iPad)

Kaynak `widget/` klasöründe. Mac widget'ı, LimitJar uygulamasının yazdığı `~/.claude/limitjar/snapshot.json` dosyasını okur. iPhone ve iPad'de henüz veri bağlantısı yoktur; "ÖRNEK veri" gösterilir.

- Eklemek: Mac'te masaüstüne sağ tıkla → Widget'ları Düzenle → LimitJar.
- Açık/koyu: widget cihazın görünümünü izler. Elle seçmek için widget'a sağ tıkla (iPhone'da basılı tut) → Widget'ı Düzenle → Görünüm.
- Derlemek: `cd widget && xcodegen`, sonra Xcode'da `App_macOS` veya `App_iOS`.

## Komutlar
```bash
npm install
npm start          # uygulamayı aç
npm test           # çekirdek ve çakışma testleri
npm run bench      # hız ölçümü (gerçek kayıtları yalnız okur)
npm run report     # arayüzsüz özet
npm run dist:mac   # Mac .dmg  (dist/)
npm run dist:win   # Windows x64 .zip  (dist/) · açıp "LimitJar.exe" çalıştır
```

Paketler imzasızdır: Mac ve Windows ilk açılışta uyarı gösterebilir.

Fiyatlar `src/pricing.js` içindedir.
