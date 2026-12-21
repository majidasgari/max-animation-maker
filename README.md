# Max Animation Maker

استودیوی دسکتاپ مستقل و اوپن‌سورس برای ساخت انیمیشن سه‌بعدی با کمک هوش مصنوعی و پروتکل `MCP`، مبتنی بر موتور `Godot` و بدون هیچ وابستگی زمان اجرا به `Blender`.

## وضعیت پروژه

پروژه در پایان **فاز ۶** قرار دارد: کاراکترساز پارامتریک، موتور کارگردانی معنایی صحنه، تایم‌لاین کارتی/صدا/خروجی `MP4`، لوکیشن‌سازی با `Layout DSL` و کاتالوگ `SQLite`، ماژول اختیاری `Cloud API`، حلقهٔ بازخورد بصری اختیاری (`Visual Critic`)، پروفایل‌های عملکرد لپ‌تاپ و بسته‌بندی مستقل برای لینوکس/ویندوز/`macOS` پیاده‌سازی و با تست‌های خودکار و smoke واقعی بستهٔ لینوکس تأیید شده‌اند. جزئیات پذیرش در [PROGRESS.md](PROGRESS.md) و [docs/MASTER_PLAN.md](docs/MASTER_PLAN.md) آمده است.

## پیش‌نیازها

برای **اجرا از منبع**:

- `Godot Engine 4.7.2` (نام باینری در این سیستم `godot4` است؛ در `Makefile` با متغیر `GODOT` قابل تغییر است)
- `Python 3` برای کاتالوگ `SQLite`، ساخت اتاق‌های `Layout DSL` و ابزارهای `tools/catalog`
- `FFmpeg` برای خروجی `MP4` و میکس صدا
- `espeak-ng` برای بک‌اند پیش‌فرض گفتار محلی روی CPU (برای بک‌اندهای اختیاری `piper` یا سرویس گفتار سازگار OpenAI لازم نیست)
- یک کلید `API` از یک مدل `Flash` سازگار با OpenAI (فقط برای چت هوش مصنوعی و `Visual Critic`؛ ساخت کاراکتر/صحنه، رندر و خروجی `MP4` بدون آن هم کار می‌کند)

برای **اجرای بستهٔ آماده** (`dist/`) نیازی به نصب `Godot` یا `Blender` نیست. `Python 3` برای کاتالوگ/اتاق‌های `Layout DSL` و `espeak-ng` برای گفتار محلی همچنان ابزارهای سیستمی هستند. `FFmpeg` در بستهٔ لینوکس همراه شده است؛ برای ویندوز و `macOS` فایل اجرایی مناسب سیستم‌عامل را کنار برنامه قرار دهید یا `FFmpeg` را نصب کنید.

> **نکتهٔ بستهٔ لینوکس:** اگر `/usr/bin/ffmpeg` سیستم استفاده شود، فایل کپی‌شده یک باینری پویا (`dynamic`) است و به کتابخانه‌های `libav*` سیستم وابسته می‌ماند. برای بستهٔ کاملاً مستقل، یک `ffmpeg` استاتیک را در `tools/ffmpeg/ffmpeg` قرار دهید و سپس بیلد را دوباره اجرا کنید. اسکریپت بیلد ابتدا همین مسیر را ترجیح می‌دهد.

## اجرا از منبع

```bash
make import       # ایمپورت منابع Godot (اولین بار یا پس از افزودن دارایی)
make test         # اجرای همهٔ تست‌های هدلس
make check        # بررسی استاندارد AGENTS.md و اجرای تست‌ها
make run          # اجرای برنامه با رندرر Mobile
make run-compat   # اجرای برنامه با رندرر Compatibility
make editor       # باز کردن پروژه در ویرایشگر Godot
```

## اجرا از بستهٔ آماده

### لینوکس

```bash
tar -xzf dist/MaxAnimationMaker-linux-x86_64.tar.gz
cd linux
./run.sh
```

یا مستقیم:

```bash
./dist/linux/MaxAnimationMaker.x86_64
```

فایل `MaxAnimationMaker.desktop` برای افزودن به منوی دسکتاپ آماده است. پوشهٔ بسته شامل `ffmpeg`، پک‌های `CC0` هوومانیزر (`humanizer_data/*.zip`)، `tools/catalog/catalog_cli.py`، `assets/catalog/starter_catalog.json` و `tools/mcp_stdio_bridge/bridge.py` است تا کاتالوگ/اتاق‌های تولیدی، کاراکترها و پل `MCP` در اجرای بسته هم کار کنند. به همین دلیل حجم بستهٔ نهایی حدود `191MB` است.

### ویندوز

```powershell
Expand-Archive dist\MaxAnimationMaker-windows-x86_64.zip -DestinationPath .
cd windows
.\MaxAnimationMaker.exe
```

اگر `ffmpeg.exe` یا `espeak-ng` روی سیستم نیست، `ffmpeg.exe` را کنار `MaxAnimationMaker.exe` قرار دهید و `espeak-ng` را نصب کنید (یا در تنظیمات از بک‌اند گفتار دیگری استفاده کنید). بستهٔ ویندوز در این مخزن `ffmpeg.exe` ندارد مگر آنکه فایل آن در `tools/ffmpeg/ffmpeg.exe` موجود باشد.

### macOS

`dist/macos/MaxAnimationMaker.zip` را باز کنید و `Max Animation Maker.app` را اجرا کنید. این بسته پک‌های `humanizer_data/*.zip` و فایل‌های کمکی کاتالوگ/پل را داخل `Contents/MacOS/` دارد. این بسته امضای `codesign`/notarization ندارد؛ در صورت نیاز از **System Settings → Privacy & Security** اجازهٔ اجرا بدهید. برای خروجی `MP4` و گفتار محلی، `ffmpeg` و `espeak-ng` را نصب کنید یا `ffmpeg` را در `Max Animation Maker.app/Contents/MacOS/` قرار دهید. `Python 3` برای کاتالوگ/ساخت اتاق لازم است.

## ساخت بسته‌های انتشار

```bash
make export-linux    # dist/linux + dist/MaxAnimationMaker-linux-x86_64.tar.gz
make export-windows  # dist/windows + dist/MaxAnimationMaker-windows-x86_64.zip
make export-macos    # dist/macos/MaxAnimationMaker.zip
make export-all      # هر سه پلتفرم
```

اسکریپت `tools/build_release.sh` از `godot4 --headless --export-release` استفاده می‌کند و فایل‌های کمکی زمان اجرا (`catalog_cli.py`، `starter_catalog.json`، `bridge.py`) را کنار باینری کپی می‌کند. `export_presets.cfg` شامل سه پریست `Linux`، `Windows Desktop` و `macOS` است؛ `tests/`، `docs/` و ابزارهای تولید دارایی از بسته حذف می‌شوند. برای بیلد ویندوز/macOS در این ماشین، export templateهای رسمی `4.7.2.stable` لازم‌اند.

## اتصال کلاینت‌های MCP

برنامه پس از اجرا یک سرور محلی `MCP Streamable HTTP` روی `127.0.0.1` و پورت پیش‌فرض `18765` اجرا می‌کند:

- آدرس `MCP`: `http://127.0.0.1:18765/mcp`
- بررسی سلامت: `http://127.0.0.1:18765/health`
- بایند سرور همیشه `127.0.0.1` است و روی آدرس عمومی شبکه گوش نمی‌دهد.
- در **Settings → AI & MCP** می‌توان پورت را تغییر داد و یک توکن `Bearer` اختیاری تنظیم کرد. اگر توکن خالی باشد، فقط کلاینت‌های محلی همان دستگاه بدون احراز هویت متصل می‌شوند. اگر توکن تنظیم شود، همهٔ درخواست‌های `POST /mcp` باید هدر `Authorization: Bearer <token>` داشته باشند.

### کلاینت‌های HTTP

اگر کلاینت `MCP` شما اتصال مستقیم HTTP را پشتیبانی می‌کند، آدرس `http://127.0.0.1:18765/mcp` را ثبت کنید. برای کلاینت‌هایی که فقط `stdio` پشتیبانی می‌کنند، از پل پایتونی استفاده کنید:

```json
{
  "mcpServers": {
    "max-animation-maker": {
      "command": "python3",
      "args": ["/path/to/max-animation-maker/tools/mcp_stdio_bridge/bridge.py"],
      "env": {
        "MCP_PORT": "18765",
        "MCP_AUTH_TOKEN": ""
      }
    }
  }
}
```

در بستهٔ آماده، مسیر `bridge.py` کنار باینری یا داخل `Max Animation Maker.app/Contents/MacOS/tools/mcp_stdio_bridge/` قرار دارد. برای توکن اختیاری، همان مقدار تنظیمات برنامه را در `MCP_AUTH_TOKEN` بگذارید.

### فهرست ۱۵ ابزار

| # | ابزار | کاربرد |
| --- | --- | --- |
| ۱ | `list_character_catalog` | فهرست اسلایدرها، لباس‌ها، موها و کاراکترهای ذخیره‌شده |
| ۲ | `create_or_update_character` | ویرایش کاراکتر فعال (بدن، صورت، رنگ، لباس، بیان) از مسیر Undo/Redo |
| ۳ | `preview_character` | پیش‌نمایش حرکت/حالت چهره روی کاراکتر فعال |
| ۴ | `save_character` | ذخیرهٔ Character Recipe در کتابخانه |
| ۵ | `undo_last_action` | Undo/Redo آخرین عملیات |
| ۶ | `list_locations_and_actions` | فهرست لوکیشن‌ها، اکشن‌ها، شات‌ها، حرکات دوربین و صحنهٔ جاری |
| ۷ | `setup_scene` | انتخاب لوکیشن، نورپردازی و کست |
| ۸ | `add_or_update_beat` | ساخت/ویرایش Beat با اکشن‌ها، لنگرها، نگاه و بیان |
| ۹ | `set_camera_shot` | تنظیم شات/حرکت دوربین یک Beat |
| ۱۰ | `add_dialogue` | افزودن دیالوگ، ساخت صوت کش‌شده و لب‌خوانی |
| ۱۱ | `reorder_or_delete_beat` | جابه‌جایی یا حذف Beat |
| ۱۲ | `render_video` | شروع/پیگیری رندر `MP4` (همگام برای شروع، job پس‌زمینه برای رندر) |
| ۱۳ | `build_room_layout` | ساخت لوکیشن از `Layout DSL` و کیت `CC0` |
| ۱۴ | `search_and_place_prop` | جست‌وجوی کتابخانه‌محور و جای‌گذاری شیء (با مسیر اختیاری ابری و تأیید هزینه) |
| ۱۵ | `capture_viewport_snapshot` | گرفتن اسکرین‌شات فشردهٔ `512x288` از ویوپورت صحنه برای بازبینی بصری |

`capture_viewport_snapshot` در حالت `headless` خطای روشن «Viewport snapshot requires the desktop app window (no display in headless mode).» برمی‌گرداند. ورودی‌های ابزارها پیش از اجرا با اسکیمای `JSON` اعتبارسنجی می‌شوند و خطاها در صورت امکان `valid_values` را برمی‌گردانند. `call_tool` همچنان کاملاً همگام است.

### ریسورس‌ها

چهار ریسورس اصلی طرح:

- `studio://scene/summary` — خلاصهٔ فشردهٔ صحنه، بازیگران، لنگرها و Beatها
- `studio://characters/library` — فهرست کاراکترهای ذخیره‌شده
- `studio://locations/current/anchors` — لنگرهای فعلی با وضعیت اشغال
- `studio://project/cost` — مصرف توکن و برآورد هزینهٔ جلسه

ریسورس تکمیلی موجود در کد:

- `studio://character/current` — Character Recipe فعال

## تنظیم کلید مدل Flash

در **Settings → AI & MCP** این سه مقدار را وارد کنید:

- `Base URL` سازگار با OpenAI (پیش‌فرض `https://api.deepseek.com/v1`)
- `API Key`
- `Model` (مثلاً یک مدل `Flash` سازگار با OpenAI)

کلیدها در `user://studio_settings.cfg` همین دستگاه ذخیره می‌شوند و در مخزن گیت نگهداری نمی‌شوند. کلاینت `LLM` فقط `https://` را می‌پذیرد و `http://` فقط برای `localhost`/`127.0.0.1` مجاز است. در صورت وجود فایل `.env` در ریشهٔ پروژه (که در `.gitignore` است) مقادیر خالی آن می‌توانند پیش‌فرض باشند؛ `.env` هرگز در بستهٔ انتشار قرار نمی‌گیرد.

## گفتار محلی و اختیاری (TTS)

- بک‌اند پیش‌فرض: `espeak-ng` محلی روی CPU با کش در `user://audio_cache/`.
- بک‌اند اختیاری محلی: `piper` با تنظیم مسیر فرمان و مدل `.onnx` در **Settings → Text-to-Speech**.
- بک‌اند اختیاری ابری: سرویس `/audio/speech` سازگار با OpenAI با کلید و مدل در همان بخش. آدرس باید `https://` باشد (`http://` فقط برای loopback) و پاسخ حداکثر `32MB` پذیرفته می‌شود.

## خروجی MP4

در حالت **Stage** دکمهٔ `Export MP4` سکانس را به‌صورت فریم‌به‌فریم (بدون drop شدن فریم) رندر می‌کند. رزولوشن `720p`/`1080p`، نرخ `24`/`30` فریم و کیفیت `draft`/`standard`/`high` در دسترس است و خروجی زیر `user://renders/` ذخیره می‌شود. رندر به پنجرهٔ دسکتاپ نیاز دارد؛ در `headless` خطای روشن برمی‌گرداند. در شروع رندر پروفایل `Export Quality` و در پایان (موفق یا خطا) پروفایل `Live Preview` روی ویوپورت/محیط/خورشید اعمال می‌شود.

## پروفایل‌های عملکرد

در **Settings → Critic & Performance**:

- `Live Preview (Laptop Friendly)`: مقیاس داخلی `0.85`، `MSAA` خاموش، `FXAA` خاموش، سایه‌های سبک (`18m`، `PSSM 2`)، بدون `SSAO`/`Glow`/`Volumetric Fog` و مه کم‌هزینه.
- `Export Quality`: مقیاس `1.0`، `MSAA 4x`، `FXAA`، سایه‌های `45m` و `PSSM 4`، `Glow` روشن و `SSAO` در رندررهایی که پشتیبانی می‌کنند (`Forward+`/`Compatibility`). در رندرر `Mobile` گودال `4.7`، `SSAO` پشتیبانی نمی‌شود و برای جلوگیری از هشدار موتور، به‌صورت خودکار اعمال نمی‌شود؛ مقدار درخواستی در تنظیمات پروفایل حفظ می‌شود.

## Visual Critic اختیاری

- در **Settings → Critic & Performance** چک‌باکس `Enable Visual Critic (max 2 retries)` به‌صورت پیش‌فرض خاموش است.
- در حالت روشن، دکمهٔ `Visual Critic` در نوار بالای **Stage** اسکرین‌شات `512x288` با `JPEG` را به مدل `Flash` پیکربندی‌شده می‌فرستد و حداکثر دو دور اصلاح انجام می‌دهد.
- مدل فقط می‌تواند سه ابزار کارگردانی را صدا بزند: `set_camera_shot`، `add_or_update_beat` و `list_locations_and_actions`. ابزارهای غیرمجاز رد می‌شوند و در نتیجه گزارش می‌شوند.
- اگر گزینه خاموش باشد هیچ تماس شبکه‌ای انجام نمی‌شود. اگر کلید/مدل پیکربندی نشده باشد خطای روشن برمی‌گردد. در `headless` گرفتن اسکرین‌شات خطای روشن می‌دهد.
- در سطح کد، `DirectorAgent.run_visual_critic(beat_id)` همین جریان را اجرا می‌کند و `StageDirector.capture_viewport_snapshot()` تصویر را برمی‌گرداند. مصرف توکن از کلاینت `LLM` به‌صورت خودکار ثبت می‌شود.

## ماژول ابری اختیاری

- در حالت پیش‌فرض (`[cloud] enabled=false` در `user://studio_settings.cfg`) هیچ فعالیت شبکه‌ای یا هزینه‌ای رخ نمی‌دهد.
- برای فعال‌سازی، در **Settings → Cloud (Optional)** کلیدها/آدرس‌ها/مدل‌های سرویس‌های تصویر، Image-to-3D، Auto-Rig و Text-to-Motion را وارد کنید.
- جریان همیشه **Library-First** است: ابتدا کاتالوگ محلی و کتابخانهٔ دائمی `user://library/`، سپس نمایش هزینهٔ تقریبی و تأیید صریح با `confirm_cost_usd`، و در نهایت تولید و ذخیرهٔ دائمی.
- قرارداد کامل Endpointها، نمونه‌های JSON، سیاست لایسنس و محدودیت‌ها در [docs/CLOUD_PROVIDERS.md](docs/CLOUD_PROVIDERS.md) آمده است.

## امنیت

- سرور `MCP` فقط روی `127.0.0.1` گوش می‌دهد؛ توکن `Bearer` اختیاری است.
- محدودیت نرخ `60` درخواست در دقیقه، سقف هدر `16KB` و بدنهٔ درخواست `1MB` برای سرور محلی اعمال می‌شود.
- اجرای کد دلخواه یا دستور شل از طریق `MCP` ممنوع است؛ فقط باینری‌های ثابت/پیکربندی‌شدهٔ `ffmpeg`، `espeak-ng`/`piper` و اسکریپت ثابت کاتالوگ با آرگومان‌های معتبر فراخوانی می‌شوند.
- مسیرهای فایل با `Path Traversal` محدود می‌شوند و خروجی `snapshot` سقف `512KB` دارد.
- جزئیات کامل ممیزی، یافته‌ها و ریسک‌های باقی‌مانده در [SECURITY_AUDIT_1.0.0.md](SECURITY_AUDIT_1.0.0.md) و قواعد ضد‌رگرسیون در [security_guides.md](security_guides.md) آمده است.

## مستندات کلیدی

- [docs/MASTER_PLAN.md](docs/MASTER_PLAN.md) — طرح جامع فنی و نقشهٔ فازهای ۰ تا ۶
- [PROGRESS.md](PROGRESS.md) — وضعیت فازها، تصمیم‌ها و نتایج پذیرش
- [FEATURES.md](FEATURES.md) — مرجع غیرفنی قابلیت‌های محصول
- [features-log.md](features-log.md) — تاریخ‌نگار توسعه
- [security_guides.md](security_guides.md) — قواعد امنیتی
- [SECURITY_AUDIT_1.0.0.md](SECURITY_AUDIT_1.0.0.md) — ممیزی امنیتی نسخهٔ ۱.۰.۰
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) — اطلاع‌رسانی مجوز اجزای شخص‌ثالث
- [docs/CLOUD_PROVIDERS.md](docs/CLOUD_PROVIDERS.md) — قرارداد ماژول ابری اختیاری
- [AGENTS.md](AGENTS.md) — راهنمای توسعه و مرزهای مخزن
