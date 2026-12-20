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
- [x] ساخت ۴ لندمارک رویه‌ای `CC0` در `assets/starter_locations/` (`loc_cozy_cafe_01`، `loc_living_room_01`، `loc_city_alley_01`، `loc_office_01`) با هندسهٔ رویه‌ای، برخورد `StaticBody3D`/`CollisionShape3D`، دیوار/کف/سقف/در/پنجره/مبلمان و `NavigationRegion3D` با bake در زمان بارگذاری (بدون فایل ناویمش باینری در مخزن)
- [x] فایل‌های `.location.json` دقیقاً مطابق اسکیمای بخش ۳.۲ با حداقل ۸ لنگر، پوشش کامل پنج نوع و سه پریست نورپردازی `morning`/`sunset`/`night`؛ قرارداد معنایی لنگرها در `anchor_system.gd` و این سند ثبت شد
- [x] کتابخانهٔ انیمیشن رویه‌ای `HumanoidActions` با ۲۵ کلیپ واقعی و نگاشت هر ۲۷ اکشن مجاز (`ACTION_NAMES`) به کلیپ، با انتقال نرم و بدون دست‌زدن به پیش‌نمایش‌های فاز ۱
- [x] مدل دادهٔ `BeatTimeline`: اعتبارسنجی `validate_setup`، عملیات `upsert_beat` و `set_camera_shot`، خطاهای `valid_values` و خلاصهٔ فشردهٔ صحنه
- [x] موتور کارگردانی: `LocationCatalog`، `AnchorSystem`، `LightingPresets`، `SceneManager` (بارگذاری/تخلیه، bake، NavMesh، actorها و `NavigationAgent3D`)، `ActionExecutor` (اجرای قطعی و زندهٔ حرکت/نگاه/چهره/لنگر) و `CameraDirector` (۵ شات و ۵ حرکت)
- [x] `StageDirector` با سه دستور `SetupSceneCommand`، `AddOrUpdateBeatCommand` و `SetCameraShotCommand` از مسیر `CommandBus`، بازگردانی کامل state و صحنه در Undo/Redo، ذخیرهٔ خودکار در `user://projects/current.studio.json`، خلاصهٔ صحنه، اشغال لنگرها و پخش زندهٔ Beatها
- [x] چهار ابزار جدید `MCP` (`list_locations_and_actions`، `setup_scene`، `add_or_update_beat`، `set_camera_shot`) و دو ریسورس `studio://scene/summary` و `studio://locations/current/anchors` با حفظ سازنده‌های قدیمی
- [x] حالت حداقلی «Stage» کنار Character Studio با نمایش لوکیشن/کست، دکمهٔ Play/Stop و نام Beat جاری
- [x] تست پذیرش `tests/unit/test_phase2_direction.gd` (اعتبارسنجی لندمارک‌ها، NavMesh و فاصلهٔ برخورد ۰٫۲۸ متر، انیمیشن‌ها، دوربین، تایم‌لاین، Undo/Redo، سکانس دو Beatی، MCP و نگهبان امنیت)
- [x] سبز بودن `make check` و `make test` (۸ فایل تست واحد)

**قرارداد ثابت Semantic Anchor در فاز ۲:**
- `position` نقطهٔ کف (`y=0`) برای ریشهٔ کاراکتر است؛ `forward` بردار واحد افقی جهت روبه‌روی کاراکتر است و چرخش از روی آن محاسبه می‌شود (روبه‌روی پیش‌فرض Godot `-Z` است).
- `doorway`: کف جلوی در، جهت عبور؛ پشتیبانی از `enter`/`exit`/`walk_to`/`stand`.
- `stand`: محل ایستادن؛ پشتیبانی از `stand`/`walk_to`/`talk`/`wave`/`point`/`idle` و اکشن‌های سرپا.
- `sit`: کف جلوی صندلی (نه داخل مبلمان)، `forward` جهت نشستن، پشت صندلی در `-forward`، به‌همراه `seat_height`؛ پشتیبانی از `sit`/`talk_seated`/`stand_up`/`walk_to`.
- `lean_surface`: ایستادن در فاصلهٔ `contact_offset` متر از دیوار (پیش‌فرض ۰٫۲۸) در جلوی دیوار؛ دیوار پشت سر در `-forward`؛ پشتیبانی از `lean_back`/`walk_to`/`stand`.
- `look_target`: نقطهٔ هندسی روی شیء هدف (نقطهٔ ایستادن نیست)؛ `forward` جهت تقریبی نزدیک‌شدن؛ `supported_actions` فقط `["look_at"]`.
- نوع‌های ایستادنی `doorway`/`stand`/`sit`/`lean_surface` هستند؛ شعاع بدن ۰٫۲۸ متر برای بررسی برخورد و NavMesh لحاظ شده است.

**یادداشت فنی و تله‌های فاز ۲ (`Godot 4.7.2`):**
- در اجرای هدلس مبتنی بر `SceneTree`، سرور ناوبری به‌صورت پیش‌فرض فعال نیست؛ `NavigationServer3D.set_active(true)` لازم است. علاوه بر این، به‌روزرسانی درجای `NavigationMesh` پس از bake روی `NavigationRegion3D` در map جهانی این نسخه قابل اتکا نبود؛ بنابراین همان `NavigationMesh` روی `NavigationRegion3D` bake می‌شود و سپس در یک map/region اختصاصی `NavigationServer3D` ثبت می‌شود و `NavigationAgent3D`ها به آن map وصل می‌شوند. bake در زمان `load_location` انجام می‌شود و هیچ فایل ناویمشی در git ذخیره نمی‌شود.
- با `cell_size = cell_height = 0.1` و `agent_radius = 0.28`، گرد کردن شعاع به واحد واکسل حدود ۰٫۳ متر است؛ لنگرهای `lean_surface` لندمارک‌های پایه با `contact_offset = 0.36` و فاصلهٔ کافی از مبلمان چیده شدند و برخورد هیچ‌یک با کرهٔ ۰٫۲۸ متری در تست تأیید شد. پریست‌های نوری از ویژگی‌های پایهٔ `Environment` (رنگ/انرژی/ambient/fog ساده) استفاده می‌کنند تا در هر دو رندرر Mobile و Compatibility کار کنند.
- `LookAtModifier3D` در ۴.۷.۲ وجود دارد و وجود آن با `ClassDB` بررسی می‌شود؛ هدف نگاه به‌عنوان فرزند اسکلت با مسیر نسبی به modifier داده می‌شود. اگر کلاس در دسترس نباشد، چرخش استخوان `Head` در `Skeleton3D` جایگزین می‌شود.
- `HumanoidActions` از یک `AnimationPlayer` جدا با کتابخانهٔ `humanoid_actions` استفاده می‌کند و `RigNormalizer`/کتابخانهٔ `studio_preview` فاز ۱ دست‌نخورده مانده است. `AnimationTree`های رقیب در صورت وجود غیرفعال می‌شوند.
- در محیط هدلس، `SceneManager` برای سرعت و قطعیت تست‌ها فقط ریشهٔ منطقی actor (بدون ساخت مدل سنگین Humanizer) می‌سازد؛ در رابط کاربری واقعی مدل از طریق `HumanizerAdapter.build_character_async` یا `VRMAdapter.load_model` به‌صورت غیرهمگام زیر همان ریشه ساخته می‌شود. موقعیت ریشه در هر دو حالت روی `y=0` لنگر و چرخش آن مطابق `forward` است.
- محدودهٔ اتاق از AABB برخورد `Floor` استخراج می‌شود و `CameraDirector` موقعیت دوربین را داخل آن نگه می‌دارد. در `CameraDirector` اگر اسکلت/استخوان سر موجود نباشد قد پیش‌فرض ۱٫۶۵ متر استفاده می‌شود.
- تصمیم‌های معقول: اگر `lighting_preset` در `setup_scene` نیاید، پریست معتبر فعلی حفظ و در نبود آن `morning` انتخاب می‌شود؛ اگر `cast` نیاید و لوکیشن عوض شود، کست خالی می‌شود و در همان لوکیشن حفظ می‌شود. `subject` دوربین الزامی و عضو کست است؛ `over_actor` فقط برای OTS اجباری است. `beat_id` ناشناس هنگام upsert به ساخت Beat جدید با شناسهٔ بعدی `beat_NN` تبدیل می‌شود. `set_camera_shot` فقط Beat موجود را ویرایش می‌کند. ارتفاع صندلی لنگرهای پایه ۰٫۴۶ متر است و کلیپ نشستن برای همین ارتفاع تنظیم شده است.
- یک باگ نهفتهٔ قبلی در Character Studio هنگام غیبت کلید `equipment.accessories` در رژیم‌های پیش‌فرض (دسترسی مستقیم به دیکشنری) به‌صورت ایمن اصلاح شد تا اجرای کامل `AppShell` بدون خطای اسکریپت باشد.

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
