# drive — نسخة Godot (فرع godot-port)

هذا المشروع هو نقل لـ لعبة القيادة من Unity إلى Godot 4.

## التشغيل على الماك

```bash
git lfs install
git clone -b godot-port https://github.com/kanaihadege-dev/msherg.git
cd msherg
```

ثم افتح `project.godot` في **Godot 4.8** واضغط F6 لتشغيل `scenes/main.tscn`.

> إذا ظهرت أصول مفقودة أو مواد وردية: `Editor → Project → Reimport All`.

## بنية المشروع

- `assets/cars/` — نماذج السيارات (FBX) والنسوج.
- `assets/road/` — شبكات الطريق المُصدَّرة من Unity بصيغة OBJ.
- `assets/city/` — مباني وطرق المدينة.
- `assets/audio/` — حلقات صوت CC0.
- `scripts/car/` — فيزياء السيارة والأسطح والصوت والمؤثرات.
- `scripts/camera/` — الكاميرا متعددة الزوايا.
- `scripts/world/` — الطريق اللانهائي وإعادة التدوير.
- `scripts/ui/` — HUD وقائمة المسارات.
- `scenes/` — `Drive_Main.tscn`, `CityDrive.tscn`, `RouteSelect.tscn`.

## الإعدادات المطابقة لـ Unity

- الجاذبية `(0, -9.81, 0)`، خطوة الفيزياء **120 Hz**.
- القيم الفعلية للسيارة موثّقة في `GODOT_MIGRATION_PLAN.md` (القسم 3.1).

## التراخيص

انظر `assets/THIRD_PARTY_LICENSES.md` و`LICENSES.md`. بعض الأصول (Renderpeople / RMCar26 / ithappy)
تحتاج مراجعة حقوقية قبل النشر العام.
