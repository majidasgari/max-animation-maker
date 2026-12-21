# ممیزی امنیتی نسخهٔ ۱.۰.۰ (`SECURITY_AUDIT_1.0.0.md`)

- **تاریخ:** ۱۴۰۵/۰۹/۳۰ (`2026-12-21`)
- **دامنه:** کد `src/`، `addons/` (به‌ویژه Humanizer)، `tools/`، `project.godot`، `export_presets.cfg`، بسته‌های `dist/` و اسناد امنیتی/لایسنس
- **مدل تهدید:** ابزار دسکتاپ محلی تک‌کاربره؛ کلاینت‌های `MCP` روی `127.0.0.1`؛ سرویس‌های بیرونی اختیاری `Flash LLM`/`TTS`/`Cloud`؛ دارایی‌های پروژه و پلاگین‌های شخص‌ثالث
- **مبنای پذیرش:** `make test` و `make check` (۱۲ فایل تست، خروجی `make check`: `0 تخلف، 1 هشدار`؛ هشدار فقط نبود `package.json` برای بررسی دستورهای npm)
- **بسته‌های بررسی‌شده:** لینوکس واقعاً اجرا و smoke شد؛ ویندوز و `macOS` واقعاً export شدند اما روی سیستم‌عامل خودشان اجرا نشدند.

## خلاصهٔ اجرایی

هیچ مسیر اجرای کد دلخواه، `eval` یا `shell_exec` در `MCP` پیدا نشد. سرور محلی فقط روی `127.0.0.1` بایند می‌شود و توکن `Bearer` اختیاری دارد. در این ممیزی چند نقص واقعی پیدا و رفع شد: نبود سقف اندازهٔ بدنه/هدر درخواست‌های `MCP`، اعمال‌نشدن اسکیمای ابزارها در `call_tool` (امکان عبور فیلد ناشناخته مثل `external_file`)، `Path Traversal` در حذف کاراکتر، امکان ارسال کلید `LLM` روی `HTTP` غیرمحلی، کامل‌نبودن پاک‌سازی لاگ‌های تودرتو، مقایسهٔ غیرثابت‌زمان توکن، و چند ریسک اجرای فرآیند/بسته‌بندی. همه با تست یا smoke واقعی پوشش داده شدند.

ریسک‌های باقی‌مانده عمدتاً از جنس مدل اعتماد محلی هستند: `HTTP` بدون `TLS` روی loopback (استثنای پذیرفته‌شده)، ذخیرهٔ کلیدها به‌صورت متن در `user://studio_settings.cfg`، اعتماد به باینری‌های سیستمی `ffmpeg`/`espeak-ng`/`python3` و باینری‌های پیکربندی‌شده توسط خود کاربر (`piper`). این موارد در بخش «ریسک‌های باقی‌مانده» ثبت شده‌اند.

## چک‌لیست و شاهد

### ۱) بایند انحصاری `127.0.0.1` و احراز هویت اختیاری

- `MCPSecurityGuard.validate_bind_host()` فقط `127.0.0.1` را می‌پذیرد و `MCPHttpServer.start_server()` پیش از listen آن را بررسی می‌کند؛ در غیر این صورت خطا برمی‌گرداند.
- `MCPSecurityGuard.check_auth()` هدر `Authorization: Bearer` را بررسی می‌کند و مقایسه با توکن ذخیره‌شده اکنون ثابت‌زمان (`_constant_time_equal`) است.
- توکن اختیاری از **Settings → AI & MCP** قابل تنظیم است و در `user://studio_settings.cfg` می‌ماند.
- شاهد تست: `tests/unit/test_mcp_server.gd` (رد `0.0.0.0`، پذیرش `127.0.0.1`، رد/پذیرش توکن) و `tests/unit/test_phase6_critic_profiles.gd` (مقایسهٔ ثابت‌زمان غیرمستقیم از طریق پذیرش/رد توکن موجود و تست‌های سرور).
- محدودیت: `HTTP` بدون `TLS` روی loopback مطابق `AGENTS.md` پذیرفته شده است؛ اگر توکن خالی باشد هر فرآیند محلی می‌تواند متصل شود.

### ۲) محدودیت نرخ، اندازهٔ هدر و بدنه

- `MCPSecurityGuard.check_rate_limit()` سقف پیش‌فرض `60` درخواست در دقیقه دارد؛ تست فاز ۶ عبور از سقف را بررسی می‌کند.
- `MCPHttpServer` اکنون `MAX_HEADER_BYTES = 16KB`، `MAX_REQUEST_BODY_BYTES = 1MB` و `MAX_ACTIVE_PEERS = 64` دارد.
- `_try_parse_http_request()` هدر بزرگ را با `431`، `Content-Length` بزرگ را با `413`، `Content-Length` منفی/تکراری و `Transfer-Encoding` را با `400` رد می‌کند. بافر بیش از سقف در `poll_once()` نیز با `413` بسته می‌شود.
- شاهد تست: بخش HTTP در `tests/unit/test_phase6_critic_profiles.gd` (413، 431، duplicate Content-Length، chunked و درخواست معتبر).
- محدودیت: شمارندهٔ نرخ سراسری برای یک نمونهٔ سرور است، نه per-client؛ چون سرور فقط loopback است ریسک پایین است.

### ۳) `Path Traversal` و مسیرهای فایل

- `ProjectSerializer.is_safe_path()` ریشهٔ مجاز، `..`، `\` و NUL را کنترل می‌کند و در ذخیره/بازیابی پروژه، رندر، TTS، لوکیشن/overlay، کش Poly Haven و کتابخانهٔ ابری استفاده می‌شود.
- `CharacterRecipeSchema.is_safe_id()` شناسهٔ کاراکتر را به `[a-z0-9_]` محدود می‌کند؛ `CharacterEngine.delete_character()` پیش از حذف `is_safe_id()` و `ProjectSerializer.is_safe_path()` را بررسی می‌کند. پیش از این، شناسهٔ حاوی `../` می‌توانست به مسیر خارج از `user://characters/` اشاره کند.
- `LocationCatalog._is_safe_overlay_id()` شناسهٔ overlay را محدود می‌کند و `AssetCache.is_safe_id()`/`AssetCache._entry_path_is_safe()` مسیرهای کتابخانه را کنترل می‌کنند.
- ورودی `asset_id` کاتالوگ و شناسهٔ Poly Haven فقط الگوی امن دارند. مسیرهای include در Poly Haven از `..`، مسیر مطلق و backslash محافظت می‌شوند.
- شاهد تست: `test_project_serializer.gd`، `test_phase4_layout_catalog.gd`، `test_phase5_cloud.gd`، و تست‌های `delete_character`/`CharacterRecipeSchema`/`audio_cache_path` در فایل فاز ۶ و فایل‌های قبلی.
- استثنا: `CharacterEngine.import_external_model(path)` مسیر انتخاب‌شده توسط کاربر را از دیالوگ فایل سیستم می‌پذیرد؛ این یک قابلیت محلی و UI-only است و از `MCP` قابل فراخوانی نیست.

### ۴) اعتبارسنجی JSON/اسکیما و `valid_values`

- `MCPSecurityGuard.validate_tool_arguments()` پیش از هر ابزار، اسکیمای `inputSchema` را بررسی می‌کند: نوع، `required`، `enum`، `minimum`/`maximum`/`exclusiveMinimum`، `minLength`/`maxLength`، `minItems`/`maxItems`، `pattern`، `oneOf` و `additionalProperties: false`.
- `MCPToolRegistry.call_tool()` این اعتبارسنجی را روی هر ۱۵ ابزار اجرا می‌کند. فیلدهای ناشناخته (مثلاً `external_file` در `create_or_update_character`) رد می‌شوند و ابزارهای تخصصی همچنان `valid_values` غنی برمی‌گردانند.
- `MCPHttpServer` بدنهٔ غیر-JSON را با خطای JSON-RPC `-32700` رد می‌کند. `tools/call` فقط آرگومان‌های دیکشنری را می‌پذیرد.
- شاهد تست: `tests/unit/test_phase6_critic_profiles.gd` (فیلد ناشناخته، نوع اشتباه، enum اشتباه با `valid_values` و ورودی معتبر) و تست‌های `valid_values` فازهای ۲ تا ۵.
- `get_mcp_tools()` برای سازگاری همان ۹ ابزار قدیمی را نگه می‌دارد؛ `get_all_mcp_tools()` ۱۵ ابزار را برمی‌گرداند و سرور/ایجنت از آن استفاده می‌کنند.

### ۵) نبود اجرای کد/شل دلخواه

- هیچ ابزار `MCP` برای `eval`، اجرای `GDScript` یا `shell` وجود ندارد. `ALLOWED_TOOLS` شامل `shell_exec`/`eval_gdscript` نیست.
- نقاط `OS.execute*` محدود و ثابت‌اند:
  - `AudioTTSManager`: `espeak-ng` با آرگومان‌های ثابت و متن از `stdin`؛ `piper` با متن از `stdin`؛ `OS.execute` برای probe.
  - `VideoExporter`: `ffmpeg` با آرگومان‌های ساخته‌شده در کد و مسیرهای بررسی‌شده؛ `OS.execute_with_pipe` برای ارسال فریم خام.
  - `AssetCatalog`: `python3`/`STUDIO_PYTHON` با `tools/catalog/catalog_cli.py` ثابت و ورودی JSON از فایل موقت.
- `ProjectSerializer.is_safe_process_argument()` کاراکترهای shell/metacharacters را از مسیرهای خروجی، مسیرهای صوتی، نام voice، `STUDIO_FFMPEG`، `STUDIO_PYTHON` و `piper_command`/`piper_model` دور می‌کند. متن TTS و پارامترهای کاتالوگ هرگز به‌عنوان argv مستقیم کاربر استفاده نمی‌شوند.
- `piper` و `STUDIO_PYTHON`/`STUDIO_FFMPEG` توسط کاربر محلی در تنظیمات/محیط انتخاب می‌شوند؛ `MCP` امکان تغییر آن‌ها را ندارد. این یک تصمیم اعتماد محلی است.
- شاهد تست: تست‌های تزریق فاز ۴، تست `piper` با متاکاراکتر در فاز ۶، و تست‌های رندر/TTS فاز ۳.

### ۶) عدم نشت کلیدها

- `.env` و `.env.*` در `.gitignore` هستند؛ فقط `.env.example` با مقدار خالی نگهداری می‌شود. جست‌وجوی مخزن در این ممیزی کلید واقعی پیدا نکرد.
- کلید `LLM` فقط در هدر `Authorization` ارسال می‌شود. `OpenAICompatibleLLMClient` اکنون آدرس غیرمحلی `http://` را رد می‌کند (فقط `https://` یا loopback) و پاسخ بزرگ‌تر از `8MB` را نمی‌پذیرد.
- TTS ابری و Cloud API نیز کلید را فقط در هدر می‌فرستند، آدرس `https`/loopback را الزام می‌کنند و در پیام‌های خطا/خروجی ابزارها کلید را برنمی‌گردانند.
- `MCPSecurityGuard.sanitize_for_log()` اکنون به‌صورت بازگشتی دیکشنری‌ها و آرایه‌ها را پاک‌سازی می‌کند.
- `export_presets.cfg` فایل `.env`/`.env.*` و پوشه‌های `tests`/`docs` را از بسته حذف می‌کند. `.env` در بستهٔ نهایی وجود ندارد.
- شاهد تست: `test_mcp_server.gd` (redact کلید) و فاز ۶ (redact تودرتو، سیاست URL و رد `chat_completion` روی HTTP غیرمحلی).
- ریسک باقی‌مانده: کلیدها در `user://studio_settings.cfg` به‌صورت متن و با مجوز فایل کاربر ذخیره می‌شوند؛ از Keychain/OS Secret Store استفاده نشده است.

### ۷) سقف اندازهٔ پاسخ/دانلود

- TTS ابری: `MAX_RESPONSE_BYTES = 32MB` و timeout `15s`.
- Poly Haven: پاسخ JSON `8MB`، هر فایل/شامل `80MB`، timeout `15s`؛ دانلودها فقط از دامنه‌های مجاز.
- Cloud API: پاسخ JSON حداکثر دو برابر سقف دانلود؛ payloadهای base64/دانلود حداکثر `max_download_mb` (پیش‌فرض `80MB`).
- Visual Critic: خروجی JPEG `512x288`، کیفیت `0.70`، سقف `512KB`؛ ورودی `review` نیز از نظر اندازه و امضای JPEG بررسی می‌شود.
- `MCPHttpServer`: سقف هدر `16KB` و بدنه `1MB` (جدید در این فاز).
- `OpenAICompatibleLLMClient`: سقف پاسخ `8MB` (جدید در این فاز).
- شاهد تست: فایل‌های فاز ۳/۴/۵ و تست snapshot/HTTP فاز ۶.
- محدودیت: `HTTPRequest` گودال پاسخ را پیش از بررسی `8MB` در حافظه بافر می‌کند؛ این سقف از پردازش/مصرف بیشتر جلوگیری می‌کند اما جایگزین محدودیت شبکه‌ای سطح پایین نیست.

### ۸) خاموش‌بودن پیش‌فرض Cloud/Visual Critic و تأیید هزینه

- `[cloud] enabled=false` پیش‌فرض است و `StageDirector` پیش از هر تماس، خاموشی را بررسی می‌کند. بدون تطبیق دقیق `confirm_cost_usd` با برآورد، درخواست تولیدی ارسال نمی‌شود.
- `[visual_critic] enabled=false` پیش‌فرض است. در حالت خاموش `VisualCritic.review()` بدون تماس شبکه `skipped` برمی‌گرداند؛ چک‌باکس تنظیمات پیش‌فرض خاموش است و تست UI این را تأیید می‌کند.
- Visual Critic فقط سه ابزار کارگردانی را می‌بیند/اجرا می‌کند و حداکثر دو دور اصلاح دارد؛ ابزار غیرمجاز رد و ثبت می‌شود.
- شاهد تست: `test_phase5_cloud.gd` (خاموشی/تأیید/کش/هزینه) و `test_phase6_critic_profiles.gd` (disabled بدون تماس، محدودیت ابزار، حداکثر ۲ دور).

### ۹) ورودی‌های نامعتبر ابزارها

- علاوه بر اعتبارسنجی اسکیما، ابزارها خطاهای معنایی خود را با `valid_values` برمی‌گردانند (لوکیشن، لنگر، Beat، اکشن، شات، رزولوشن، کیفیت، Emotion و غیره).
- `render_video` مسیر خروجی و نام فایل را قبل از ساخت job بررسی می‌کند و در `headless` خطای روشن می‌دهد.
- `capture_viewport_snapshot` در `headless` یا نبود ویوپورت `ok:false` با پیام روشن می‌دهد و کرش نمی‌کند.
- شاهد تست: فاز ۲/۳/۴/۵ و بخش MCP فاز ۶.

### ۱۰) لایسنس و منبع دارایی‌ها

- `addons/LICENSES.json` شامل Humanizer (`AGPL-3.0` با استثنای تأییدشدهٔ کاربر)، `godot-vrm` (`MIT`)، `Godot-MToon-Shader` (`MIT`)، دارایی‌های `CC0` MakeHuman، نمونهٔ `Godette_vrm_v4.vrm` (`CC-BY-3.0`)، لندمارک‌ها/حرکت‌ها/صدای رویه‌ای `CC0`، کیت `CC0`، کاتالوگ `CC0` و ابزارهای اجرایی `FFmpeg`/`espeak-ng` است.
- Poly Haven فقط در زمان اجرا و با مجوز `CC0-1.0` دانلود می‌شود و در مخزن نیست. دارایی جدیدی در فاز ۶ اضافه نشد.
- `THIRD_PARTY_NOTICES.md` برای اطلاع‌رسانی مجوز موتور Godot، Humanizer، FFmpeg/espeak و Python اضافه و در بسته‌های انتشار کپی شد.
- **یافتهٔ باقی‌مانده:** مخزن فایل `LICENSE` سطح پروژه ندارد و مجوز خود کد پروژه مشخص نیست؛ مالک باید پیش از انتشار عمومی تصمیم و فایل مجوز را اضافه کند. همچنین توزیع بستهٔ حاوی Humanizer AGPL-3.0 الزامات ارائهٔ سورس/اطلاع‌رسانی AGPL را دارد.
- **FFmpeg:** بستهٔ لینوکس `/usr/bin/ffmpeg` را کپی می‌کند که در این سیستم پویا و وابسته به کتابخانه‌های `libav*` است؛ توزیع‌کننده باید مجوز همان build را رعایت کند. بستهٔ ویندوز/`macOS` در این ماشین `ffmpeg` اختصاصی ندارد.

### ۱۱) بسته‌بندی و جداسازی

- `export_presets.cfg` سه پریست واقعی دارد و `tests/`، `docs/`، ابزارهای تولید دارایی، `.env`، zipهای خام دارایی و `dist/`/`build/` را حذف می‌کند.
- `dist/.gdignore` مانع اسکن شدن بسته‌های قبلی توسط گودال و ورود آن‌ها به PCK می‌شود. پیش از این، فایل‌های `dist` به‌اشتباه در PCK قرار می‌گرفتند.
- فایل‌های زمان اجرا (`tools/catalog/catalog_cli.py`، `assets/catalog/starter_catalog.json`، `tools/mcp_stdio_bridge/bridge.py`، پک‌های `humanizer_data/*.zip`) کنار باینری کپی می‌شوند و `AssetCatalog`/`HumanizerAPI` مسیر کنار باینری را اسکن می‌کنند؛ `OS.execute` روی مسیر `res://` داخل PCK قابل اتکا نیست.
- رفع مشکل release در Humanizer: حذف ارجاع کامپایل‌زمان به `EditorInterface` و افزودن داده‌های `addons/humanizer/data/**`؛ بدون این اصلاح، بستهٔ release در زمان اجرا خطای Parse/کرش/متریال داشت.
- شاهد واقعی: `make export-all` سه بسته را ساخت؛ smoke بستهٔ لینوکس `/health`، ۱۵ ابزار، خطای headless اسنپ‌شات و `build_room_layout` از fallback کاتالوگ را با موفقیت پاسخ داد و لاگ آن `SCRIPT ERROR`/`Parse Error`/`Compile Error` نداشت.

## یافته‌های اصلاح‌شده

| # | یافته | شدت | اصلاح | شاهد |
| --- | --- | --- | --- | --- |
| F-01 | نبود سقف اندازهٔ هدر/بدنهٔ HTTP و نبود سقف peer در سرور محلی | متوسط (DoS محلی) | `MAX_HEADER_BYTES`/`MAX_REQUEST_BODY_BYTES`/`MAX_ACTIVE_PEERS`، رد 413/431 و بستن بافر بزرگ | تست HTTP فاز ۶ |
| F-02 | اسکیمای ابزارها در `call_tool` اعمال نمی‌شد؛ فیلد ناشناخته می‌توانست از مسیر `create_or_update_character` عبور کند | متوسط | `validate_tool_arguments()` با `additionalProperties:false` و انواع/enum/بازه | تست فاز ۶ (`external_file`, نوع/enum اشتباه) |
| F-03 | `delete_character` شناسه را بدون اعتبارسنجی در مسیر فایل استفاده می‌کرد | متوسط | `is_safe_id()` + `ProjectSerializer.is_safe_path()` | تست فاز ۶ |
| F-04 | کلاینت `LLM` آدرس `http://` غیرمحلی را می‌پذیرفت و کلید را روی HTTP می‌فرستاد | متوسط | `is_allowed_endpoint_url()` و رد پیش از شبکه | تست فاز ۶ |
| F-05 | `sanitize_for_log` آرایه‌های تودرتو را پاک‌سازی نمی‌کرد | کم | پاک‌سازی بازگشتی دیکشنری/آرایه | تست فاز ۶ |
| F-06 | مقایسهٔ توکن `Bearer` ثابت‌زمان نبود | کم | `_constant_time_equal()` | تست‌های auth فاز ۱ |
| F-07 | آرگومان‌های `piper`/`STUDIO_PYTHON`/`STUDIO_FFMPEG` از نظر متاکاراکتر shell بررسی نمی‌شدند | کم/متوسط (اعتماد محلی) | `is_safe_process_argument()` در مسیرهای اجرا | تست piper فاز ۶ |
| F-08 | بستهٔ release به‌دلیل `EditorInterface` و نبود `basis.data`/پک‌های Humanizer خطای Parse/کرش/متریال می‌داد | بالا (بستهٔ غیرقابل‌اجرا) | lookup دینامیک `EditorInterface`، include داده‌های Humanizer، کپی/اسکن پک‌ها کنار باینری | export واقعی + smoke لینوکس |
| F-09 | فایل‌های `dist/` در PCK اسکن/وارد می‌شدند | کم (بهداشت بسته) | `dist/.gdignore` + `exclude_filter` برای `dist/*`/`build/*` | لاگ export نهایی بدون `res://dist/` |
| F-10 | پریست `macOS` بدون ETC2 ASTC قابل export نبود | متوسط (بسته‌بندی) | فعال‌سازی `import_etc2_astc` و `texture_format/etc2_astc` | export واقعی macOS |
| F-11 | `Content-Length` منفی/تکراری و `Transfer-Encoding` بدون کنترل بود | کم | رد با 400 در پارسر HTTP | تست فاز ۶ |

## ریسک‌های باقی‌ماندهٔ قابل‌قبول

1. **Loopback HTTP بدون TLS و توکن اختیاری:** طبق استثنای `AGENTS.md` برای کلاینت‌های دسکتاپ محلی. هر فرآیند محلی در صورت خالی‌بودن توکن می‌تواند متصل شود؛ کاربر می‌تواند توکن تنظیم کند. بایند عمومی ممنوع است.
2. **ذخیرهٔ متن کلیدها در `user://studio_settings.cfg`:** بدون Keychain/Secret Store سیستم‌عامل؛ فقط مجوز فایل کاربر محافظ است.
3. **اعتماد به باینری‌های سیستمی/پیکربندی‌شده:** `ffmpeg`، `espeak-ng`، `python3` و `piper`/`STUDIO_*` توسط کاربر محلی تأمین می‌شوند. `MCP` نمی‌تواند آن‌ها را تغییر دهد، اما یک محیط آلوده به باینری مخرب قابل اعتماد نیست.
4. **Visual Critic و Prompt Injection:** تصویر/متن می‌تواند مدل را به درخواست ابزار تحریک کند، اما ابزارها به سه ابزار کارگردانی محدود و حداکثر دو دور هستند؛ هیچ ابزار فایل/شل/شبکه در دسترس مدل نیست. در حالت فعال، اسکرین‌شات به سرویس `LLM` بیرونی ارسال می‌شود.
5. **حریم خصوصی سرویس‌های بیرونی:** در صورت فعال‌سازی Cloud/TTS ابری/Visual Critic، پرامپت‌ها/تصاویر/صدا به ارائه‌دهندهٔ انتخابی کاربر می‌رود؛ سیاست حریم خصوصی آن‌ها اعمال می‌شود.
6. **وابستگی‌های بسته:** بستهٔ لینوکس `ffmpeg` پویا را کپی می‌کند و به `libav*` سیستم وابسته است؛ بسته‌های ویندوز/`macOS` `ffmpeg` مخصوص خود را ندارند. `espeak-ng` و Python نیز باندل نمی‌شوند. برای استقلال کامل، باینری‌های استاتیک/مخصوص سیستم‌عامل باید در `tools/ffmpeg/` و کنار برنامه قرار گیرند.
7. **امضای macOS:** بستهٔ macOS امضای `codesign`/notarization ندارد و در این لینوکس فقط export/zip شده است؛ روی macOS باید Gatekeeper/امضا بررسی شود.
8. **موتور و افزونه‌های شخص‌ثالث:** آسیب‌پذیری‌های آیندهٔ Godot/Humanizer/VRM/MToon خارج از کنترل این مخزن‌اند و باید به‌روزرسانی شوند. Humanizer تحت AGPL-3.0 است و توزیع باینری آن الزامات AGPL دارد.
9. **مجوز سطح پروژه:** فایل `LICENSE` برای خود کد پروژه وجود ندارد؛ مالک باید پیش از انتشار عمومی آن را تعیین کند.
10. **بافر پاسخ `HTTPRequest`:** سقف `8MB` پس از دریافت پاسخ بررسی می‌شود؛ برای دفاع شبکه‌ای کامل باید سقف در سطح پروکسی/کلاینت اعمال شود.
11. **کاتالوگ و Python:** کاتالوگ SQLite و ساخت اتاق‌های `Layout DSL` به `python3` سیستمی وابسته‌اند؛ بستهٔ انتشار مفسر را همراه ندارد.
12. **ورودی مدل خارجی:** فایل‌های `.vrm`/`.glb` انتخاب‌شده توسط کاربر در UI با کتابخانه‌های Godot/VRM پردازش می‌شوند؛ منبع فایل باید مورد اعتماد کاربر باشد.

## تأیید نهایی

- `make test`: همهٔ ۱۲ فایل تست سبز، از جمله `tests/unit/test_phase6_critic_profiles.gd`.
- `make check`: `0 تخلف، 1 هشدار` (هشدار صرفاً نبود `package.json` برای بررسی دستورهای npm).
- `make export-all`: هر سه بسته با موفقیت ساخته شدند.
- Smoke لینوکس: `./dist/linux/run.sh --headless` با timeout عمدی؛ `/health`، `tools/list` (۱۵ ابزار)، `capture_viewport_snapshot` (خطای روشن headless) و `build_room_layout` (fallback کاتالوگ) موفق؛ بدون `SCRIPT ERROR`/`Parse Error`/`Compile Error` و بدون خطای متریال Humanizer.
- ویندوز/`macOS`: خروجی واقعی ساخته شد، اما اجرای آن‌ها روی سیستم‌عامل هدف در این محیط ممکن نبود و باید در تست پذیرش نهایی روی آن سیستم‌ها بررسی شوند.
