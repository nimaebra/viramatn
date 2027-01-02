<div align="center">

<a href="https://github.com/nimaebra/viramatn">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/banner-light.svg" />
    <img alt="ویرامتن — دستیار هوشمند نگارش فارسی" src="docs/assets/banner-light.svg" width="100%" />
  </picture>
</a>

<br />
<br />

<p>
  <a href="https://github.com/nimaebra/viramatn/releases/latest">
    <img src="https://img.shields.io/github/v/release/nimaebra/viramatn?style=for-the-badge&color=0D9488&labelColor=0F172A&logo=apple&logoColor=white" alt="آخرین نسخه" />
  </a>
  <a href="https://github.com/nimaebra/viramatn/actions/workflows/ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/nimaebra/viramatn/ci.yml?branch=main&style=for-the-badge&label=CI&labelColor=0F172A&logo=githubactions&logoColor=white" alt="وضعیت CI" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B%20(Apple%20Silicon%20%26%20Intel)-0F766E?style=for-the-badge&labelColor=0F172A&logo=macos&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Chrome%20%7C%20Edge%20%7C%20Brave-Manifest%20V3-4F46E5?style=for-the-badge&labelColor=0F172A&logo=googlechrome&logoColor=white" alt="افزونه کروم" />
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/nimaebra/viramatn?style=for-the-badge&color=059669&labelColor=0F172A" alt="مجوز MIT" />
  </a>
</p>

<p>
  <a href="#ویژگیهای-کلیدی">ویژگی‌ها</a> ·
  <a href="#تصاویر-برنامه">تصاویر</a> ·
  <a href="#نصب-و-راهاندازی">نصب</a> ·
  <a href="#کلید-شما">کلید API شما</a> ·
  <a href="#هوش-مصنوعی-رایگان-و-آفلاین">هوش مصنوعی رایگان و Ollama</a> ·
  <a href="#افزونه-مرورگر">افزونه مرورگر</a> ·
  <a href="#میانبرهای-صفحهکلید">میان‌برها</a> ·
  <a href="CONTRIBUTING.md">مشارکت</a> ·
  <a href="README.md"><strong>🇬🇧 English README</strong></a>
</p>

</div>

---

<div dir="rtl">

# ویرامتن (ViraMatn)

**دستیار هوشمند نگارش فارسی برای macOS و مرورگر — سبک، متن‌باز، محرمانه و بدون نیاز به اشتراک**

**ویرامتن** یک برنامهٔ بومی نوار منو (Menu Bar) برای macOS ۱۴ به بالا (Apple Silicon و Intel) است که با یک میان‌بر سراسری (`⌥⇧Space`) متن فارسی یا دوزبانهٔ انتخاب‌شده در هر برنامه‌ای را دریافت می‌کند، در کمتر از **۵ میلی‌ثانیه** به‌صورت آفلاین نرمال‌سازی می‌کند و در صورت اتصال کلید API دلخواه شما (ذخیره‌شده در Keychain مک) یا **Ollama محلی**، لحن، ضمیر و تعارف آن را با پیش‌نمایش دقیق تغییرات کلمه‌به‌کلمه (RTL + BiDi Diff) بازنویسی کرده و با کلید `Enter` در همان جای قبلی جایگزین می‌کند.

</div>

<div align="center">

<img alt="ویرامتن یک پیام فارسی را در TextEdit اصلاح می‌کند: اول اصلاح‌های آفلاین دیده می‌شود، بعد بازنویسی هوش مصنوعی می‌رسد و جای متن را می‌گیرد" src="docs/assets/demo.gif" width="860" />

<p dir="rtl"><sub><em>ضبط‌شده از خود برنامهٔ مک. پاسخ هوش مصنوعی از پیش آماده شده تا ضبط به کلید API نیاز نداشته باشد. <a href="docs/assets/demo.mp4">تماشای ویدئو</a>.</em></sub></p>

</div>

---

<div dir="rtl">

## <a id="ویژگیهای-کلیدی"></a>✨ ویژگی‌های کلیدی

- **اصلاح آفلاین در چند میلی‌ثانیه، بدون مصرف توکن.** نیم‌فاصله، حروف عربی، نشانه‌گذاری و رقم‌ها روی دستگاه خودتان اصلاح می‌شوند. نشانی‌های وب، ایمیل، کد و نام‌هایی مثل `GPT-4o` دست نمی‌خورند.
- **بازنویسی با لحن درست.** چهار لحن (`⌘1` تا `⌘4`)، سه سطح خطاب و سه میزان تعارف، به‌علاوهٔ **غلط‌گیری**، **روان‌تر** و **کوتاه‌تر**. با `⌘L` هم می‌توانید دستور خودتان را بنویسید.
- **همهٔ تغییرها را اول می‌بینید.** واژه‌های حذف‌شده و اضافه‌شده در خود متن مشخص‌اند و ترتیب عبارت‌های انگلیسی و لینک‌ها به هم نمی‌ریزد.
- **جزئیات ازقلم‌افتاده گوشزد می‌شود.** اگر در بازنویسی عدد، لینک، ایمیل یا نام لاتینی جا بیفتد، ویرامتن پیش از جایگزینی آن را نام می‌برد. این بررسی روی دستگاه خودتان انجام می‌شود.
- **همان‌جا که می‌نویسید کار می‌کند.** در هر برنامهٔ مک متن فارسی را انتخاب کنید و روی دکمهٔ کوچک کنار آن بزنید، یا `⌥⇧Space` را فشار دهید. `Enter` نتیجه را سر جایش می‌گذارد.
- **در مرورگر هم همین است.** قواعد، دستورها، رنگ‌ها و حرکت‌های افزونهٔ Chrome، Edge و Brave با برنامهٔ مک یکی است.
- **متن شما خصوصی می‌ماند.** نه حساب کاربری لازم است، نه تله‌متری هست و نه سروری در میان.

---

## <a id="کلید-شما"></a>🔑 کلید API شما چطور مصرف می‌شود؟

کلید پولی فقط وقتی باید خرج کند که خودتان خواسته باشید:

- **هیچ‌چیز خودبه‌خود فرستاده نمی‌شود.** انتخاب متن هوش مصنوعی را صدا نمی‌زند و اصلاح آفلاین توکنی مصرف نمی‌کند.
- **سقف روزانه.** در برنامه و افزونه، سقف پیش‌فرض ۱۰۰٬۰۰۰ توکن در روز است. ویرامتن با رسیدن به سقف می‌ایستد و می‌پرسد، و فقط با تأیید شما ادامه می‌دهد. این عدد در تنظیمات عوض می‌شود.
- **شمارش درست.** مصرف امروز در تنظیمات دیده می‌شود. اگر مدل پشتیبان وسط کار جای مدل اول را بگیرد، مصرف هر دو حساب می‌شود. مدل‌های محلی Ollama در این شمارش نیستند.
- **برای یک پاسخ دو بار پول نمی‌دهید.** درخواست تکراری از حافظه پاسخ می‌گیرد و چند تغییر سریعِ لحن یک درخواست می‌شود.
- **پاسخ نصفه نمی‌ماند.** سقف طول پاسخ با متن شما بزرگ می‌شود. اگر باز هم پاسخی قطع شود، تا نخواهید دوباره فرستاده نمی‌شود و آن وقت هم جای بیشتری می‌گیرد.
- **کلید امن می‌ماند.** برنامهٔ مک کلید را در Keychain نگه می‌دارد و افزونه در حافظهٔ افزونهٔ مرورگر، که صفحه‌های وب به آن دسترسی ندارند. کلید هرگز به نشانی رمزنگاری‌نشدهٔ `http://` فرستاده نمی‌شود، مگر روی رایانهٔ خودتان.

درخواست‌ها مستقیم از دستگاه شما به سرویسی می‌روند که انتخاب کرده‌اید.

</div>

---

## <a id="تصاویر-برنامه"></a>🎨 نمای روشن و تیره (Light & Dark Mode)

<div align="center">

<table>
  <tr>
    <td align="center" width="50%">
      <strong>تغییرات و دستور دلخواه</strong><br />
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/diff-mode-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/assets/diff-mode-light.png" />
        <img alt="نمای Diff ویرامتن" src="docs/assets/diff-mode-light.png" width="100%" />
      </picture>
    </td>
    <td align="center" width="50%">
      <strong>تنظیمات اصلی: ارائه‌دهنده، لحن و انتخاب متن</strong><br />
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/settings-ai-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/assets/settings-ai-light.png" />
        <img alt="تنظیمات هوش مصنوعی ویرامتن" src="docs/assets/settings-ai-light.png" width="100%" />
      </picture>
    </td>
  </tr>
</table>

</div>

---

<div dir="rtl">

## <a id="نصب-و-راهاندازی"></a>📥 نصب و راه‌اندازی

### ۱. نصب روی macOS (نسخهٔ Universal برای Apple Silicon و Intel)

1. فایل **`ViraMatn-1.3.0-macOS.dmg`** را از صفحهٔ [**آخرین نسخه در GitHub Releases**](https://github.com/nimaebra/viramatn/releases/latest) دانلود کنید.
2. فایل `.dmg` را باز کرده و **ViraMatn.app** را به پوشهٔ **Applications** بکشید.
3. **نکتهٔ اولین اجرا (Gatekeeper):** از آنجا که برنامه متن‌باز است و با امضای Ad-Hoc منتشر می‌شود، macOS در اولین اجرا جلوی باز شدن آن را می‌گیرد و پیغام می‌دهد که نتوانسته برنامه یا سازنده‌اش را تأیید کند. کافی است برای هر نسخه‌ای که دانلود می‌کنید یک بار اجازه دهید:
   - **در macOS 15 و بالاتر:** برنامهٔ **ViraMatn.app** را باز کنید و در پیغام هشدار **Done** را بزنید (نه **Move to Trash**). سپس به `System Settings → Privacy & Security` بروید، تا بخش **Security** پایین بیایید، کنار نام ViraMatn روی **Open Anyway** بزنید و تأیید کنید.
   - **در macOS 14:** روی **ViraMatn.app** راست‌کلیک کنید ← **Open** را بزنید ← دوباره **Open** را تأیید کنید.
   - **روش ترمینال (همهٔ نسخه‌ها):**
     ```bash
     xattr -cr /Applications/ViraMatn.app
     ```
4. به ویرامتن اجازه دهید متن را بخواند و جایگزین کند. در `System Settings → Privacy & Security`:
   - **macOS 27.3 و بالاتر:** بخش **System & App Protection Override** را باز کنید، روی **+** بزنید و ViraMatn را انتخاب کنید. بعد **Choose Apps** را بزنید و برنامه‌هایی را که در آن‌ها می‌نویسید اضافه کنید. هر کدام را روی **Always** بگذارید، وگرنه مک هر چند وقت یک بار دوباره می‌پرسد. لازم نیست دسترسی کل مک را بدهید.
   - **macOS 27.0 تا 27.2:** در بخش **Device Control and Data Access**، ViraMatn را روشن کنید.
   - **macOS 14 تا 26:** در بخش **Accessibility**، ViraMatn را روشن کنید.

---

### <a id="افزونه-مرورگر"></a>۲. نصب افزونهٔ Chrome / Edge / Brave (مک، ویندوز و لینوکس)

1. فایل **`ViraMatn-Extension-1.3.0.zip`** را از [**GitHub Releases**](https://github.com/nimaebra/viramatn/releases/latest) دانلود و از حالت فشرده خارج کنید.
2. در مرورگر نشانی `chrome://extensions` (یا `edge://extensions` / `brave://extensions`) را باز کنید.
3. گزینهٔ **Developer mode** را روشن کنید.
4. روی **Load unpacked** کلیک کرده و پوشهٔ استخراج‌شده را انتخاب نمایید.
5. در هر صفحهٔ وب با میان‌بر `Alt+Shift+E`، منوی راست‌کلیک (*ویرایش با ویرامتن*) یا نشانگر شناور کنار کادرهای متن از ویرامتن استفاده کنید.

---

## <a id="هوش-مصنوعی-رایگان-و-آفلاین"></a>🤖 اتصال به هوش مصنوعی رایگان یا کاملاً آفلاین

| سرویس‌دهنده | هزینه / حریم خصوصی | مدل پیشنهادی | لینک دریافت کلید |
| :--- | :--- | :--- | :--- |
| **Google Gemini** | دارای سهمیهٔ رایگان | `gemini-3.5-flash-lite` | [Google AI Studio](https://aistudio.google.com/apikey) |
| **Groq** | رایگان و بسیار سریع | `openai/gpt-oss-120b` | [Groq Console](https://console.groq.com/keys) |
| **OpenRouter** | پشتیبانی از مدل‌های `:free` | `google/gemma-4-31b-it:free` | [OpenRouter](https://openrouter.ai/keys) |
| **DeepSeek** | اقتصادی | `deepseek-flash` | [DeepSeek Platform](https://platform.deepseek.com/api_keys) |
| **Ollama (محلی)** | **۱۰۰٪ آفلاین روی مک شما** | `qwen2.5:7b` / `gemma3:12b` | [ollama.com](https://ollama.com/download) |

> **نکته:** بدون هیچ کلید API نیز نرمال‌ساز آفلاین ویرامتن به‌صورت کامل و آنی کار می‌کند!

---

## <a id="میانبرهای-صفحهکلید"></a>⌨️ میان‌برهای صفحه‌کلید

- `⌥⇧Space` (قابل تغییر): باز کردن کارت برای متن انتخاب‌شده (یا کارت خالی، اگر متنی انتخاب نشده باشد)
- `Enter` / `⌘Enter`: جایگزینی متن در جای قبلی و بازگرداندن کلیپ‌بورد
- `⌘C`: کپی متن اصلاح‌شده
- `⌘R`: پاسخ تازه از هوش مصنوعی
- `⌘D`: جابه‌جایی بین تغییرات، متن نهایی و هر دو
- `⌘1` تا `⌘4`: تغییر لحن (**محاوره‌ای**، **صمیمی**، **رسمی**، **اداری**)
- `⌘L`: نوشتن دستور دلخواه (با `↑` / `↓` برای یادآوری دستورهای قبلی)
- `Esc`: بستن کارت

---

## 🤝 مشارکت و مجوز

برای آشنایی با ساختار اشتراکی `shared/`، تست‌های تطابق و نحوهٔ ارسال Pull Request فایل [CONTRIBUTING.md](CONTRIBUTING.md) و برای جزئیات انتشار نسخه‌ها [RELEASING.md](RELEASING.md) را ببینید.

منتشرشده تحت مجوز **MIT** — [LICENSE](LICENSE).

</div>
