# Limitly — App Store Connect bilgileri

App Store Connect'e girilecek metinler ve cevaplar. Kopyala-yapıştır için hazır.

## Temel
| Alan | Değer |
|---|---|
| Ad | Limitly |
| Alt başlık (TR, en çok 30) | Claude ve Codex limit takibi |
| Subtitle (EN, max 30) | Claude & Codex limit tracker |
| Paket kimliği | com.sedatonat.limitjar |
| SKU | limitjar-mac |
| Birincil kategori | Developer Tools |
| İkincil kategori | Productivity |
| Fiyat | Ücretsiz |
| Yaş sınırı | 4+ (soruların hepsine "Hayır") |
| Telif | © 2026 Sedat Onat |
| Gizlilik politikası URL | https://www.sedatonat.com/app-privacy |
| Destek URL | https://www.sedatonat.com/app-contact |

## Açıklama (TR)
Limitly, Claude ve Codex (ChatGPT) aboneliğinizde ne kadar limit kaldığını Mac'inizin üst barında gösterir.

• Claude ve Codex için kalan haftalık ve 5 saatlik bakiye, yüzde olarak
• Limit %65 dolunca sarı, %85 dolunca kırmızı uyarı
• Limit dolarken ve bu hızla yetmeyecekse bildirim
• Güncelleme sıklığını siz seçin: 15, 30 ya da 60 dakika
• Bir sohbet Fable ile çalışıyorsa mor "Fable" uyarısı
• İsterseniz Fable'ın kendi haftalık limiti
• Bugün, bu hafta ve bu ay harcanan token; modellere göre dağılım
• Haftalık limitin gün gün seyri ve son 7 günün grafiği
• Masaüstü widget'ı
• Açık ve koyu görünüm

Gizlilik: Uygulama internete bağlanmaz; bize hiçbir veri gelmez. Yalnızca sizin seçtiğiniz Claude ve Codex klasörlerindeki kayıtlardan token sayılarını ve limit doluluğunu okur.

Claude limitinin güncel kalması için Terminal'de bir kez kurulum komutu çalıştırırsınız. Kurulan arka plan işi, sizin Claude Code'unuzla seçtiğiniz aralıkta çok küçük bir istek gönderir; bu istek aboneliğinizden çok az token harcar.

Not: Claude Code veya Codex gerektirir. Limitly, Anthropic veya OpenAI ile bağlantılı değildir.

## Description (EN)
Limitly shows how much of your Claude and Codex (ChatGPT) subscription limits is left, right in the Mac menu bar.

• Weekly and 5-hour balance for Claude and Codex
• Yellow warning at 65% used, red at 85%
• Notifications as the limit fills up, or if it won't last at this pace
• Choose how often it refreshes: every 15, 30 or 60 minutes
• Purple "Fable" pill while a chat is running on Fable
• Optionally, Fable's own weekly limit
• Tokens used today, this week and this month, split by model
• How your weekly limit fills up, day by day, and a 7-day chart
• Desktop widget
• Light and dark appearance

Privacy: the app makes no network connections and no data reaches us. It only reads token counts and limit usage from the Claude and Codex folders you choose.

To keep the Claude limit current, you run a setup command once in Terminal. The background job it installs sends a very small request through your own Claude Code at the interval you choose, using a tiny number of tokens from your subscription.

Requires Claude Code or Codex. Limitly is not affiliated with Anthropic or OpenAI.

## Anahtar kelimeler (100 karakter)
claude,codex,token,limit,usage,ai,menu bar,chatgpt,claude code,quota

## Uygulama gizliliği (App Privacy) cevapları
- "Bu uygulamadan veri topluyor musunuz?" → **Hayır, veri toplamıyoruz.**
- Sonuç etiketi: **Data Not Collected / Veri Toplanmıyor**

## Şifreleme
Info.plist'te `ITSAppUsesNonExemptEncryption = NO` var; ek belge gerekmez.

## İnceleme notu (App Review Notes, EN)
Limitly is a menu bar app (no Dock icon). On first launch the menu bar shows "Set up Limitly"; click it to open a welcome panel with optional setup steps. "Skip for now" opens the main panel.

It reads local Claude Code logs (normally ~/.claude) and, optionally, Codex logs (normally ~/.codex) from folders the user selects, using security-scoped bookmarks. On a Mac without Claude Code or Codex the panel shows an empty state; this is expected.

The limit percentage comes from Claude Code. A button copies a shell command that the user may run themselves in Terminal; it installs a Claude Code status line script and a per-user LaunchAgent that, every 15/30/60 minutes, runs the user's own Claude Code CLI with a one-word prompt and saves the returned limit percentage (if the user opts in, every 3 hours the prompt goes to the Fable model to also read its weekly limit). The app itself never runs commands and has no network entitlement. Besides its container, it writes only small files into the "limitjar" subfolder of the folder the user selected (a usage summary and the user's refresh settings). Removal commands are offered in Settings.

## Ekran görüntüleri (Mac)
16:10 oranında, şu boyutlardan biri: 1280×800, 1440×900, 2560×1600, 2880×1800. En az 1, en çok 10.
Öneri: 1) panel gece, 2) panel gündüz, 3) sarı/kırmızı uyarılı üst bar, 4) Fable uyarısı, 5) widget.
