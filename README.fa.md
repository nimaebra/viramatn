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

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-editor-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-editor-light.png" />
  <img alt="نمای ویرایشگر ویرامتن در حالت روشن و تیره" src="docs/assets/hero-editor-light.png" width="760" />
</picture>

</div>

---

<div dir="rtl">

## <a id="ویژگیهای-کلیدی"></a>✨ ویژگی‌های کلیدی

- **⚡ نرمال‌ساز آنی و آفلاین فارسی (۰ توکن، کمتر از ۵ میلی‌ثانیه):**
  - تبدیل حروف عربی (`ي`/`ى` ← `ی`، `ك` ← `ک`، `ۀ` ← `ه‌ی`) و حذف کشیده و کاراکترهای مزاحم بدون دستکاری `ئ`.
  - **موتور هوشمند نیم‌فاصله (`\u{200C}`):** پیشوندهای `می‌` / `نمی‌`، پسوندهای `ها`، `های`، `تر`، `ترین`، `ام`، `ای`، `اش`، `مان`، `تان`، `شان`، `گر`، `گان` و واژه‌های مرکب رایج، همراه با جلوگیری از خطا در عباراتی مانند «می ناب» یا «ای دوست».
  - اصلاح علائم نگارشی فارسی (`،`، `؛`، `؟`، `«»`) و فاصله‌گذاری استاندارد اطراف علائم.
  - تبدیل هوشمند اعداد (`0-9` ↔ `۰-۹` و `1,250.5` ↔ `۱٬۲۵۰٫۵`) با حفظ خودکار URLها، ایمیل‌ها، مسیر فایل‌ها، کدها، نسخه‌ها و شناسه‌های فنی مثل `SwiftUI`، `GPT-4o` و `UTF-8`.
- **🎭 کنترل دقیق لحن، ضمیر و تعارف (هوش مصنوعی BYOK و محلی):**
  - چهار لحن اصلی: **محاوره‌ای** (`⌘1`)، **صمیمی** (`⌘2`)، **رسمی** (`⌘3`) و **اداری** (`⌘4`).
  - انتخاب سطح خطاب (**تو** / **شما** / **محترمانه — بفرمایید**) و میزان تعارف (**ساده و مستقیم** / **متعادل** / **مؤدبانه و با تعارف**).
  - دکمه‌های سریع: **غلط‌گیری** (بدون بازنویسی)، **روان‌تر** و **کوتاه‌تر**. گزینهٔ **فقط آفلاین** در منوی ⋯ مصرف توکن را صفر نگه می‌دارد.
  - با انتخاب متن فارسی، یک دکمهٔ کوچک کنار آن دیده می‌شود. تا روی آن کلیک نکنید یا میان‌بر را نزنید، هیچ درخواستی به هوش مصنوعی فرستاده نمی‌شود و متن ناتمام هم هرگز جایگزین متن شما نمی‌شود.
  - **نوار دستور دلخواه (`⌘L`):** اجرای هر دستور آزاد (خلاصه، تغییر لحن، نکات کلیدی یا ویرایش زنجیره‌ای) و **تولید متن از صفر** در حالت یادداشت سریع (Scratchpad).
- **🔀 نمایشگر تفاوت کلمه‌به‌کلمهٔ راست‌به‌چپ (RTL + BiDi Diff):**
  - حفظ چیدمان صحیح عبارات انگلیسی، URL و کد در دل جملات فارسی با ایزوله‌سازی استاندارد BiDi.
- **🔒 حریم خصوصی کامل و بدون سرور واسط:**
  - ذخیرهٔ امن تمام کلیدهای API در **macOS Keychain** — بدون تله‌متری و همراه با کش داخلی و محافظ بودجهٔ روزانه.
- **🔄 بررسی خودکار نسخه‌های جدید:**
  - همگام با **GitHub Releases** برای اطلاع‌رسانی سریع و دانلود مستقیم آخرین فایل `.dmg`.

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

1. فایل **`ViraMatn-1.2.0-macOS.dmg`** را از صفحهٔ [**آخرین نسخه در GitHub Releases**](https://github.com/nimaebra/viramatn/releases/latest) دانلود کنید.
2. فایل `.dmg` را باز کرده و **ViraMatn.app** را به پوشهٔ **Applications** بکشید.
3. **نکتهٔ اولین اجرا (Gatekeeper):** از آنجا که برنامه متن‌باز است و با امضای Ad-Hoc منتشر می‌شود، macOS در اولین اجرا جلوی باز شدن آن را می‌گیرد و پیغام می‌دهد که نتوانسته برنامه یا سازنده‌اش را تأیید کند. کافی است برای هر نسخه‌ای که دانلود می‌کنید یک بار اجازه دهید:
   - **در macOS 15 و بالاتر:** برنامهٔ **ViraMatn.app** را باز کنید و در پیغام هشدار **Done** را بزنید (نه **Move to Trash**). سپس به `System Settings → Privacy & Security` بروید، تا بخش **Security** پایین بیایید، کنار نام ViraMatn روی **Open Anyway** بزنید و تأیید کنید.
   - **در macOS 14:** روی **ViraMatn.app** راست‌کلیک کنید ← **Open** را بزنید ← دوباره **Open** را تأیید کنید.
   - **روش ترمینال (همهٔ نسخه‌ها):**
     ```bash
     xattr -cr /Applications/ViraMatn.app
     ```
4. در اولین اجرا، دسترسی **Accessibility** را در `System Settings → Privacy & Security → Accessibility` فعال کنید تا ویرامتن بتواند متن انتخاب‌شده را ببیند و پس از تأیید شما جایگزین کند.

---

### <a id="افزونه-مرورگر"></a>۲. نصب افزونهٔ Chrome / Edge / Brave (مک، ویندوز و لینوکس)

1. فایل **`ViraMatn-Extension-1.2.0.zip`** را از [**GitHub Releases**](https://github.com/nimaebra/viramatn/releases/latest) دانلود و از حالت فشرده خارج کنید.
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
