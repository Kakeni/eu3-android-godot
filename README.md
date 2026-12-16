# Europa Universalis III (Juego Base) — Port Android ARM64 en Godot 4.7.2

![Godot 4.7.2](https://img.shields.io/badge/Godot-4.7.2-478CBF?logo=godotengine&logoColor=white)
![Android ARM64](https://img.shields.io/badge/Android-arm64--v8a-3DDC84?logo=android&logoColor=white)
![Renderer](https://img.shields.io/badge/Renderer-gl__compatibility%20(GLES3)-orange)
![Idioma](https://img.shields.io/badge/Idioma-Espa%C3%B1ol%20(UTF--8)-yellow)
![Release](https://img.shields.io/badge/Release-v1.0.0-blue)
![Estado](https://img.shields.io/badge/Estado-Abierto%20para%20continuar-success)

Reimplementación y port modular del **juego base de Europa Universalis III** para **Android ARM64** construido desde cero en **Godot 4.7.2** (`GDScript` + shaders `gl_compatibility`), utilizando datos, mapas, localizaciones y audio extraídos en modo solo lectura desde una instalación local de PC (sin modificar `eu3game.exe` ni los archivos originales).

---

## Estado del proyecto y aviso para quien quiera continuarlo

> [!NOTE]
> **Este proyecto se deja aquí completamente funcional con todo su código fuente, shaders, scripts de extracción, auditorías técnicas y pipeline de compilación para quien quiera continuarlo, hacer fork, mejorarlo o ampliarlo.**
>
> El port ya compila en un APK ARM64 instalable (`v1.0.0`), supera la suite completa de pruebas (`299/299 SMOKE OK` y `47/47 CLOCK_AI OK`) y permite jugar campañas completas desde cualquier fecha entre 1399 y 1821. Queda abierto como base sólida para seguir evolucionándolo.

### Ideas y áreas abiertas para continuar el port
- **Ampliar eventos históricos (DHE) y decisiones:** sumar más cadenas dinámicas por región y siglo sobre `godot/data/eu4_dhe_events.json`.
- **Modo económico configurable para el jugador:** actualmente el jugador humano conserva `Tesoro: ∞` mientras toda la IA opera con economía real; se puede añadir un selector opcional en el Lobby para jugar con economía finita también en humano.
- **Adaptación UI en pantallas compactas o plegables:** ajustar paneles secundarios y escalado de fuentes para diagonales menores de 6 pulgadas.
- **Soporte opcional para expansiones de EU3:** extender los extractores en `tools/` y sistemas en `godot/scripts/systems/` si se desea cubrir mecánicas de expansiones posteriores al juego base.
- **Traducción multiidioma:** reutilizar la columna de idiomas de los `.csv` originales además del español UTF-8 actual.
- **Optimización extra en GPU móviles de gama baja:** ajustar niveles de detalle de bosques (`MultiMeshInstance3D`), densidad de iconos y cachés de etiquetas.

---

## Capturas reales (Godot 4.7.2 — `gl_compatibility`)

| Vista Atlas de Europa (Modo Político alejado) | Modo Político de cerca (Islas Británicas, 1453) |
| :---: | :---: |
| ![Vista Atlas de Europa](docs/screenshots/01_atlas_europa.png) | ![Modo Político de cerca](docs/screenshots/02_politico_cerca.png) |
| *Transición cartográfica con textura de pergamino, cuadrícula de latitud/longitud, nombres curvos de países y minimapa pergamino.* | *Relieve/nieve bajo colores políticos envejecidos, coronas doradas en capitales, puertos circulares, nombres de mares, ejércitos y flotas 3D.* |

| Modo Terreno de cerca (Francia y Canal, 1453) | Partida en vivo a velocidad 5x con crónica IA |
| :---: | :---: |
| ![Modo Terreno de cerca](docs/screenshots/03_terreno_francia_1453.png) | ![Velocidad 5x e IA en vivo](docs/screenshots/04_velocidad5_ia_vivo.png) |
| *Praderas, ríos, bosques instanciados, castillos/fortalezas con banderas nacionales y soldados 3D con heráldica por país.* | *Simulación a velocidad 5x con presupuesto de tiempo acotado por fotograma y registro cronológico de diplomacia IA en español.* |

| Selector histórico (1399–1821) y opciones estilo EU4 | Evento Histórico Dinámico (100 % en español UTF-8) |
| :---: | :---: |
| ![Lobby de épocas y opciones](docs/screenshots/05_lobby_epocas_opciones.png) | ![Evento DHE La Boda Ibérica](docs/screenshots/06_evento_dhe_boda_iberica.png) |
| *Marcadores históricos (`1492 · El Nuevo Mundo`), ajuste de año/mes/día y opciones de partida (`Normal`/`Ironman`, `Naciones Afortunadas`, `Dificultad`).* | *Cadena DHE con continuidad (`flags`, eventos diferidos) y descripción clara de los efectos de cada opción.* |

---

## Cómo se realizó el port (Proceso técnico paso a paso)

Este port sigue una arquitectura limpia en cuatro fases, separando por completo la lectura de los archivos originales de PC del motor ejecutable en Godot:

### 1. Auditoría en modo solo lectura del juego base
Se documentaron las reglas, fórmulas y estructuras del juego base de **Europa Universalis III** sin alterar ningún archivo original ni `eu3game.exe`:
- Combate terrestre, unidades y terrenos: [docs/combat_formulas_audit.md](docs/combat_formulas_audit.md)
- Flotas, puertos, transporte, Terra Incognita y colonización: [docs/naval_colonial_audit.md](docs/naval_colonial_audit.md)
- Diplomacia, relaciones, Casus Belli, warscore y tratados de paz: [docs/diplomacy_audit.md](docs/diplomacy_audit.md)
- Tecnología, estabilidad, ideas, consejeros, edificios y religión: [docs/internal_mechanics_audit.md](docs/internal_mechanics_audit.md)
- Comercio (CoT) y sistema de eventos: [docs/trade_events_audit.md](docs/trade_events_audit.md)
- Comportamiento de IA y serialización de partidas: [docs/ai_save_audit.md](docs/ai_save_audit.md)
- Diseño de los bloques iniciales del port: [docs/bloques_1_3.md](docs/bloques_1_3.md)

### 2. Pipeline de extracción y compilación de datos (Python + Godot)
Los scripts de `tools/` y `scripts/` leen la copia original de EU3 en modo solo lectura y generan recursos compactos y autocontenidos dentro de `godot/data/`, `godot/assets/` y `godot/audio/` (garantizando **0 rutas absolutas de Windows** en runtime; el juego solo usa `res://` y `user://`):
- `tools/preprocess_eu3.py`: procesa mapa de provincias (`provinces.bmp`, `definition.csv`, `adjacencies.csv`), fronteras, regiones marítimas y datos base.
- `scripts/build_history_timeline.py`: indexa el historial cronológico (`history/provinces/`, `history/countries/`, `history/diplomacy/`, `history/wars/`, `common/bookmarks.txt`, `common/defines.txt`) en un índice comprimido rápido (`history_timeline.json.gz` + `bookmarks.json`) para cambiar de época en móvil sin congelamientos.
- `tools/audit_and_build_events_es.py`: convierte localizaciones `Windows-1252 / Latin-1 → UTF-8` (columna `SPANISH`), resuelve variables y elimina claves crudas (`EVTNAME*` / `EVTDESC*` / `EVTOPT*`).
- `tools/extract_country_profiles.py`, `tools/extract_diplomacy_history.py`, `tools/extract_authenticity_pack.py`: extraen perfiles históricos de países, diplomacia inicial, monarcas y banderas/escudos.
- `tools/extract_forests.py`, `tools/extract_ui_pc.py`, `tools/extract_audio.py`: extraen bosques, recursos gráficos de interfaz y convierten música/SFX originales a `.ogg` ligero.
- `tools/generate_map3d.py` y `tools/generate_models3d.gd`: generan el mapa de alturas/normales 3D y modelos 3D ligeros (ejércitos, flotas, fortalezas) aptos para GPU móvil.
- `tools/validate_data.py`: valida integridad y consistencia de todos los archivos compilados en `godot/data/`.

### 3. Reconstrucción del motor en Godot 4.7.2 (`gl_compatibility` / ARM64)
- **Autoloads principales** (`godot/project.godot`):
  - `GameData` (`godot/scripts/game_data.gd`): datos estáticos inmutables de provincias, países, unidades, terrenos y marcadores.
  - `GameClock` (`godot/scripts/game_clock.gd`): calendario diario, pausa (`Pausado`) y velocidades `1x`–`5x` (velocidad `5x` con presupuesto fijo de simulación por fotograma para no congelar el táctil en Android).
  - `GameState` (`godot/scripts/game_state.gd`): estado mutable de campaña, `flags`, guerras, unidades, colonias y regla de economía (`Tesoro: ∞` exclusivo del jugador humano activo; economía real con préstamos, inflación y mantenimiento para toda la IA).
- **Sistemas desacoplados (`godot/scripts/systems/`):** economía, ejércitos, combate terrestre, asedios/desgaste, reclutamiento/manpower, sistema naval/transporte, colonización/Terra Incognita, diplomacia completa, tecnología/políticas, comercio (CoTs), eventos (DHEs, pulsos `on_action`, ideas, provinciales y Desastres), IA estratégica/táctica con *time-slicing* y guardado/carga GZIP en `user://saves/` (modos `Normal` e `Ironman`).
- **Gráficos 3D y shaders GLES3 (`godot/shaders/`):**
  - *World wrap* horizontal infinito sin cortes en el Pacífico ni polígonos cruzados, con blindaje de frustum culling y restauración de escena al pausar/reanudar la app en Android (`NOTIFICATION_APPLICATION_RESUMED`).
  - Shaders ligeros para terreno (`map3d_terrain.gdshader`), agua (`map3d_water.gdshader`), mapa político con relieve, nieve invernal y rayado diagonal de ocupación (`province_map.gdshader`), cuadrícula atlas al alejar (`atlas_grid.gdshaderinc`), heráldica en soldados (`soldier_heraldry.gdshader`), banderas ondeantes (`flag_wave.gdshader`) y escudos (`shield_mask.gdshader`).
- **Interfaz móvil:** soporte de *Safe Area*, botón Atrás en Android, minimapa estilo pergamino sincronizado con el *world wrap*, crónica inferior en español y paneles completos de Gobierno, Provincia, Diplomacia, Paz, Comercio, Eventos y Opciones.

### 4. Pruebas automatizadas y exportación ARM64
- Suite de humo con renderizado real `gl_compatibility` (`godot/tests/smoke_test.gd`): **299/299 `SMOKE OK`** (`0` errores de shaders/GDScript, `0` rutas absolutas de Windows en runtime y verificación exacta de mayúsculas/minúsculas en `res://`).
- Benchmark de reloj e IA (`godot/tests/clock_ai_test.tscn`): **47/47 `CLOCK_AI OK`**.
- Exportación y firma automatizada (`build_apk.ps1` + `godot/export_presets.cfg`): APK firmado ARM64-v8a verificado con `apksigner` v2/v3, excluyendo archivos de prueba y referencias (`tests/*`, `refs_visuales/*`).

---

## Descarga rápida (APK Android ARM64)

Si solo quieres probar el juego en tu teléfono Android (`arm64-v8a`):
- Descarga **`eu3_base_arm64.apk`** (`46.29 MB`) desde el Release oficial: **[Release v1.0.0 — EU3 Base Android (ARM64)](https://github.com/Kakeni/eu3-android-godot/releases/tag/v1.0.0)**

---

## Guía para compilar y continuar el desarrollo

### Requisitos
- **Godot 4.7.2** (estándar + plantillas de exportación Android `4.7.2.stable`).
- **Android SDK** (`build-tools` con `apksigner`) y **JDK 17** (`keytool`) si vas a compilar el APK.
- **Python 3** (únicamente si deseas volver a ejecutar los scripts de extracción en `tools/` o `scripts/` sobre una copia local de EU3).

> [!TIP]
> El repositorio ya incluye los recursos compilados dentro de `godot/data/`, `godot/assets/` y `godot/audio/`, por lo que puedes abrir `godot/project.godot` directamente en Godot 4.7.2 y trabajar en el juego sin necesidad de volver a ejecutar el pipeline de extracción.

### 1. Abrir en Godot y ejecutar pruebas
Desde la carpeta raíz del repositorio (`eu3_android/`):

```powershell
# Suite de humo completa (render real gl_compatibility, 299 checks)
Godot_v4.7.2-stable_win64_console.exe --path .\godot --rendering-driver opengl3 --resolution 1280x720 -- --smoke --out=C:\temp\smoke.png

# Benchmark de reloj (velocidades 0–5) e IA
Godot_v4.7.2-stable_win64_console.exe --path .\godot .\tests\clock_ai_test.tscn --rendering-driver opengl3
```

### 2. Compilar el APK ARM64 en un paso
Coloca el binario de consola de Godot 4.7.2 en `.tools/godot/Godot_v4.7.2-stable_win64_console.exe` (excluido de Git) o ajusta la ruta en `build_apk.ps1`, y ejecuta:

```powershell
.\build_apk.ps1
```

Esto generará el APK firmado en `build/eu3_base_arm64.apk` y validará la firma con `apksigner`.

### 3. Regenerar datos desde tu copia local de EU3 (opcional)
Si colocas `eu3_android/` dentro de la carpeta raíz de tu instalación de Europa Universalis III (juego base):

```powershell
python tools/preprocess_eu3.py
python scripts/build_history_timeline.py
python tools/audit_and_build_events_es.py
python tools/validate_data.py
python tools/extract_audio.py
```

---

## Estructura del repositorio

```text
eu3_android/
├── godot/
│   ├── project.godot          # Configuración Godot 4.7.2 (gl_compatibility, Autoloads)
│   ├── export_presets.cfg     # Preset Android arm64-v8a (excluye tests/ y refs_visuales/)
│   ├── scenes/                # Escena principal del mapa y juego
│   ├── scripts/               # Autoloads, UI, cámara/world wrap y sistemas (systems/)
│   ├── shaders/               # Shaders GLES3 (terreno, agua, mapa político, atlas, heráldica)
│   ├── data/                  # Datos compilados del juego base (JSON / GZIP)
│   ├── assets/                # Banderas, UI extraída, mapas normales/altura, modelos 3D
│   ├── audio/                 # Música y efectos en formato OGG
│   └── tests/                 # smoke_test.gd, clock_ai_test.tscn, gallery_capture.gd
├── tools/                     # Scripts de extracción y generación (Python / GDScript)
├── scripts/                   # Indexador cronológico histórico y utilidades de flujo
├── docs/                      # Auditorías técnicas de EU3 y capturas (screenshots/)
├── refs_visuales/             # Referencias visuales usadas en el diseño (excluidas del APK)
├── base_1x/                   # Prototipo inicial 1x de referencia
├── build_apk.ps1              # Script automatizado de exportación y firma ARM64
└── ROADMAP.md                 # Hoja de ruta técnica detallada por fases (Fases 1 a 9)
```

---

## Nota legal

Este repositorio es un proyecto técnico independiente de port/reimplementación para fines personales y educativos. **Europa Universalis III** es propiedad de **Paradox Interactive**; este proyecto no está afiliado ni respaldado por Paradox Interactive y no distribuye el ejecutable original (`eu3game.exe`).
