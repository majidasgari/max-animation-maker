# قرارداد ارائه‌دهندگان ابری فاز ۵ (`docs/CLOUD_PROVIDERS.md`)

این سند قرارداد HTTP، تنظیمات، سیاست هزینه/لایسنس و محدودیت‌های ماژول اختیاری ابری را توضیح می‌دهد. ماژول فاز ۵ **به‌صورت پیش‌فرض خاموش** است و هیچ درخواست شبکه‌ای بدون فعال‌سازی، پیکربندی کامل و تأیید صریح هزینه انجام نمی‌دهد.

## ۱. فعال‌سازی و تنظیمات

تنظیمات در بخش `[cloud]` فایل `user://studio_settings.cfg` ذخیره می‌شوند. در رابط کاربری از مسیر **Settings → Cloud (Optional)** قابل ویرایش‌اند. کلیدهای `image_api_key`، `mesh_api_key`، `rig_api_key` و `motion_api_key` به‌صورت secret نگه داشته می‌شوند و هرگز در خروجی ابزارهای `MCP`، لاگ یا پیام خطا برگردانده نمی‌شوند.

| کلید | پیش‌فرض | توضیح |
| --- | --- | --- |
| `enabled` | `false` | فعال‌سازی صریح ماژول ابری؛ تا وقتی `false` است هیچ مسیر ابری اجرا نمی‌شود. |
| `provider` | `"http"` | شناسهٔ ارائه‌دهنده؛ پیاده‌سازی پیش‌فرض `http` است. |
| `image_base_url` | `""` | آدرس پایهٔ API تصویر (OpenAI-Compatible). |
| `image_api_key` | `""` | کلید API تصویر (secret). |
| `image_model` | `""` | شناسهٔ مدل تصویر. |
| `mesh_base_url` | `""` | آدرس کامل Endpoint تبدیل تصویر به مش (Image-to-3D). |
| `mesh_api_key` | `""` | کلید API مش (secret). |
| `mesh_model` | `""` | شناسهٔ مدل mesh. |
| `rig_base_url` | `""` | آدرس کامل Endpoint اختیاری Auto-Rig. |
| `rig_api_key` | `""` | کلید API ریگ (secret، اختیاری). |
| `motion_base_url` | `""` | آدرس کامل Endpoint اختیاری Text-to-Motion. |
| `motion_api_key` | `""` | کلید API حرکت (secret). |
| `motion_model` | `""` | شناسهٔ مدل حرکت. |
| `timeout_sec` | `120` | مهلت هر اتصال/خواندن/نوشتن شبکه (۱ تا ۶۰۰ ثانیه). |
| `prop_cost_usd` | `0.05` | برآورد هزینهٔ هر Prop (دلار آمریکا)؛ منبع `configured_estimate`. |
| `motion_cost_usd` | `0.02` | برآورد هزینهٔ هر حرکت (دلار آمریکا)؛ منبع `configured_estimate`. |
| `output_license` | `"CC0-1.0"` | مجوز اعلام‌شده توسط کاربر/ارائه‌دهنده برای خروجی‌ها. |
| `max_download_mb` | `80` | سقف حجم فایل/پاسخ (۱ تا ۱۰۲۴ مگابایت). |

`is_configured()` فقط زمانی `true` است که `image_base_url`، `image_api_key`، `image_model`، `mesh_base_url`، `mesh_api_key` و `mesh_model` پر باشند و آدرس‌ها معتبر باشند. Endpointهای ریگ و حرکت جداگانه بررسی می‌شوند؛ نبود آن‌ها مانع ساخت Prop معمولی نمی‌شود اما درخواست حرکت یا Auto-Rig خطای روشن می‌دهد.

### سیاست آدرس

- آدرس‌های بیرونی باید `https://` باشند.
- `http://` فقط برای `127.0.0.1` یا `localhost` (سرویس محلی/تست) پذیرفته می‌شود.
- نام کاربری/رمز داخل URL پذیرفته نمی‌شود.
- از CDN یا دانلود از دامنهٔ ناشناس برای دارایی‌های استاندارد مخزن استفاده نمی‌شود؛ دانلود پاسخ‌ها فقط با `https://` و سقف `max_download_mb` انجام می‌گردد.

## ۲. پایپ‌لاین Prop (Text → Image → Image-to-3D → Auto-Rig اختیاری)

همهٔ تماس‌ها همگام‌اند تا فراخوانی‌های `MCP` هرگز در میانهٔ یک پایپ‌لاین پولی معلق نمانند. هدر مشترک درخواست‌ها:

```http
Content-Type: application/json
Accept: application/json
Authorization: Bearer <api_key>
```

### ۲.۱. Image API

```http
POST {image_base_url}/images/generations
```

نمونهٔ درخواست:

```json
{
  "model": "image-model-id",
  "prompt": "bronze dragon-shaped candelabra",
  "size": "1024x1024",
  "response_format": "b64_json"
}
```

پاسخ پذیرفته‌شده (OpenAI-Compatible):

```json
{
  "data": [
    { "b64_json": "<base64 image bytes>" }
  ]
}
```

یا پاسخ مبتنی بر URL:

```json
{
  "data": [
    { "url": "https://provider.example/output/abc.png" }
  ]
}
```

در حالت URL، فایل به‌صورت همگام دانلود و به base64 تبدیل می‌شود.

### ۲.۲. Image-to-3D (Mesh) API

```http
POST {mesh_base_url}
```

نمونهٔ درخواست:

```json
{
  "image_base64": "<base64 png/jpeg>",
  "format": "glb",
  "model": "mesh-model-id"
}
```

پاسخ باید یکی از این دو کلید را داشته باشد:

```json
{
  "glb_base64": "<base64 glb bytes>"
}
```

```json
{
  "glb_url": "https://provider.example/output/model.glb"
}
```

پاسخ ممکن است درون شیء `data` یا `result` هم ارائه شود. اگر پاسخ شامل `has_blendshapes` باشد، مقدار آن در متادیتا نگه داشته می‌شود.

### ۲.۳. Auto-Rig API (اختیاری)

فقط وقتی `options.auto_rig == true` و `rig_base_url` غیرخالی باشد اجرا می‌شود.

```http
POST {rig_base_url}
```

```json
{
  "glb_base64": "<base64 glb bytes>",
  "target_profile": "SkeletonProfileHumanoid"
}
```

پاسخ:

```json
{
  "glb_base64": "<base64 rigged glb bytes>",
  "has_blendshapes": false
}
```

اگر `has_blendshapes` برابر `false` باشد، هشدار شفاف زیر در `metadata.warnings`، خروجی نهایی و پیام کاربر ثبت می‌شود:

> `Model has a skeleton but no facial BlendShapes.`

اگر Auto-Rig درخواست شده باشد ولی `rig_base_url` پیکربندی نشده یا سرویس ریگ خطا بدهد، مدل بدون ریگ با هشدار مشخص برگردانده می‌شود (هیچ تلاش پولی اضافه‌ای انجام نمی‌شود).

## ۳. پایپ‌لاین Motion (Text-to-Motion)

```http
POST {motion_base_url}
```

```json
{
  "prompt": "slow ceremonial bow",
  "model": "motion-model-id",
  "format": "glb"
}
```

پاسخ پذیرفته‌شده:

```json
{
  "motion_base64": "<base64 bvh or glb bytes>",
  "format": "bvh"
}
```

یا:

```json
{
  "motion_url": "https://provider.example/output/walk.bvh",
  "format": "bvh"
}
```

چند نام‌گذاری سازگار نیز پشتیبانی می‌شود: `motion_b64`، `bvh_base64`/`bvh_url`، `glb_base64`/`glb_url`. اگر `format` نیامده باشد از نام کلید یا پسوند فایل حدس زده می‌شود. فرمت‌های مجاز `bvh` و `glb` هستند.

حرکت تولیدشده پیش از پذیرش با `MotionLibrary.map_to_humanoid` روی نام استخوان‌های استاندارد `SkeletonProfileHumanoid` نگاشت می‌شود. برای فایل‌های GLB وجود `AnimationPlayer` و برای BVH نام‌های قابل‌نگاشت (مانند `Hips`/`Spine`/`Head` یا پیشوندهای رایج `mixamorig`) الزامی است؛ در غیر این صورت خطای شفاف همراه با فهرست نام‌های موجود برگردانده می‌شود. مسیر ترک‌های خروجی به‌صورت پیش‌فرض `Skeleton3D:<Bone>` است و با گزینهٔ `skeleton_path` می‌توان آن را با مسیر اسکلت هدف سازگار کرد.

## ۴. قانون Library-First، کش دائمی و تأیید هزینه

جریان ثابت `StageDirector.create_cloud_asset` و `generate_cloud_motion`:

1. اگر ماژول خاموش باشد، خطای روشن `Cloud module is disabled...` با `disabled: true` برمی‌گردد و هیچ تماس ارائه‌دهنده‌ای رخ نمی‌دهد.
2. برای Prop ابتدا کاتالوگ محلی (`AssetCatalog.search` با فیلترهای `style` و `max_size`) جست‌وجو می‌شود. در صورت یافتن دارایی محلی، همان بدون هزینه در لوکیشن Layout قرار می‌گیرد و خروجی `via: "local_catalog"` است. دارایی‌های ابریِ قبلاً ساخته‌شده از این مرحله کنار گذاشته می‌شوند تا مسیر کش گزارش شود.
3. سپس کش دائمی (`user://library/index.json`) با فینگرپرینت زیر جست‌وجو می‌شود:

   `sha256 کوتاه (۱۶ نویسهٔ اول) از "kind|query.strip_edges().to_lower()|style|auto_rig"`

   در صورت یافتن، فایل بدون هزینه استفاده می‌شود و خروجی `via: "cache"` است.
4. در غیر این صورت `estimate_prop_cost` / `estimate_motion_cost` صدا زده می‌شود. اگر `confirm_cost_usd` نیامده باشد یا اختلاف آن با تخمین بیشتر از `0.000001` باشد، فقط `{ok: false, needs_confirmation: true, estimated_cost_usd, currency, message}` برمی‌گردد و **هیچ تماس تولیدی انجام نمی‌شود**.
5. تنها پس از تطبیق دقیق `confirm_cost_usd` فراخوانی تولید انجام می‌شود. خروجی GLB/حرکت در کتابخانهٔ دائمی ذخیره، متادیتا ثبت و Prop از مسیر `CommandBus` (دستور `search_and_place_prop` موجود با Undo/Redo) در لوکیشن Layout قرار می‌گیرد.

### ساختار کتابخانه

```text
user://library/
├── index.json                              # { "schema_version": "1.0", "entries": { "<id>": {...} } }
├── assets/<entry_id>/model.glb
└── motions/<entry_id>/motion.<bvh|glb>
```

هر ورودی شامل `id, kind, name, query, provider, style, license, source, path, format, bounding_box, metadata, cost_usd, created_at, usage_count` است. `mark_used` با هر بار استفاده، `usage_count` و `last_used_at` را افزایش می‌دهد. نوشتن `index.json` اتمیک است (فایل موقت + جایگزینی) و همهٔ مسیرها با `ProjectSerializer.is_safe_path` زیر `user://library/` بررسی می‌شوند. دارایی‌های ابری پس از ثبت در کاتالوگ با برچسب `cloud` مشخص می‌شوند تا در فراخوانی‌های بعدی از مسیر کش استفاده شود.

## ۵. برآورد هزینه

| عملیات | منبع تخمین | مقدار پیش‌فرض |
| --- | --- | --- |
| ساخت Prop | `prop_cost_usd` با `source: "configured_estimate"` | `0.05 USD` |
| ساخت حرکت | `motion_cost_usd` با `source: "configured_estimate"` | `0.02 USD` |

این مقادیر تخمین‌های محلیِ قابل‌تنظیم‌اند و جای صورتحساب واقعی ارائه‌دهنده را نمی‌گیرند. هیچ فراخوانی پولی بدون `confirm_cost_usd` هم‌ارز تخمین انجام نمی‌شود. `MCP` نیز فقط با `source: "cloud"` یا وجود `confirm_cost_usd` وارد این مسیر می‌شود؛ ورودی‌های محلی/`auto` بدون تغییر کار می‌کنند.

## ۶. سیاست لایسنس خروجی

- مجوز خروجی از `output_license` (اعلام‌شده توسط کاربر/ارائه‌دهنده) در `metadata.license`، ورودی کتابخانه و کاتالوگ ثبت می‌شود. پیش‌فرض `CC0-1.0` است.
- منبع (`metadata.source`) و شناسهٔ ارائه‌دهنده در متادیتا و کاتالوگ ذخیره می‌شود.
- اگر ارائه‌دهنده لایسنس اعلام نکند، مقدار `UNSPECIFIED` ثبت می‌شود و نباید به‌عنوان مجوز آزاد فرض شود.
- پیش از استفادهٔ تجاری، کاربر باید شرایط لایسنس سرویس ارائه‌دهنده و اعلام خودش را بررسی کند. ماژول هیچ ادعای حقوقی دربارهٔ خروجی سرویس‌های ثالث نمی‌کند.

## ۷. حریم خصوصی، امنیت و محدودیت‌ها

- **خاموشی پیش‌فرض:** بخش `cloud` به‌صورت پیش‌فرض `enabled=false` است. ماژول خاموش هیچ تماسی با شبکه نمی‌گیرد و رفتار فازهای ۱ تا ۴ را تغییر نمی‌دهد.
- **بدون تماس بی‌تأیید:** بدون آدرس/کلید پیکربندی‌شده و بدون `confirm_cost_usd` هیچ درخواست پولی ارسال نمی‌شود.
- **محرمانگی کلید:** کلیدها فقط در `user://studio_settings.cfg` (بیرون مخزن) و در هدر `Authorization` استفاده می‌شوند؛ در URL، نتیجهٔ ابزار، متادیتای کتابخانه یا لاگ نوشته نمی‌شوند.
- **سقف حجم و زمان:** پاسخ‌های JSON تا دو برابر سقف دانلود و فایل‌های دودویی (شامل payloadهای base64) تا `max_download_mb` محدودند. هر اتصال/خواندن مهلت `timeout_sec` دارد و خطاهای شبکه/HTTP/JSON با پیام روشن برمی‌گردند.
- **Path Traversal:** مسیر خروجی ارائه‌دهنده و مقصد کتابخانه با بررسی مسیر امن مدیریت می‌شود؛ فایل‌ها فقط زیر `user://library/` و `user://cloud_cache/` نوشته می‌شوند.
- **همگامی:** تماس‌ها همگام‌اند تا قرارداد `MCP` ساده بماند. در نتیجه، تصاویر/meshهای بزرگ ممکن است چند ثانیه رابط را نگه دارند؛ این محدودیت عمدی برای سازگاری با ابزارهای موجود است.
- **محدودیت نگاشت حرکت:** نگاشت BVH بر اساس نام استخوان‌ها و الگوهای رایج (`mixamorig`, `Bip01`, `LeftUpLeg` و ...) است. اسکلت‌هایی با نام‌گذاری ناشناس یا سلسله‌مراتب غیرانسان‌نما خطای شفاف می‌دهند. نگاشت GLB فرض می‌کند انیمیشن‌ها از `AnimationPlayer` با ترک‌های استخوانی استاندارد استخراج شده‌اند و ترک‌های غیرقابل‌نگاشت را حذف می‌کند.
- **بدون Blender:** هیچ مرحله‌ای از این پایپ‌لاین به `Blender`، GPU سنگین یا ابزار بیرونی محلی وابسته نیست؛ پردازش پس از دریافت فایل در Godot انجام می‌شود.
- **بدون تضمین دسترسی:** سرویس‌های ثالث ممکن است قرارداد را تغییر دهند یا در دسترس نباشند؛ تنظیمات امکان اتصال به Endpointهای سازگار را می‌دهد. این پیاده‌سازی یک قرارداد عمومی است و به سرویس تجاری خاصی قفل نیست.

## ۸. نمونهٔ پیکربندی برای سرویس‌های سازگار

```ini
[cloud]
enabled=false
provider="http"
image_base_url="https://image-provider.example/v1"
image_api_key=""
image_model="image-model-id"
mesh_base_url="https://mesh-provider.example/v1/generate"
mesh_api_key=""
mesh_model="mesh-model-id"
rig_base_url="https://rig-provider.example/v1/rig"
rig_api_key=""
motion_base_url="https://motion-provider.example/v1/generate"
motion_api_key=""
motion_model="motion-model-id"
timeout_sec=120.0
prop_cost_usd=0.05
motion_cost_usd=0.02
output_license="CC0-1.0"
max_download_mb=80.0
```

فقط نام فیلدها و قرارداد JSON بخش‌های قبل مهم‌اند؛ می‌توان آدرس‌ها را به هر سرویس سازگار (از جمله سرویس‌های میزبانی‌شدهٔ مدل‌های باز یا API داخلی روی `127.0.0.1`) تغییر داد. مقادیر خالی را در مخزن ذخیره نکنید و کلیدهای واقعی را فقط در تنظیمات محلی کاربر وارد کنید.
