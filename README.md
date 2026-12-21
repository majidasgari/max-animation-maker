# Max Animation Maker

استودیوی دسکتاپ مستقل و اوپن‌سورس برای ساخت انیمیشن سه‌بعدی با کمک هوش مصنوعی و پروتکل `MCP`، مبتنی بر موتور `Godot`.

## وضعیت فعلی

پروژه در پایان **فاز ۴** قرار دارد: Character Studio (فاز ۱)، لندمارک‌ها و موتور کارگردانی معنایی صحنه (فاز ۲)، تایم‌لاین کارتی/صدا/`Smart Snap`/خروجی `MP4` (فاز ۳) و لوکیشن‌سازی هوشمند با `Layout DSL`، کیت رویه‌ای `CC0`، کاتالوگ `SQLite`، کلاینت `Poly Haven` و ویرایشگر یک‌کلیکهٔ anchor (فاز ۴) پیاده‌سازی و با تست‌های خودکار تأیید شده‌اند. سرور محلی `MCP` اکنون ۱۴ ابزار معنایی دارد. پیاده‌سازی فازهای بعدی طبق [docs/MASTER_PLAN.md](file:///data/Codes/max/max-animation-maker/docs/MASTER_PLAN.md) و پیگیری پیشرفت در [PROGRESS.md](file:///data/Codes/max/max-animation-maker/PROGRESS.md) انجام می‌شود.

## پیش‌نیازها

- `Godot Engine 4.6+` (آزموده‌شده با `godot4` نسخهٔ `4.7.2.stable.official`)
- `Python 3` (آزموده‌شده با `3.14.4`؛ برای کاتالوگ SQLite و CLI دارایی‌ها؛ می‌توان با `STUDIO_PYTHON` مسیر مفسر را تعیین کرد)
- `FFmpeg` (آزموده‌شده با `8.0.1` — برای خروجی ویدئوی `MP4` و میکس صدا)
- `espeak-ng` (آزموده‌شده با `1.52.0` — برای بک‌اند پیش‌فرض گفتار محلی روی CPU؛ باینری مجزای سیستم است و برای بک‌اندهای اختیاری `piper` یا سرویس گفتار سازگار OpenAI لازم نیست)

## شروع سریع

```bash
# ایمپورت منابع پروژه در Godot
make import

# اجرای تست‌های واحد
make test

# بررسی استاندارد AGENTS.md و اجرای تست‌ها
make check

# اجرای برنامه با رندرر پیش‌فرض Mobile
make run

# اجرای برنامه با رندرر Compatibility (برای گرافیک آنبورد)
make run-compat
```

## مستندات کلیدی

- [docs/MASTER_PLAN.md](file:///data/Codes/max/max-animation-maker/docs/MASTER_PLAN.md) — طرح جامع فنی و نقشه‌ی فازهای ۰ تا ۶
- [AGENTS.md](file:///data/Codes/max/max-animation-maker/AGENTS.md) — راهنمای توسعه، مرزها و دستورهای مخزن
- [PROGRESS.md](file:///data/Codes/max/max-animation-maker/PROGRESS.md) — ردیاب وضعیت فازها و تصمیم‌های فنی
- [FEATURES.md](file:///data/Codes/max/max-animation-maker/FEATURES.md) — مرجع قابلیت‌های محصول
- [features-log.md](file:///data/Codes/max/max-animation-maker/features-log.md) — تاریخ‌نگار توسعه
- [security_guides.md](file:///data/Codes/max/max-animation-maker/security_guides.md) — قواعد امنیتی و ضد‌رگرسیون
