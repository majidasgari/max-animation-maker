# تاریخ‌نگار توسعه (`features-log.md`)

## ۱۴۰۵/۰۹/۲۹ — فاز ۱: استودیوی کاراکترسازی سبک `BG3` + سرور محلی `MCP` و چت مدل `Flash`
- طراحی تم اختصاصی تیرهٔ استودیویی (`StudioTheme`) همراه با آیکون‌های برداری محلی، نوار بالایی مدرن، کارت‌های اسلایدر، پالت‌های رنگی و نوار شناور پیش‌نمایش حرکت و احساس چهره.
- پیاده‌سازی `Character Engine` (`recipe_schema.gd`، `humanizer_adapter.gd`، `vrm_adapter.gd`، `rig_normalizer.gd`، `character_engine.gd`) و ابزار تبدیل آفلاین `tools/import_cc0_mh_packs.gd` با ۴ کاراکتر آماده، ۶۳ اسلایدر دقیق بدن و صورت، ۵ پیش‌تنظیم اندام زن/مرد، بافت واقعی پوست و عنبیه + مردمک چشم با اسلایدر `Pupil Size` و انتخاب رنگ `Pupil Color`، مژه و دندان، ۳۰ مدل مو و ده‌ها لباس، پیراهن، کفش، عینک و اکسسوری چندانتخابی `CC0` (شمشیر، دستکش، ماسک، ریش، گردنبند و زیورآلات هم‌زمان روی لباس) همراه با جست‌وجو، ۵ حرکت پیش‌نمایش (`Idle/Walk/Wave/Sit/Talk`) با تصحیح زاویهٔ دست‌ها روی اسکلت `A-pose`، ذخیره و بازیابی `*.char.json` همراه با بندانگشتی، ایمپورت `.vrm`/`.glb` و پشتیبانی کامل `Undo/Redo`.
- راه‌اندازی سرور محلی `MCP` (`127.0.0.1`) با ۵ ابزار معنایی، منابع `MCP`، نگهبان امنیتی (`MCPSecurityGuard`)، پل `stdio` پایتونی و پنل چت `OpenAI-Compatible` با شمارندهٔ توکن و برآورد هزینه.
- افزودن و پاس کردن تست‌های خودکار `test_character_engine.gd` و `test_mcp_server.gd`.

## ۱۴۰۵/۰۹/۲۹ — فاز ۰: اسپایک فنی کاراکترساز و هستهٔ دستورات
- نصب و پیکربندی افزونه‌های `NitroxNova/humanizer`، `V-Sekai/godot-vrm` و `Godot-MToon-Shader` به‌همراه بسته‌های پایهٔ `CC0` (`Skin_Generator`، `System_BodyParts`، `System_Clothes`) و ثبت لایسنس‌ها در `addons/LICENSES.json`.
- پیاده‌سازی هستهٔ `Core-First` در `src/core/` شامل `StudioCommand`، `UndoRedoManager`، `CommandBus`، `ProjectSerializer` (با محافظت `Path Traversal`) و `StudioCore`.
- پیاده‌سازی دو صحنهٔ دودتست تعاملی در `src/ui/phase0/` (`Humanizer` با ۶ اسلایدر زنده و انیمیشن حرکت + `VRM` با بارگذاری رانتایم و کنترل `BlendShapes`) متصل به `CommandBus` و پوستهٔ یکپارچهٔ `AppShell`.
- افزودن و پاس کردن تست‌های خودکار هدلس برای `CommandBus`، `ProjectSerializer`، بارگذاری رانتایم `VRM` و کاراکترسازی رانتایم `Humanizer`.

## ۱۴۰۵/۰۹/۲۹ — راه‌اندازی اولیهٔ پروژه (Initialization)
- ایجاد اسکلت مخزن و پوشه‌بندی معماری مطابق طرح جامع در `docs/MASTER_PLAN.md`.
- راه‌اندازی پروژهٔ پایهٔ `Godot 4.7` با رندرر `Mobile`، صحنهٔ آغازین `AppShell`، آیکون محلی و تست دودتست هدلس (`test_bootstrap.gd`).
- افزودن `Makefile`، `.gitignore`، `.env.example` و سندهای زندهٔ مطابق اسلوب (`AGENTS.md`، `FEATURES.md`، `security_guides.md`، `PROGRESS.md`).
