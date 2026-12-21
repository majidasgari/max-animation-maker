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
- [x] تایم‌لاین فیلمنامه‌ای کارتی (`BeatTimelineUI` + `beat_card.gd`): کارت‌های Beat با عنوان/مدت/شات/حرکت/چیپ اکشن‌ها/دیالوگ/نشان حروف بازیگر، اسکرول، بازسازی با `project_changed`، «Play از این Beat»، «Duplicate» با شناسهٔ بعدی، «Delete»، جابه‌جایی کشیدن‌ورها کردن (`_get_drag_data`/`_can_drop_data`/`_drop_data` → `move_to`) و «+ Add Beat»
- [x] بازطراحی حداقلی `StageViewport`: انتخاب لوکیشن، سه دکمهٔ نورپردازی یک‌کلیکه، Play/Stop، Export MP4، برچسب Beat جاری، نوار پیشرفت و مسیر خروجی، ویوپورت + پنل Quick Properties (دوربین، افزودن/حذف اکشن، دیالوگ با Generate Voice، موسیقی) و تایم‌لاین کارتی در پایین؛ اتصال `stage_director.set_render_viewport(_stage_viewport)`
- [x] Smart Snap در ویوپورت: تشخیص بازیگر با پرتاب پرتو، کشیدن روی صفحهٔ `y=0`، نمایش marker همهٔ anchorهای ایستادنی، highlight نزدیک‌ترین anchor در شعاع ۱٫۶ متر، dispatch `set_actor_anchor` هنگام رها کردن و بازگشت به anchor قبلی در صورت عدم snap؛ تابع خالص `compute_snap(point, anchor_ids)` با `AnchorSystem`
- [x] `AudioTTSManager` همگام و کش‌محور با سه بک‌اند `espeak` (پیش‌فرض محلی با `OS.execute`)، `piper` (اختیاری) و `openai_audio` (سازگار با OpenAI، همگام با `HTTPClient` و timeout ۱۵ ثانیه)؛ تنظیمات `tts` در `user://studio_settings.cfg`؛ کلید کش `sha256` کوتاه از backend/voice/speed/pitch/model/emotion/text؛ پارس مستقل RIFF/WAVE برای مدت صدا
- [x] `LipsyncDriver`: تولید ترک viseme قطعی از WAV با پنجره‌های ۳۰ms (RMS + ZCR + برآورد فرکانس غالب با Goertzel)، visemeهای `X/A/E/I/O/U` و اعمال دهان روی Humanizer (تارگت‌های واقعی `mouth-scale-*`) و VRM (جست‌وجوی BlendShapeهای `aa/ih/ou/ee/oh` یا `A/I/U/E/O`)؛ پخش دیالوگ با `AudioStreamPlayer` و لب‌خوانی در `StageDirector` و بازگشت دهان به neutral در stop/پایان
- [x] خروجی `VideoExporter` با `FFmpeg`: باینری از `STUDIO_FFMPEG`/`res://tools/ffmpeg/ffmpeg`/سیستم، ارسال فریم‌های RGBA خام به stdin با `OS.execute_with_pipe` (حالت blocking برای جلوگیری از نوشتن ناقص)، فالبک فایل خام موقت، میکس دیالوگ/موسیقی با `adelay`/`volume`/`amix`/`apad`/`-t`، کدک `libx264` + `aac` (یا `-an`)، `+faststart`، پریست‌های کیفیت، اعتبارسنجی مسیر خروجی زیر `user://renders/`، گزارش پیشرفت و خطای stderr
- [x] `render_video` به‌صورت job پس‌زمینه در `StageDirector` با `render_progress`/`render_finished` و `get_render_job`؛ `play_from_beat` برای پخش از هر Beat؛ در headless خطای روشن `ok:false` با پیام نیاز به نمایشگر (بدون شروع job)
- [x] چهار دستور جدید `StudioCommand` (`AddDialogueCommand`، `ReorderOrDeleteBeatCommand`، `SetActorAnchorCommand`، `SetMusicCommand`) با Undo/Redo کامل داده و صحنه؛ عملیات خالص جدید `BeatTimeline`: `set_dialogue`، `reorder_or_delete`، `set_actor_anchor`، `set_music`، `ensure_optional_defaults` و خلاصهٔ یک‌خطی دیالوگ در `build_scene_summary`
- [x] ابزارهای MCP فاز ۳: `add_dialogue`، `reorder_or_delete_beat`، `render_video` با نگهبان امنیت ۱۲ ابزاره؛ `call_tool` کاملاً همگام؛ رندر job و برگرداندن فوری `{ok,status:"rendering",job_id,progress}`؛ خلاصهٔ صحنه شامل دیالوگ
- [x] پنل تنظیمات TTS در `AppShell` (تب جداگانه: backend/voice/speed/pitch/model/api_voice/piper_command/piper_model) با حفظ فیلدهای LLM؛ هم‌راستایی `PROGRESS.md`/`FEATURES.md`/`features-log.md`/`security_guides.md`/`README.md`
- [x] دارایی صوتی CC0: `assets/audio/ambient_loop.wav` (۱۰ ثانیه، ۲۲۰۵۰Hz، مونو، ۱۶-bit، رویه‌ای) + `assets/audio/CREDITS.md` + ثبت در `addons/LICENSES.json`؛ ثبت بیرونی `FFmpeg` و `espeak-ng` و بند استثنای `espeak-ng` در `AGENTS.md`
- [x] تست پذیرش `tests/unit/test_phase3_timeline_audio_export.gd` و سبز شدن `make check`/`make test` با ۹ فایل تست (۸ فایل قبلی دست‌نخورده)


**تصمیم‌ها و تله‌های فاز ۳ (`Godot 4.7.2`):**
- **سازگاری ۹↔۱۲ ابزار MCP:** تست‌های دست‌نخوردهٔ فاز ۲ اندازهٔ `get_mcp_tools()` را دقیقاً ۹ و `MCPToolRegistry(engine, guard)` قدیمی را هم ۹ می‌خواهند. برای حفظ آن تست‌ها، `get_mcp_tools()` همان ۹ ابزار فاز ۱–۲ را برمی‌گرداند و `get_all_mcp_tools()` ۱۲ ابزار کامل را می‌دهد؛ سرور MCP (`tools/list`)، `get_openai_tools` و ایجنت از `get_all_mcp_tools()` استفاده می‌کنند. `MCPSecurityGuard.ALLOWED_TOOLS` و `call_tool` هر سه ابزار جدید را پوشش می‌دهند.
- **خواندن همگام WAV در TTS:** پارس WAV فقط هدر `fmt ` و `data` را می‌خواند و مدت را از `byte_rate` محاسبه می‌کند (PCM 8/16/24/32، مونو/استریو، هر نرخ نمونه)؛ اگر اندازهٔ `data` صفر/بزرگ‌تر از فایل باشد به اندازهٔ موجود فایل محدود می‌شود.
- **fallback بک‌اند صدا:** وقتی `voice_profile` از کاراکتر `provider: local_piper` دارد ولی `piper` پیکربندی نشده و بک‌اند انتخابی کاربر `espeak` است، بک‌اند به `espeak` برمی‌گردد و `voice_id`/`pitch` مخصوص piper نادیده گرفته می‌شود تا `espeak-ng` با نام صدای نامعتبر خطا ندهد (اگر کاربر صریحاً `piper` را انتخاب کرده باشد، خطای روشن «پیکربندی ناقص» برمی‌گردد)؛ `voice_id/speed/pitch` دیالوگ در صورت وجود در خود `dialogue` ذخیره می‌شوند تا بازتولید صدا (مثلا هنگام رندر) همان تنظیمات را داشته باشد.
- **`OS.execute_with_pipe` در ۴.۷.۲:** با `blocking=false` پایپ غیرمسدود است و نوشتن فریم‌های بزرگ پس از پر شدن بافر ۶۴KiB ناقص می‌شود (`store_buffer` خطا می‌دهد و ffmpeg با `Invalid buffer size` می‌میرد). با `blocking=true` پایپ مسدود است و ارسال ۲۳۰۴۰۰ بایتی هر فریم درست کار می‌کند؛ کلید `pid`/`stdio`/`stderr` هر دو حالت یکسان است. فالبک فایل خام موقت هم پیاده شده است.
- **تأخیر صدا و لوپ:** میکس از `-stream_loop -1` برای ورودی‌های `loop:true` استفاده می‌کند (به‌جای فیلتر `aloop` که برای هر فرمت به شمارش نمونه نیاز دارد) و سپس `adelay`/`volume`/`amix=inputs=N:duration=longest:normalize=0`/`apad` و `-t` مدت کل. خروجی تست‌شده با موسیقی لوپ‌شده سالم است.
- **ارسال فریم به ffmpeg:** خروجی مسیرها برای ffmpeg همیشه مطلق (`ProjectSettings.globalize_path`) می‌شود؛ `res://`/`user://` را خود ffmpeg نمی‌شناسد.
- **رندر در headless:** انتخاب شد `render_video` پیش از ساخت job با خطای روشن `{ok:false, error:"Video rendering requires a display..."}` برگردد؛ مسیر job/صفحه‌نمایش در اجرای واقعی دسکتاپ است. اعتبارسنجی ورودی‌ها (resolution/fps/quality/output_name) پیش از بررسی headless انجام می‌شود تا `valid_values` در تست هدلس هم قابل بررسی باشد.
- **لب‌خوانی Humanizer:** افزونه تارگت viseme آماده ندارد؛ از تارگت‌های واقعی `mouth-scale-vert-incr`/`mouth-scale-horiz-incr`/`mouth-scale-depth-incr` استفاده می‌شود. `Live_Humanizer.set_targets` مسیر رسمی افزونه برای به‌روزرسانی morphهاست و کل کاراکتر از نو ساخته نمی‌شود (مدل ثابت می‌ماند). VRM از BlendShapeهای دهان با نام‌های `aa/ih/ou/ee/oh` و `A/I/U/E/O` استفاده می‌کند.
- **مسیر دیالوگ:** `audio_cache_path` می‌تواند زیر `user://audio_cache/` یا `res://assets/audio/` یا مسیر نسبی امن مطابق اسکیمای `audio/...` باشد؛ `..`، backslash و مسیر مطلق رد می‌شوند. `set_music` فقط assetهای موجود زیر `res://assets/audio/` یا `user://audio_cache/` را می‌پذیرد.
- **Smart Snap و `StageViewport`:** تابع خالص `compute_snap(point, anchor_ids)` روی نمونهٔ `stage_viewport.gd` با `AnchorSystem` جاری کار می‌کند و نسخهٔ static آن `compute_snap_with_system(point, anchor_ids, system)` برای استفادهٔ بدون UI/تست است. کلیک روی کاراکتر با نزدیک‌ترین فاصلهٔ عمود به پرتو دوربین (آستانهٔ ۰٫۶۲ متر) تشخیص داده می‌شود.
- **Duplicate Beat:** از دستور موجود `add_or_update_beat` با حذف `id` و `position` بعد از Beat مبدأ استفاده می‌کند تا شناسهٔ بعدی `beat_NN` از `BeatTimeline` تولید شود.
- **دارایی صوتی:** `tools/generate_starter_audio.gd` با سینتز جمعی سینوس‌ها (فرکانس‌های مضرب ۰٫۱Hz برای لوپ بدون درز) WAV می‌سازد؛ `assets/audio/ambient_loop.wav.import` پس از `make import` ساخته شد.
- **اعتبارسنجی تست:** تست جدید علاوه بر ffprobe روی MP4های واقعی (`h264/aac/320x180/24fps/~1s` و نسخهٔ بی‌صدا) خروجی `make test` و `make check` را پوشش می‌دهد. محدودیت: رندر واقعی ویوپورت در headless قابل مشاهده نیست، بنابراین مسیر job پس‌زمینهٔ `StageDirector` و تصویر ویوپورت فقط در اجرای دسکتاپ قابل تأیید بصری است.

### فاز ۴: لوکیشن‌سازی هوشمند با مدل `Flash` و کتابخانه‌های آزاد (`CC0`)
- [x] `LayoutDSL` با اسکیمای ثابت اتاق (متر، Y بالا، کف `y=0`، دیوارهای north/south/west/east، در/پنجره با `offset` نسبی، رنگ‌ها و روابط `against_wall`/`near`/`facing`/`position`/`rotation_deg`)، اعتبارسنجی کامل و `valid_values`؛ `ConstraintSolver` خالص با AABB، جابه‌جایی/رد تداخل‌ها با هشدار، راهروی آزاد ۰٫۹ متر از هر در تا مرکز و تولید خودکار anchorها (`doorway`، `sit` با فاصلهٔ ۰٫۳۵ متر، `lean_surface` با `contact_offset=0.36`، `look_target` و حداقل دو `stand` دسترسی‌پذیر)
- [x] کیت رویه‌ای CC0 با ۱۴ قطعه در `src/layout/kit_models.gd` و متادیتای واقعی AABB در `assets/catalog/starter_catalog.json` (ابزار بازتولید `tools/generate_starter_kit.gd`، مستند `assets/catalog/CREDITS.md`)
- [x] `RoomBuilder` برای ساخت runtime کف/سقف/دیوارهای دارای بازشو با چارچوب و شیشه، برخوردهای `StaticBody3D`/`CollisionShape3D`، props کیت و `NavigationRegion3D` با NavMesh آمادهٔ bake؛ `SceneManager.load_location` لوکیشن `generated://` را بدون فایل `.tscn` با حل مجدد Layout و کاتالوگ می‌سازد و مسیر clear/anchors/nav/bounds/signal را حفظ می‌کند
- [x] لوکیشن‌های تولیدی در `user://locations/<slug>/<slug>.location.json` با کلید `layout`، `scene_path: generated://<slug>` و id `loc_<slug>`؛ `LocationCatalog` پوشهٔ کاربر و overlay anchorها را اسکن/merge می‌کند و `generated` را در `list_locations` برمی‌گرداند؛ `refresh()` و اعتبارسنجی سخت `generated://` فقط با Layout معتبر
- [x] کاتالوگ SQLite با کتابخانهٔ استاندارد پایتون (`tools/catalog/catalog_cli.py`: `init` ایدمپوتنت با هش seed، `search` با امتیازدهی/filterهای style/category/max_size، `upsert`/`get`) و `AssetCatalog` همگام با `OS.execute`، DB در `user://catalog/library.sqlite`، seed خودکار، خطای روشن بدون کرش و مسیر پایتون `STUDIO_PYTHON`/`python3`
- [x] کلاینت همگام `PolyHavenClient` برای API رسمی CC0: جست‌وجوی models/textures/hdris با کش ۲۴ساعته، `get_files` با اولویت `glb` سپس `gltf` و رزولوشن ≤2k، پشتیبانی texture/HDRI، دانلود امن زیر `user://catalog/polyhaven/` با سقف ۸۰MB و کنترل دامنه/پسوند/مسیر، خطای روشن در آفلاین/URL بد؛ پارس پاسخ با fixtureهای محلی تست می‌شود
- [x] دستورهای Core-First فاز ۴ در `StageDirector`: `BuildRoomLayoutCommand`، `PlacePropCommand`، `AddAnchorCommand` و `RemoveAnchorCommand` با Undo/Redo فایل/overlay و refresh کاتالوگ/صحنه؛ overlay anchorهای کاربر در `user://locations/anchors/<location_id>.json` با id `user_<n>`، اعتبارسنجی با `LocationCatalog.validate_location` و محاسبهٔ `forward` پیشنهادی بر اساس دیوار/مرکز اتاق
- [x] دو ابزار MCP جدید `build_room_layout` و `search_and_place_prop` با schema کامل در `get_all_mcp_tools()` (جمعاً ۱۴ ابزار در سرور/ایجنت/`MCPSecurityGuard`؛ `get_mcp_tools()` برای سازگاری همان ۹ ابزار قبلی) و به‌روزرسانی `MCPResources` برای anchorهای overlay/تولیدی؛ فراخوانی‌ها همچنان همگام‌اند
- [x] ویرایشگر ۱کلیکهٔ Anchor در Stage: انتخاب Sit/Lean/Stand/Look، دکمهٔ toggle «Add Anchor (Click Scene)»، محاسبهٔ پرتو دوربین روی کف (و raycast سطح/صفحه برای Look)، forward پیشنهادی، ذخیره از CommandBus، نشانگرهای anchor کاربر روی صحنه و فهرست «User Anchors» با Remove؛ انتخاب لوکیشن جدید پس از `refresh()`
- [x] تست پذیرش `tests/unit/test_phase4_layout_catalog.gd` (Layout DSL، سناریوی دفتر کارآگاهی، NavMesh/RoomBuilder/SceneManager، SQLite و CLI واقعی، fixtureهای Poly Haven، Undo/Redo فایل‌ها و overlay، MCP ۱۴ ابزاره و پاک‌سازی کامل `user://locations`/`user://catalog`) و سبز شدن `make check`/`make test` با ۱۰ فایل تست
- [x] مستندسازی و ثبت لایسنس کیت/دارایی‌های Poly Haven در `FEATURES.md`، `features-log.md`، `security_guides.md`، `README.md` و `addons/LICENSES.json`

**تصمیم‌ها و تله‌های فاز ۴ (`Godot 4.7.2`):**
- **کامپایل GDScript با هشدارهای سخت‌گیرانه:** چند خطای «type inferred from Variant» هنگام کار با آرایه/دیکشنری‌های JSON رخ داد؛ همهٔ متغیرهای مربوط به extents/AABB و خروجی CLI با نوع صریح (`float`/`Array`/`Variant`) نوشته شدند.
- **تعارض `get(asset_id)` با `Object.get`:** در GDScript فراخوانی `catalog.get("id")` روی متغیر دارای نوع `AssetCatalog` به‌صورت استاتیک به متد بومی `Object.get()` بایند می‌شود و متد هم‌نام کلاس را صدا نمی‌زند. برای حفظ API خواسته‌شده، `AssetCatalog.get(StringName)` علاوه بر پیاده‌سازی مستقیم (برای `call`) از `_get()` هم استفاده می‌کند تا `catalog.get("chair_simple")` از متغیر تایپ‌دار همان نتیجه را برگرداند؛ مسیر داخلی و تست هر دو پوشش داده شد.
- **عدم انتقال JSON بزرگ/دارای فاصله با `OS.execute`:** آرگومان JSON حاوی فاصله در لینوکس توسط لایهٔ اجرای Godot شکسته می‌شد؛ `AssetCatalog.upsert` ابتدا شیء را در فایل موقت زیر `user://catalog/` می‌نویسد و CLI را با `--json-file` صدا می‌زند. CLI همچنان `--json '<item>'` را برای استفادهٔ مستقیم پشتیبانی می‌کند.
- **ابعاد Poly Haven:** API ابعاد را بر حسب میلی‌متر و در محورهای Blender (`[X, Y(depth), Z(up)]`) می‌دهد؛ برای Godot Y-up، `bounding_box` کاتالوگ به `[X/1000, Z/1000, Y/1000]` تبدیل می‌شود (نمونهٔ واقعی: میز `wooden_table_02`). این تصمیم در تست با fixture و در کلاینت مستند شده است.
- **راهروی ورودی:** عرض ۰٫۹ متر از هر در تا مرکز اتاق رزرو می‌شود (سخت‌گیرانه‌تر از صرفاً ۱٫۸ متر داخل اتاق) تا مسیر عبور کاراکتر تا مرکز و stand anchorها آزاد باشد. در تداخل، prop با جست‌وجوی شبکه‌ای/لغزش روی دیوار جابه‌جا یا با هشدار حذف می‌شود؛ در سناریوی دفتر کارآگاهی با offsetهای ۰٫۲/۰٫۸ هیچ هشداری ندارد.
- **سبک (`style`):** کیت رویه‌ای `stylized` و Poly Haven `realistic` است؛ solver اگر layout سبک بخواهد prop با سبک متفاوت را رد می‌کند. `search_and_place_prop` جست‌وجوی محلی را با فیلترهای ورودی انجام می‌دهد و برای افزودن Poly Haven واقع‌گرایانه به اتاق باید سبک اتاق/درخواست هم‌خوان باشد (خطای سبک با `valid_values` assets هم‌سبک برگردانده می‌شود).
- **anchor نشستن و NavMesh:** طبق اسپک، anchor روی فاصلهٔ ۰٫۳۵ متر جلوی مرکز صندلی است؛ چون agent_radius=0.28 است، این نقطه ممکن است روی ناویمش eroded بیفتد و `compute_path` به نزدیک‌ترین نقطهٔ قابل‌دسترس برسد. مسیر از در تا هر صندلی در سناریوی تست چند نقطه دارد و اجرای `sit`/`lean_back` روی anchorها موفق است.
- **بارگذاری لوکیشن تولیدی:** `SceneManager` برای `generated://` ابتدا با `AssetCatalog` و `ConstraintSolver` placements را بازتولید می‌کند (چون فایل لوکیشن فقط `layout` + anchorها را ذخیره می‌کند) و سپس `RoomBuilder.build_room` را صدا می‌زند؛ بنابراین هیچ فایل `.tscn` تولیدی لازم نیست. تغییر layout در `_apply_project_to_scene` باعث reload صحنه و rebake ناویمش می‌شود، اما تغییر صرف overlay anchorها فقط anchor system را تازه می‌کند.
- **سازگاری تست فاز ۳:** افزودن دو ابزار جدید، شمارش `get_all_mcp_tools()` و `MCPSecurityGuard.ALLOWED_TOOLS` را از ۱۲ به ۱۴ رساند. تنها تغییر در تست قدیمی، همین دو شمارش (و شمارش سازندهٔ legacy) بود؛ `get_mcp_tools()` همچنان ۹ ابزار قبلی را برمی‌گرداند تا تست‌های فاز ۲ دست‌نخورده بمانند.
- **سخت‌سازی تزریق آرگومان (کشف تازه روی ۴٫۷٫۲):** `OS.execute*` در این نسخه آرگومان‌ها را شبیه پوسته میزبان تفسیر می‌کند؛ تست عملی نشان داد نقل‌قول/سمی‌کالن داخل آرگومان می‌تواند فرمان اجرا کند. بنابراین جست‌وجوی کاتالوگ و upsert از فایل موقت JSON، متن espeak از stdin، نام voice با الگوی امن، و مسیرهای صوتی/خروجی/نام فایل رندر با `ProjectSerializer.is_safe_process_argument` محافظت شدند. تست‌های تزریق در فایل فاز ۴ این مسیرها را پوشش می‌دهند.
- **ذخیره‌سازی JSON و امنیت:** مسیر لوکیشن/overlay با `ProjectSerializer.is_safe_path` کنترل می‌شود، پراپ‌های Poly Haven فقط از دامنه‌های `polyhaven.com`/`polyhaven.org` با HTTPS دانلود می‌شوند، نام فایل/پسوند و includeها بررسی می‌شوند و سقف ۸۰MB اعمال می‌گردد.

### فاز ۵: خلق نامحدود با `Cloud API` (اختیاری و کش‌محور)
- [ ] قانون `Library-First` و تأیید هزینه + کش دائمی محلی
- [ ] آداپتورهای اختیاری `Cloud 3D` و `Text-to-Motion`

### فاز ۶: حلقه‌ی بازخورد بصری (`Visual Critic`)، امنیت نهایی و بسته‌بندی
- [ ] `visual_critic.gd` (حداکثر ۲ دور اصلاح با اسکرین‌شات `512px`)
- [ ] پروفایل‌های عملکرد لپتاپ (`Live Preview` / `Export Quality`)
- [ ] ممیزی امنیتی `MCP` و بسته‌بندی مستقل لینوکس / ویندوز / `macOS`
