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
- [ ] نصب و تأیید `NitroxNova/humanizer` + `MakeHuman Targets` و بسته‌ی پایهٔ `CC0`
- [ ] نصب و تأیید `V-Sekai/godot-vrm` + `Godot-MToon-Shader`
- [ ] پیاده‌سازی اسکلت `src/core/` (`command_bus.gd`، `undo_redo_manager.gd`، `project_serializer.gd`)
- [ ] ۲ صحنهٔ دودتست (`Humanizer` + `VRM`) و تأیید `Go / No-Go`

### فاز ۱: اپلیکیشن مستقل `Character Studio` (سبک `BG3`) + `MCP` و مدل `Flash`
- [ ] پیاده‌سازی `Character Engine` (`humanizer_adapter.gd`، `vrm_adapter.gd`، ذخیره/بازیابی `*.char.json`)
- [ ] رابط کاربری `Character Studio` (تب‌ها، دوربین، ۵ حرکت، ۵ احساس چهره، `Undo/Redo`)
- [ ] سرور محلی `MCP` (`127.0.0.1`) + پل `stdio` + کلاینت `OpenAI-Compatible` و پنل چت داخلی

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
