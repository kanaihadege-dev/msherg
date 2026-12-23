# drive — نسخة Godot (فرع godot-port)

هذا المشروع هو نقل لعبة القيادة من Unity إلى Godot 4.8، ويعمل على Windows وmacOS.

## التشغيل على الماك

```bash
git lfs install
git clone -b godot-port https://github.com/kanaiahadeg-dev/msherg.git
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

- `assets/cars/newcar3/` — سيارة المدينة `NewCar3` (FBX + مواد PBR: `NewCar3_Body_Mat.tres` / `NewCar3_Wheel_Mat.tres`).
- `assets/cars/newcar4/` — سيارة الطريق البدوي `NewCar4` (FBX + مواد PBR).
- `assets/road/` — شبكات الطريق الصحراوي المُصدَّرة من Unity (OBJ).
- `assets/terrain/` — نسائج الرمل (`RedSand_Color.png`, `RedSand_NormalGL.png`).
- `assets/city/` — مباني وطرق المدينة (`models/` و`textures/`) بما فيها `UrbanBuilding01.fbx` و`City_Asphalt_Albedo.png`.
- `assets/driver/` — شخصية السائق على القدمين (Renderpeople Eric) بنموذجها ونسيجها.
- `assets/audio/` — حلقات صوت CC0.
- `scripts/car/` — فيزياء السيارة، `city_car_visual.gd` (عجلات NewCar3)، و`car_visual.gd` (NewCar4).
- `scripts/camera/` — الكاميرا متعددة الزوايا.
- `scripts/world/` — الطريق اللانهائي، إعادة التدوير، تزيين الشارع الحضري (`city_road_decor.gd`)، ومواد المدينة (`city_materials.gd`).
- `scripts/player/` — حلقة المشي/الركوب/القيادة/الخروج في المدينة (`pedestrian.gd`) وشخصية السائق (`driver_model.gd`).
- `scripts/ui/` — HUD وقائمة المسارات ورسالة الدخول/الخروج العربية (`pedestrian_prompt.gd`).
- `scenes/` — `main.tscn`, `RouteSelect.tscn`, `Drive_Main.tscn` (بدوي، `Car.tscn` = NewCar4), `CityDrive.tscn` (حضري، `CityCar.tscn` = NewCar3 + مدينة `scenes/city/City.tscn`).

## الإعدادات المطابقة لـ Unity

- الجاذبية `(0, -9.81, 0)`، خطوة الفيزياء **120 Hz**.
- سيارة المدينة: كتلة 1200، مقاومة هواء 0، مقاومة دوران 0.05، صندوق تصادم ‏(2, 1.0524879, 4.5) عند (0, 0.726244, 0).
- المدينة: شارع 12 م بخطوط وأرصفة وحدود كما في `CityRoad_Prototype`، مبنى `UrbanBuilding01` عند (16, 0, ‑40)، شبكة شوارع غربية، برج نور عند (‑55, 0, ‑400) بمقياس 0.5، التوسعة الأمريكية (Maple Crossing / Northgate / Riverport)، ضباب 55→190 وسماء/إضاءة من مشهد Unity.
- ملاحظة محاور: موضع Unity `(x, y, z)` → Godot `(x, y, ‑z)`، ودوران Unity حول Y بزاوية `θ` → `180° − θ` في Godot (لأن مستورد FBX في Godot يعكس X محلياً).
- تفاصيل ما جُرّب فعلياً وما بقي: `PARITY_REPORT.md`.

## التراخيص

انظر `assets/THIRD_PARTY_LICENSES.md` و`LICENSES.md`. بعض الأصول (Renderpeople / RMCar26 / ithappy)
تحتاج مراجعة حقوقية قبل النشر العام.
