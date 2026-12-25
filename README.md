# Limitly: Claude and Codex usage limit tracker for the Mac menu bar

**See how much of your Claude and Codex (ChatGPT) subscription limit you have used, when it resets, and whether it will last, right in your Mac menu bar.**

🇹🇷 [Türkçe anlatım aşağıda](#limitly-mac-üst-barında-claude-ve-codex-limit-takibi)

![Limitly showing Claude and Codex usage limits in the macOS menu bar, with weekly usage, pace forecast and tokens per model](docs/app-store/ekran/en/1-ustbar-ve-panel.png)

If you work with Claude Code or Codex every day, you know the moment: you are deep in a task and the usage limit arrives without warning. Limitly keeps that number in sight. One glance at the menu bar tells you where you stand, and one click tells you whether your current pace will carry you to the next reset.

It is a small native Swift app. It has no Dock icon, it never asks for a password, API key or session token, and the app itself makes no network connections.

## What you get

- **Claude usage limits:** the 5-hour and weekly limits of your Claude subscription (the ones Claude Code uses), as a percentage used or left, with the time until reset.
- **Codex usage limits:** the 5-hour and weekly limits of your ChatGPT plan in Codex, next to Claude.
- **"Will it last?" forecast:** Limitly projects your average pace to the reset time. If you are going too fast, it says how early the limit would run out and roughly how much to cut back.
- **Color warnings:** the menu bar turns yellow at 65% used and red at 85%.
- **Notifications:** at 65%, at 85%, when your pace won't last, and when the limit resets. Each one can be switched off.
- **Token usage by model:** total tokens and each model's share for this limit week, today, the last 5 hours, 7 days or 30 days. Hover over the total for input, output, cache write and cache read.
- **Charts:** how your weekly limit has filled up so far, and a 7-day token chart.
- **Fable alert:** a purple badge appears while a Claude Code chat is running on Fable. You can also track Fable's own weekly limit.
- **Desktop widget** for macOS, light and dark appearance, and a full English and Turkish interface.

| Warnings that change color | Tokens by model |
|---|---|
| ![Menu bar turning yellow and red as the Claude usage limit fills up](docs/app-store/ekran/en/2-renkli-uyari.png) | ![Claude Code token usage by model in light mode](docs/app-store/ekran/en/4-modeller-gunduz.png) |

## Who it is for

Claude Pro and Max subscribers who use Claude Code, ChatGPT subscribers who use Codex, and anyone who wants a Claude Code usage monitor that stays out of the way instead of another terminal window or browser tab.

## Privacy: how it knows your limits

Limitly reads files that are already on your Mac, and only from the folders you choose.

| Data | Where it comes from |
|---|---|
| Tokens | Local Claude Code logs (`~/.claude`) and Codex logs (`~/.codex`) |
| Claude limits | The official `rate_limits` data Claude Code passes to its status line, plus an optional background refresh |
| Codex limits | The limit data Codex records with each reply |

- Conversation content is never stored, shown or sent.
- No analytics, ads, tracking or crash reporting. Totals stay on your Mac.
- **Optional background refresh:** if you install it, a small job runs your own Claude Code every 15, 30 or 60 minutes with a one-word prompt to get a fresh percentage. That request goes to Anthropic under your account and uses a very small number of tokens.

Token counts cover this Mac only. Chats on claude.ai and work on other computers do not appear in them.

## Getting started

Limitly needs macOS 14 or later, and Claude Code or Codex. For now you build it from source with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
git clone https://github.com/sedatonat/SOPS010XA.git
cd SOPS010XA/apple
xcodegen
open LimitJar.xcodeproj
```

In Xcode, choose the **Mac** scheme, select your own team under Signing for the app and the widget, and run. (LimitJar is the app's earlier name; the project files still use it.)

Then, from the menu bar:

1. Click **Set up Limitly** and choose your `.claude` folder.
2. If you use Codex, choose your `.codex` folder too.
3. To connect the Claude limit, copy the setup command and paste it into Terminal. It adds a status line to Claude Code and the background refresh, backs up `settings.json` first, and keeps your existing status line.

To undo the setup, use **Settings → Remove Fully from Claude Code** before deleting the app.

## FAQ

**How do I check my Claude Code usage limit on a Mac?** With Limitly set up, the percentage is always in the menu bar. Click it for the 5-hour and weekly limits, the reset time and the forecast.

**Does it need my Claude or OpenAI API key?** No. Limitly does not read or store keys, passwords or session tokens.

**Why is my Codex limit out of date?** Codex records its limits only when it replies. Send a message in Codex and the number updates.

**Does it work on Windows, iPhone or iPad?** The Mac app is the main product. `src/` holds an earlier Electron version for the Windows system tray, without a script for limit data yet. The iPhone and iPad widgets show sample data only.

---

# Limitly: Mac üst barında Claude ve Codex limit takibi

**Claude ve Codex (ChatGPT) aboneliğinizde limitin ne kadarını kullandığınızı, ne zaman yenileneceğini ve yetip yetmeyeceğini Mac'inizin üst barında görün.**

![Limitly, Mac üst barında Claude ve Codex kullanım limitini, haftalık kullanımı ve modele göre token dağılımını gösteriyor](docs/app-store/ekran/tr/1-ustbar-ve-panel.png)

Claude Code ya da Codex ile her gün çalışıyorsanız o anı bilirsiniz: işin tam ortasındasınız ve kullanım limiti haber vermeden doluyor. Limitly bu rakamı gözünüzün önünde tutar. Üst bara bir bakış nerede olduğunuzu, bir tık da bu hızla yenilenmeye kadar yetip yetmeyeceğini söyler.

Limitly, Swift ile yazılmış küçük bir Mac uygulamasıdır. Dock'ta yer kaplamaz; parola, API anahtarı ya da oturum anahtarı istemez; uygulamanın kendisi internete bağlanmaz.

## Neler sunar

- **Claude limiti:** Claude aboneliğinizin 5 saatlik ve haftalık limiti, kullanılan ya da kalan yüzde olarak, yenilenmeye kalan süreyle birlikte.
- **Codex limiti:** ChatGPT aboneliğinizin Codex'teki 5 saatlik ve haftalık limiti, Claude'un hemen yanında.
- **"Yeter mi?" tahmini:** Ortalama hızınızı yenilenme anına kadar uzatır. Hızlı gidiyorsanız limitin ne kadar erken biteceğini ve harcamayı yaklaşık ne kadar azaltmanız gerektiğini söyler.
- **Renkli uyarı:** Limit %65 dolunca üst bar sarıya, %85 dolunca kırmızıya döner.
- **Bildirimler:** %65'te, %85'te, bu hızla yetmeyecekse ve limit yenilenince. Her biri ayrı ayrı kapatılabilir.
- **Modele göre token kullanımı:** Limit haftası, bugün, son 5 saat, 7 gün ya da 30 gün için toplam token ve her modelin payı. Girdi, çıktı ve önbellek ayrıntısı toplamın üzerine gelince görünür.
- **Grafikler:** Haftalık limitin gün gün seyri ve son 7 günün token grafiği.
- **Fable uyarısı:** Bir Claude Code sohbeti Fable ile çalışırken üst barda mor bir etiket çıkar. İsterseniz Fable'ın kendi haftalık limitini de izleyebilirsiniz.
- **Masaüstü widget'ı**, açık ve koyu görünüm, Türkçe ve İngilizce arayüz.

| Renk değiştiren uyarı | Modele göre token |
|---|---|
| ![Claude limiti doldukça sarı ve kırmızıya dönen Mac üst barı](docs/app-store/ekran/tr/2-renkli-uyari.png) | ![Claude Code token kullanımının modellere göre dağılımı](docs/app-store/ekran/tr/4-modeller-gunduz.png) |

## Gizlilik: limiti nereden biliyor

Limitly yalnız Mac'inizdeki kayıtları, yalnız sizin seçtiğiniz klasörlerden okur.

- **Token:** Claude Code (`~/.claude`) ve Codex (`~/.codex`) kayıtları. claude.ai sohbetleri ve başka bilgisayarlar dahil değildir.
- **Claude limiti:** Claude Code'un durum satırına verdiği resmî `rate_limits` bilgisi ve isteğe bağlı arka plan güncellemesi.
- **Codex limiti:** Codex'in her yanıtla birlikte kaydettiği limit bilgisi.
- Sohbet içeriği saklanmaz, gösterilmez, gönderilmez. Reklam, analiz ve izleme yoktur.
- **İsteğe bağlı arka plan güncellemesi:** Kurarsanız 15, 30 ya da 60 dakikada bir kendi Claude Code'unuza tek kelimelik bir soru sorulur. Bu istek sizin hesabınızla Anthropic'e gider ve çok az token harcar.

## Kurulum

macOS 14 veya üstü ile Claude Code ya da Codex gerekir. Uygulama şimdilik kaynak koddan derlenir: yukarıdaki [Getting started](#getting-started) komutlarını çalıştırın, Xcode'da **Mac** şemasını ve uygulama ile widget için kendi geliştirici takımınızı seçin. Sonra üst bardan:

1. **Limitly'yi kur**'a tıklayıp `.claude` klasörünü seçin.
2. Codex kullanıyorsanız `.codex` klasörünü de seçin.
3. Claude limitini bağlamak için kurulum komutunu kopyalayıp Terminal'e yapıştırın. Komut önce `settings.json` dosyasını yedekler, varsa kendi durum satırınızı korur.

Uygulamayı silmeden önce **Ayarlar → Claude Code'dan tamamen kaldır** ile kurulumu geri alabilirsiniz.

---

## Development

| Folder | Contents |
|---|---|
| `apple/` | Swift app and widget for Mac, plus the iPhone/iPad widget preview |
| `src/` | Earlier Electron version (Windows system tray) |
| `scripts/` | Status line and background refresh scripts, icon and benchmark tools |

```bash
# Mac (run inside apple/, after xcodegen)
xcodebuild -project LimitJar.xcodeproj -scheme Mac -derivedDataPath build/mac test

# Electron
npm install
npm start
npm test
npm run dist:win   # unsigned Windows x64 .zip in dist/
```

[Privacy policy](https://www.sedatonat.com/app-privacy) · [Support](https://www.sedatonat.com/app-contact)

© 2026 Sedat Onat. Limitly is an independent app and is not affiliated with Anthropic or OpenAI. Claude and Claude Code are trademarks of Anthropic; ChatGPT and Codex are trademarks of OpenAI.
