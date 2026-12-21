# Max Animation Maker

استودیوی دسکتاپ مستقل و اوپن‌سورس برای ساخت انیمیشن سه‌بعدی با کمک هوش مصنوعی و پروتکل `MCP`، مبتنی بر موتور `Godot`.

## وضعیت فعلی

پروژه در پایان **فاز ۵** قرار دارد: Character Studio (فاز ۱)، لندمارک‌ها و موتور کارگردانی معنایی صحنه (فاز ۲)، تایم‌لاین کارتی/صدا/`Smart Snap`/خروجی `MP4` (فاز ۳)، لوکیشن‌سازی هوشمند با `Layout DSL`، کیت رویه‌ای `CC0`، کاتالوگ `SQLite`، کلاینت `Poly Haven` و ویرایشگر یک‌کلیکهٔ anchor (فاز ۴) و ماژول **اختیاری و کش‌محور خلق دارایی/حرکت با `Cloud API`** (فاز ۵) پیاده‌سازی و با تست‌های خودکار تأیید شده‌اند. ماژول ابری به‌صورت پیش‌فرض خاموش است؛ فقط پس از فعال‌سازی در تنظیمات، پیکربندی سرویس و تأیید صریح هزینهٔ نمایش‌داده‌شده استفاده می‌شود. سرور محلی `MCP` همچنان ۱۴ ابزار معنایی دارد. پیاده‌سازی فازهای بعدی طبق [docs/MASTER_PLAN.md](file:///data/Codes/max/max-animation-maker/docs/MASTER_PLAN.md) و پیگیری پیشرفت در [PROGRESS.md](file:///data/Codes/max/max-animation-maker/PROGRESS.md) انجام می‌شود.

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

## ماژول ابری اختیاری (فاز ۵)

- در حالت پیش‌فرض (`[cloud] enabled=false` در `user://studio_settings.cfg`) هیچ فعالیت شبکه‌ای یا هزینه‌ای رخ نمی‌دهد.
- برای فعال‌سازی، در **Settings → Cloud (Optional)** کلیدها/آدرس‌ها/مدل‌های سرویس‌های تصویر، Image-to-3D، Auto-Rig و Text-to-Motion را وارد کنید. کلیدها فقط در تنظیمات محلی می‌مانند و در مخزن/لاگ/خروجی ابزارها برگردانده نمی‌شوند.
- جریان همیشه **Library-First** است: ابتدا کاتالوگ محلی و کتابخانهٔ دائمی `user://library/`، سپس نمایش هزینهٔ تقریبی و تأیید صریح با `confirm_cost_usd`، و در نهایت تولید و ذخیرهٔ دائمی برای استفادهٔ رایگان در صحنه‌ها/پروژه‌های بعدی.
- قرارداد دقیق Endpointها، نمونه‌های JSON، سیاست لایسنس و محدودیت‌ها در [docs/CLOUD_PROVIDERS.md](file:///data/Codes/max/max-animation-maker/docs/CLOUD_PROVIDERS.md) آمده است.

## مستندات کلیدی

- [docs/MASTER_PLAN.md](file:///data/Codes/max/max-animation-maker/docs/MASTER_PLAN.md) — طرح جامع فنی و نقشه‌ی فازهای ۰ تا ۶
- [docs/CLOUD_PROVIDERS.md](file:///data/Codes/max/max-animation-maker/docs/CLOUD_PROVIDERS.md) — قرارداد HTTP، تنظیمات، هزینه و لایسنس ماژول ابری اختیاری فاز ۵
- [AGENTS.md](file:///data/Codes/max/max-animation-maker/AGENTS.md) — راهنمای توسعه، مرزها و دستورهای مخزن
- [PROGRESS.md](file:///data/Codes/max/max-animation-maker/PROGRESS.md) — ردیاب وضعیت فازها و تصمیم‌های فنی
- [FEATURES.md](file:///data/Codes/max/max-animation-maker/FEATURES.md) — مرجع قابلیت‌های محصول
- [features-log.md](file:///data/Codes/max/max-animation-maker/features-log.md) — تاریخ‌نگار توسعه
- [security_guides.md](file:///data/Codes/max/max-animation-maker/security_guides.md) — قواعد امنیتی و ضد‌رگرسیون
