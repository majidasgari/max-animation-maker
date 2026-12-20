# وضعیت پیشرفت پروژه (`PROGRESS.md`)

مرجع اصلی نقشه‌ی راه: [docs/MASTER_PLAN.md](file:///data/Codes/max/max-animation-maker/docs/MASTER_PLAN.md)

## محیط راه‌اندازی و تصمیم‌های پایه

- **تاریخ راه‌اندازی:** `1405-09-29` (`2026-12-20`)
- **ابزارهای تأییدشده روی سیستم:**
  - `godot4`: `4.7.2.stable.official.ed1daf0bf` (مسیردهی با متغیر `GODOT ?= godot4` در `Makefile`)
  - `python3`: `3.14.4`
  - `ffmpeg`: `8.0.1`
- **تصمیم پایه:** پروژه به‌عنوان ابزار مستقل و شخصی راه‌اندازی شد؛ رندرر پیش‌فرض `mobile` است و اجرای `gl_compatibility` از طریق `make run-compat` پشتیبانی می‌شود.

---

## فهرست فازها

### راه‌اندازی اولیه (Initialization)
- [x] کپی سند مادر به `docs/MASTER_PLAN.md`
- [x] ایجاد ساختار پوشه‌ها و فایل‌های راهنما (`AGENTS.md`، `FEATURES.md`، `features-log.md`، `security_guides.md`، `README.md`)
- [x] ایجاد پروژهٔ حداقلی قابل اجرای `Godot 4.7` و تست دودتست هدلس (`tests/unit/test_bootstrap.gd`)
- [x] پاس کردن `make import`، `make test` و `make check`

### فاز ۰: اسپایک فنی کاراکترساز و هستهٔ دستورات
- [x] نصب و تأیید `NitroxNova/humanizer` + `MakeHuman Targets` و بسته‌ی پایهٔ `CC0` (`Skin_Generator.zip`، `System_BodyParts.zip`، `System_Clothes.zip`)
- [x] نصب و تأیید `V-Sekai/godot-vrm` + `Godot-MToon-Shader`
- [x] پیاده‌سازی اسکلت `src/core/` (`studio_command.gd`، `command_bus.gd`، `undo_redo_manager.gd`، `project_serializer.gd`، `studio_core.gd`)
- [x] ۲ صحنهٔ دودتست (`Humanizer` + `VRM`) در `src/ui/phase0/` و تست‌های هدلس (`test_command_bus.gd`، `test_project_serializer.gd`، `test_phase0_humanizer.gd`، `test_phase0_vrm_runtime.gd`)
- [x] تأیید نهایی `Go / No-Go` توسط کاربر روی اجرای زندهٔ دسکتاپ (تأیید ورود به فاز ۱ همراه با ارتقای کامل رابط کاربری به تم مدرن)

**یادداشت فنی فاز ۰ (`Godot 4.7.2`):**
- در `addons/humanizer/scripts/resources/human_config.gd` (خطوط ۷۴–۷۸)، دسترسی مستقیم `texture_overlays.albedo` روی دیکشنری تایپ‌شده `Dictionary[String, HumanizerOverlay]` هنگام نبود کلید `albedo` در `Godot 4.7.2` خطای زمان اجرا می‌داد؛ با بررسی `has("albedo")` ایمن‌سازی شد.
- نمونهٔ `Godette_vrm_v4.vrm` با مجوز `CC-BY-3.0` صرفاً برای دودتست رانتایم `VRM` در فاز ۰ اضافه شد و در `addons/LICENSES.json` ثبت گردید.

### فاز ۱: اپلیکیشن مستقل `Character Studio` (سبک `BG3`) + `MCP` و مدل `Flash`
- [x] طراحی تم تیرهٔ مدرن استودیویی (`src/ui/theme/studio_theme.gd`) و آیکون‌های برداری محلی (`assets/icons/*.svg`)
- [x] پیاده‌سازی `Character Engine` (`src/character/`: `recipe_schema.gd`، `humanizer_adapter.gd`، `vrm_adapter.gd`، `rig_normalizer.gd`، `character_engine.gd`) و ۴ کاراکتر پیش‌فرض در `assets/starter_characters/`
- [x] رابط کاربری `Character Studio` (۶ تب دسته‌بندی با آکاردئون‌های تاشو و جست‌وجوی مو/لباس، ۵ پیش‌تنظیم اندام زن/مرد، ۶۳ اسلایدر بدن و صورت، مردمک چشم + اسلایدر `Pupil Size`، ۲۸ مدل مو و بیش از ۸۰ لباس/پیراهن/کفش/عینک/اکسسوری `CC0`، دوربین نرم، ۵ حرکت، ۵ احساس چهره، گالری، `Randomize`، `Undo/Redo` و ایمپورت `.vrm`/`.glb`)
- [x] سرور محلی `MCP` (`127.0.0.1`، ۵ ابزار معنایی، `MCPResources`، `MCPSecurityGuard`) + پل `stdio` (`tools/mcp_stdio_bridge/bridge.py`) + کلاینت `OpenAI-Compatible` و پنل چت داخلی با شمارندهٔ هزینه
- [x] تست‌های خودکار `test_character_engine.gd` و `test_mcp_server.gd`

**یادداشت فنی فاز ۱:**
- در `addons/humanizer/scripts/resources/humanizer_material.gd` پشتیبانی از بافت‌های توکار (`::`) بسته‌های `CC0` و در `addons/humanizer/scripts/services/viewport_textures.gd` محافظت `headless` برای جلوگیری از قفل شدن `frame_post_draw` در تست‌های خودکار اضافه شد.

### فاز ۲: لندمارک‌های پیش‌فرض + موتور کارگردانی معنایی با `MCP`
- [ ] بسته‌ی لندمارک‌های `CC0` با `NavMesh` و `Semantic Anchors`
- [ ] کتابخانهٔ انیمیشن پایه روی `SkeletonProfileHumanoid`
- [ ] موتور کارگردانی (`action_executor.gd`، `camera_director.gd`) و ابزارهای `MCP` کارگردانی

### فاز ۳: رابط کاربری `3DMM`، صدا/لب‌خوانی و خروجی `MP4` مستقل (نسخهٔ ۱.۰)
- [ ] تایم‌لاین فیلمنامه‌ای (`Beat-based Timeline UI`) و ویرایش دستی `Smart Snap`
- [ ] موتور `TTS` (محلی CPU + آداپتور API اختیاری) و `lipsync_driver.gd`
- [ ] خروجی قطعی `MP4` با `FFmpeg` باندل‌شده و پنل تنظیمات/هزینه

### فاز ۴: لوکیشن‌سازی هوشمند با مدل `Flash` و کتابخانه‌های آزاد (`CC0`)
- [ ] `Layout DSL` + `Spatial Constraint Solver`
- [ ] کاتالوگ `SQLite` و کلاینت `Poly Haven` + ویرایشگر ۱کلیکهٔ `Anchor`

### فاز ۵: خلق نامحدود با `Cloud API` (اختیاری و کش‌محور)
- [ ] قانون `Library-First` و تأیید هزینه + کش دائمی محلی
- [ ] آداپتورهای اختیاری `Cloud 3D` و `Text-to-Motion`

### فاز ۶: حلقه‌ی بازخورد بصری (`Visual Critic`)، امنیت نهایی و بسته‌بندی
- [ ] `visual_critic.gd` (حداکثر ۲ دور اصلاح با اسکرین‌شات `512px`)
- [ ] پروفایل‌های عملکرد لپتاپ (`Live Preview` / `Export Quality`)
- [ ] ممیزی امنیتی `MCP` و بسته‌بندی مستقل لینوکس / ویندوز / `macOS`
