# Claude Token Meter

Claude token harcamasını ve abonelik limit doluluğunu Mac üst barında / Windows sistem tepsisinde gösterir.

## Ne gösterir
- **Limit doluluğu:** 5 saatlik ve haftalık pencereler, sıfırlanma süresi.
- **Token:** bugün, son 5 saat, 7 gün, 30 gün; girdi / çıktı / önbellek ve modele göre dağılım.
- **Üst bar seçimi (Mac):** açılır pencerede `%`, `Token` ya da `İkisi de`.
- **Maliyet:** API liste fiyatıyla tahmin. Abonelikte ödenen tutar değildir.

## Veri nereden gelir
- Token: bu bilgisayardaki Claude Code kayıtları (`~/.claude/projects`). claude.ai sohbetleri ve başka bilgisayarlar dahil değildir.
- Limit: Claude Code'un durum satırı betiğine verdiği resmî `rate_limits` bilgisi. Uygulama oturum anahtarı okumaz ve internete bağlanmaz.

## Limit yüzdesini bağlamak (Mac)
1. `scripts/statusline.sh` dosyasını `~/.claude/token-meter/` klasörüne kopyala.
2. `~/.claude/settings.json` içine ekle (zaten bir `statusLine` varsa üzerine yazma):
```json
"statusLine": { "type": "command", "command": "/bin/sh \"$HOME/.claude/token-meter/statusline.sh\"" }
```
3. Terminalde `claude` açıp bir mesaj gönder.

Veri yalnız Claude Code çalışırken yenilenir. Claude masaüstü uygulaması durum satırını çalıştırmayabilir. Windows için betik henüz yok.

## Komutlar
```bash
npm install
npm start          # uygulamayı aç
npm test           # çekirdek testleri
npm run report     # arayüzsüz özet
npm run dist:mac   # Mac .dmg  (dist/)
npm run dist:win   # Windows x64 .zip  (dist/) · açıp "Claude Token Meter.exe" çalıştır
```

Paketler imzasızdır: Mac ve Windows ilk açılışta uyarı gösterebilir.

Fiyatlar `src/pricing.js` içindedir.
