# LimitJar — App Store Connect bilgileri

App Store Connect'e girilecek metinler ve cevaplar. Kopyala-yapıştır için hazır.

## Temel
| Alan | Değer |
|---|---|
| Ad | LimitJar |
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
LimitJar, Claude ve Codex (ChatGPT) aboneliğinizde ne kadar limit kaldığını Mac'inizin üst barında gösterir.

• Claude ve Codex için kalan haftalık ve 5 saatlik bakiye, yüzde olarak
• Limit %65 dolunca sarı, %85 dolunca kırmızı uyarı
• Bir sohbet Fable ile çalışıyorsa mor "Fable" uyarısı
• Bugün, bu hafta ve bu ay harcanan token; modellere göre dağılım
• Son 7 günün grafiği
• Masaüstü widget'ı
• Açık ve koyu görünüm

Gizlilik: LimitJar internete bağlanmaz. Yalnızca sizin seçtiğiniz Claude ve Codex klasörlerindeki kayıtlardan token sayılarını ve limit doluluğunu okur; hiçbir veri bilgisayarınızdan çıkmaz.

Not: Claude Code veya Codex gerektirir. LimitJar, Anthropic veya OpenAI ile bağlantılı değildir.

## Description (EN)
LimitJar shows how much of your Claude and Codex (ChatGPT) subscription limits is left, right in the Mac menu bar.

• Weekly and 5-hour balance for Claude and Codex
• Yellow warning at 65% used, red at 85%
• Purple "Fable" pill while a chat is running on Fable
• Tokens used today, this week and this month, split by model
• 7-day chart
• Desktop widget
• Light and dark appearance

Privacy: LimitJar never connects to the internet. It only reads token counts and limit usage from the Claude and Codex folders you choose; nothing leaves your Mac.

Requires Claude Code or Codex. LimitJar is not affiliated with Anthropic or OpenAI.

## Anahtar kelimeler (100 karakter)
claude,codex,token,limit,usage,ai,menu bar,chatgpt,claude code,quota

## Uygulama gizliliği (App Privacy) cevapları
- "Bu uygulamadan veri topluyor musunuz?" → **Hayır, veri toplamıyoruz.**
- Sonuç etiketi: **Data Not Collected / Veri Toplanmıyor**

## Şifreleme
Info.plist'te `ITSAppUsesNonExemptEncryption = NO` var; ek belge gerekmez.

## İnceleme notu (App Review Notes, EN)
LimitJar is a menu bar app (no Dock icon). On first launch the menu bar shows "LimitJar'ı kur" (Set up LimitJar); click it to open a welcome panel with three optional steps. "Şimdilik geç" (Skip for now) opens the main panel.

It reads local Claude Code logs (normally ~/.claude) and, optionally, Codex logs (normally ~/.codex) from folders the user selects, using security-scoped bookmarks. On a Mac without Claude Code or Codex the panel shows an empty state; this is expected.

The limit percentage comes from Claude Code's status line feature: the "Copy setup command" button copies a shell command the user may run themselves in Terminal. The app never runs commands, never modifies files outside its container, and makes no network connections.

## Ekran görüntüleri (Mac)
16:10 oranında, şu boyutlardan biri: 1280×800, 1440×900, 2560×1600, 2880×1800. En az 1, en çok 10.
Öneri: 1) panel gece, 2) panel gündüz, 3) sarı/kırmızı uyarılı üst bar, 4) Fable uyarısı, 5) widget.
