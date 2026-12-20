# تاریخ‌نگار توسعه (`features-log.md`)

## ۱۴۰۵/۰۹/۲۹ — فاز ۰: اسپایک فنی کاراکترساز و هستهٔ دستورات
- نصب و پیکربندی افزونه‌های `NitroxNova/humanizer`، `V-Sekai/godot-vrm` و `Godot-MToon-Shader` به‌همراه بسته‌های پایهٔ `CC0` (`Skin_Generator`، `System_BodyParts`، `System_Clothes`) و ثبت لایسنس‌ها در `addons/LICENSES.json`.
- پیاده‌سازی هستهٔ `Core-First` در `src/core/` شامل `StudioCommand`، `UndoRedoManager`، `CommandBus`، `ProjectSerializer` (با محافظت `Path Traversal`) و `StudioCore`.
- پیاده‌سازی دو صحنهٔ دودتست تعاملی در `src/ui/phase0/` (`Humanizer` با ۶ اسلایدر زنده و انیمیشن حرکت + `VRM` با بارگذاری رانتایم و کنترل `BlendShapes`) متصل به `CommandBus` و پوستهٔ یکپارچهٔ `AppShell`.
- افزودن و پاس کردن تست‌های خودکار هدلس برای `CommandBus`، `ProjectSerializer`، بارگذاری رانتایم `VRM` و کاراکترسازی رانتایم `Humanizer`.

## ۱۴۰۵/۰۹/۲۹ — راه‌اندازی اولیهٔ پروژه (Initialization)
- ایجاد اسکلت مخزن و پوشه‌بندی معماری مطابق طرح جامع در `docs/MASTER_PLAN.md`.
- راه‌اندازی پروژهٔ پایهٔ `Godot 4.7` با رندرر `Mobile`، صحنهٔ آغازین `AppShell`، آیکون محلی و تست دودتست هدلس (`test_bootstrap.gd`).
- افزودن `Makefile`، `.gitignore`، `.env.example` و سندهای زندهٔ مطابق اسلوب (`AGENTS.md`، `FEATURES.md`، `security_guides.md`، `PROGRESS.md`).
