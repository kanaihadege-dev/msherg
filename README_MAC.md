# drive — نسخة Godot (فرع godot-port)

هذا المشروع هو نقل لعبة القيادة من Unity إلى Godot 4.8، ويعمل على Windows وmacOS.

## التشغيل على الماك

```bash
git lfs install
git clone -b godot-port https://github.com/kanaihadege-dev/msherg.git
cd msherg
```

ثم افتح `project.godot` في **Godot 4.8** واضغط **F5** (المشهد الرئيسي `scenes/main.tscn` يفتح قائمة المسارات).

> إذا ظهرت أصول مفقودة أو مواد وردية: `Editor → Project → Reimport All`.

## التحكم

| الإجراء | المفاتيح |
|---|---|
| تسارع / فرامل (وفي المشي: أمام / خلف) | `W` / `S` أو الأسهم |
| توجيه (وفي المشي: يمين / يسار) | `A` / `D` أو الأسهم |
| فرامل اليد | `Space` |
| ركوب السيارة / الخروج منها (في المدينة) | `E` / `F` |
| تبديل الكاميرا | `C` أو `1`–`4` |
| إظهار/إخفاء الـ HUD | `H` |
| إعادة السيارة إلى الطريق | `R` |

## بنية المشروع

- `assets/cars/` — نماذج السيارات (FBX) والنسوج ومواد PBR (`NewCar4_*_Mat.tres`).
- `assets/road/` — شبكات الطريق الصحراوي المُصدَّرة من Unity (OBJ).
- `assets/terrain/` — نسائج الرمل (`RedSand_Color.png`, `RedSand_NormalGL.png`).
- `assets/city/` — مباني وطرق ومركبات المدينة + `textures/` (مواد PBR منقولة من Unity).
- `assets/audio/` — حلقات صوت CC0.
- `scripts/car/` — فيزياء السيارة والأسطح والصوت والمؤثرات و`car_visual.gd` (مواد الهيكل والعجلات).
- `scripts/camera/` — الكاميرا متعددة الزوايا.
- `scripts/world/` — الطريق اللانهائي، إعادة التدوير، تزيين الشارع الحضري (`city_road_decor.gd`)، مواد المدينة (`city_materials.gd`)، وحركة مرور المدينة (`city_flow.gd`).
- `scripts/player/` — حلقة المشي/الركوب/القيادة/الخروج في المدينة.
- `scripts/ui/` — HUD وقائمة المسارات.
- `scenes/` — `main.tscn`, `RouteSelect.tscn`, `Drive_Main.tscn`, `CityDrive.tscn`.

## الإعدادات المطابقة لـ Unity

- الجاذبية `(0, -9.81, 0)`، خطوة الفيزياء **120 Hz**.
- القيم الفعلية للسيارة موثّقة في `GODOT_MIGRATION_PLAN.md` (القسم 3.1).
- تفاصيل ما جُرّب فعلياً وما بقي: `PARITY_REPORT.md`.

## التراخيص

انظر `assets/THIRD_PARTY_LICENSES.md` و`LICENSES.md`. بعض الأصول (Renderpeople / RMCar26 / ithappy)
تحتاج مراجعة حقوقية قبل النشر العام.
