# LimitJar hız ve çakışma testi

Tarih: 8 Aralık 2026 · Mac (Apple M4 Max) · LimitJar 0.1.0

## Hız (`npm run bench`, gerçek kayıtlar)

Claude Code kayıtları: 2.475 dosya, 10,5 GB (son 31 gün: 10,3 GB).

| Ölçüm | Sonuç | Ne zaman olur |
|---|---|---|
| İlk tarama, önbellek yok | 11 sn (≈960 MB/sn), en çok +190 MB bellek | Uygulama ilk kez açıldığında, bir kez |
| Önbellekle açılış | 80 ms | Her açılışta |
| Değişiklik yokken tarama | 43 ms | 30 saniyede bir |
| Önbelleği diske yazma | 7 ms (dosya 1,7 MB) | En çok dakikada bir |
| Özet hesaplama | 6 ms (panele 4,7 KB veri) | Her taramadan sonra |
| Limit dosyasını okuma | 0,1 ms'den az | 30 saniyede bir |
| Widget özetini yazma | 0,3 ms (değişmediyse yazılmaz) | Veri değişince |
| Durum satırı betiği | 40 ms | Claude Code her güncellemede |

Tarama ayrı bir iş parçacığında çalışır; ilk tarama sırasında da panel ve üst bar donmaz.

## Çalışan uygulama (kurulu sürüm, 90 sn ölçüm)

- Açılış (önbellekle, yeni kayıtlar dahil): 4 sn içinde veri hazır.
- İşlemci: boşta %0; tarama anında en çok %1.
- Bellek: tüm Electron süreçleri birlikte 310–400 MB (ortak bellek dahil). Ana sürecin gerçek payı 76 MB.
- İkinci kez açmaya çalışmak yeni kopya başlatmaz (tek kopya kilidi çalışıyor).

## Çakışma (`test/stress.test.js`)

| Durum | Sonuç |
|---|---|
| Claude Code 3 dosyaya yarım satırlarla yazarken sürekli tarama (9.000 yanıt) | Her yanıt tam bir kez sayıldı; önbellekten açılınca da aynı |
| 1 MB'lık okuma parçasından uzun (2,5 MB) satır, sınırda Türkçe harf | Doğru okundu |
| Tarama sırasında dosya silinmesi | Uygulama düşmedi, kalan dosyalar sayıldı |
| Dosyanın aynı başlangıçla baştan, daha uzun yazılması | Yeni satırlar sayıldı |
| 4 süreç aynı anda önbelleği yazıyor (800 yazma) | **Önce 507 hata** → düzeltildi, şimdi 0 hata, geçici dosya kalmıyor |
| Widget okurken özet sürekli yazılıyor | Widget hiç yarım dosya görmedi |
| 40 Claude Code oturumu durum satırını aynı anda çalıştırıyor | Limit dosyası hiç yarım okunmadı; geçici dosya kalmadı |
| Durum satırına boş/bozuk/limitsiz girdi | Son iyi limit bilgisi silinmedi |
| 25 tarama isteği üst üste | Sırayla işlendi, hepsi aynı sonucu verdi |

### Bulunan ve düzeltilen sorun

Önbellek (`usage-cache.json`) ve widget özeti (`snapshot.json`) hep aynı geçici dosya adıyla yazılıyordu. İki süreç aynı anda yazarsa biri hata alıyordu. Uygulama tek kopya çalıştığı için günlük kullanımda olası değildi. Yine de geçici dosya adı artık her yazışta farklı ve hata olursa geçici dosya silinir.

### Bilinen sınırlar

- İlk açılış, kayıt boyutuna göre birkaç saniye sürer (10 GB için 11 sn); sonraki açılışlar önbellekten gelir.
- Bir kayıt dosyası tamamen farklı ve daha uzun bir içerikle yeniden yazılırsa, eski uzunluğa kadarki kısmı okunmaz. Claude Code kayıtlara yalnız ekleme yaptığı için bu pratikte olmaz.
- Bellek kullanımı Electron'dan gelir; daha azı için uygulamanın Mac'te Swift ile yeniden yazılması gerekir.
