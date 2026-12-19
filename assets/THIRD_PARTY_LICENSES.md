# ASSETS LICENSES — Phase 1 & 2 (mobile racing game)

> All assets below are FREE. Source, URL, license, and commercial use are recorded.
> **Phase 2 UPDATE 2026-10-19**: Realistic Mobile Car #26 (Demo) now IMPORTED and IN USE as Assets/RealisticMobileCars - Pro3DModels/RMCar26/. ArcadeCar_CC0 fallback DELETED. Race scene built with track, camera, audio, environment. UI deferred (TMP recompile pending).

## 1) Official Unity packages (Package Manager)
| Package | Version | License | Commercial? |
|---|---|---|---|
| com.unity.inputsystem | 1.20.0 | Unity Companion License | Yes inside Unity projects |
| com.unity.cinemachine | 6.6.0 | Unity Companion License | Yes |
| com.unity.render-pipelines.universal (URP) | 17.6.0 | Unity Companion License | Yes |
| com.unity.ugui | 2.6.0 | Unity Companion License | Yes |
| com.unity.textmeshpro | 3.0.9 (in manifest, resolves on editor reload) | Unity Companion License | Yes |

## 2) Realistic Mobile Car #26 (Demo) by Surdov Vadym — NOW IMPORTED & IN USE ✅
- Status: **IMPORTED** at Assets/RealisticMobileCars - Pro3DModels/RMCar26/ — 4 body variants + 3 wheel prefabs, FBX meshes (9MB body), URP/Lit materials converted from Built-in Standard, LOD system (5 levels), mobile-ready.
- Source: Unity Asset Store (FREE Demo, no card) — you provided the import.
- URL: https://assetstore.unity.com/packages/3d/vehicles/land/realistic-mobile-car-26-demo-229336
- License: Unity Asset Store EULA (Demo is free; commercial use inside a Unity project per store terms).
- Mobile: textures clamped to 1024 + ASTC (Android/iPhone); LOD system (5 levels, LOD0 ~3.3k tris body, LOD4 ~94 tris); 4 wheels with rotors; ready for 30fps+ on mid devices.

## 3) EasyRoads3D Free v3 by AndaSoft — NOT NEEDED / NOT IMPORTED
- Kenney CityKitRoads road pieces (straight, bend, crossroad, roundabout, barriers, signs — ~193 files, CC0) cover simple oval circuit fully. EasyRoads3D Free optional for advanced spline roads later.

## 4) Environment textures — AmbientCG — DONE (1K)
- Path: Assets/ThirdParty/AmbientCG/ (Asphalt007, Grass004, Ground054 — each Color + NormalGL + Roughness + AO, 1K JPG)
- Source: https://ambientcg.com/ | License: **CC0** — commercial allowed, no attribution.
- Mobile: maxTextureSize 1024 + ASTC (Android/iPhone) + crunch applied.

## 5) Sky HDRI — Poly Haven — DONE (1K, verified)
- File: Assets/ThirdParty/PolyHaven/spruit_sunrise_1k.hdr (MD5 101e62113705da89b6fa2299385ce801 — matches dl.polyhaven.org official 1K)
- Source: https://polyhaven.com/ | License: **CC0** — commercial allowed.

## 6) Side props Low Poly — Kenney — DONE
- Assets/ThirdParty/Kenney/CityKitRoads/ (~193 files: road pieces, barriers, cones, poles, bridges, signs...) + Textures/colormap.png
- Assets/ThirdParty/Kenney/NatureKit/ (~248 files: trees, rocks...) + original License.txt
- Source: https://kenney.nl/assets | License: **CC0** — commercial allowed, attribution optional.
- Mobile: excellent (Low Poly + shared colormap → Static Batching/GPU Instancing ready).

## 7) Audio — DONE (CC0, generated in-project)
- Assets/ThirdParty/Audio/CC0_Generated/engine_loop_cc0.wav (88KB), skid_loop_cc0.wav (66KB), music_loop_cc0.wav (353KB) — **CC0, commercial allowed.**
- OLD files (source unknown) KEPT per your rule but NOT used: Audio/Engine/, Audio/Skid/, Audio/Music/.

## Free confirmation
- Everything imported/created is FREE: CC0 (AmbientCG/PolyHaven/Kenney/procedural audio) or Unity Companion License (UPM packages incl. TextMeshPro). No paid asset, no card requested. Car #26 Demo is FREE but required your Asset Store login click (done by you). All mobile limits applied.
