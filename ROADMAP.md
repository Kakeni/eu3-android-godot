# Hoja de Ruta Técnica — Port Modular de Europa Universalis III (Juego Base) a Android (Godot 4)

Port completo estrictamente del **juego base de Europa Universalis III** en Godot 4, reutilizando exclusivamente los datos derivados del juego original sin modificar los archivos ni `eu3game.exe`.
Quedan excluidas las mecánicas exclusivas de expansiones/DLCs (esferas de influencia, dinastías/legitimidad, reformas del SIR, Shogunato, Mandato Celestial, magistrados, etc.).

## Arquitectura de Autoloads y Sistemas

```
res://scripts/
├── game_data.gd        # Autoload 1: Datos estáticos inmutables (provincias, países, unidades, terrenos, diplomacia inicial, defines)
├── game_clock.gd       # Autoload 2: Calendario diario, pausa, velocidades 1x–5x (day_passed, month_passed, year_passed)
├── game_state.gd       # Autoload 3: Estado mutable de la partida (países, provincias, ejércitos, flotas, diplomacia, guerras, colonias, tesoro ∞ jugador)
└── systems/            # Módulos puros desacoplados que operan sobre GameState y GameClock
    ├── economy_system.gd     # Fase 2 + 4 + 5: Impuestos, tributo de vasallos, mantenimiento terrestre/naval/colonial (∞ jugador vs real IA)
    ├── army_system.gd        # Fase 2 + 3A + 5: Regimientos reales, moral, acceso militar y movimiento terrestre
    ├── combat_system.gd      # Fase 3A + 5: Combate terrestre (eu3game.exe) y registro de batallas en guerras/warscore
    ├── siege_system.gd       # Fase 3B: Desgaste (atrición), fortalezas, asedios y ocupación visual
    ├── recruitment_system.gd # Fase 3B: Soldadesca (manpower), refuerzos mensuales y reclutamiento táctil
    ├── naval_system.gd       # Fase 4: Flotas, puertos, combate naval, desgaste/reparación y transporte de ejércitos
    ├── colonial_system.gd    # Fase 4: Terra Incognita, exploración y colonización progresiva hasta 1,000 hab.
    ├── diplomacy_system.gd   # Fase 5: Relaciones (-200..+200), diplomáticos, alianzas, acceso, vasallaje, Casus Belli, warscore, paz y treguas (5 años)
    ├── tech_system.gd        # Fase 6: Tecnología, estabilidad, políticas internas, ideas nacionales, consejeros, edificios base, religión y rebeldes
    ├── trade_system.gd       # Fase 7: Centros de Comercio (CoT) y mercaderes del juego base
    ├── event_system.gd       # Fase 7: Intérprete de eventos históricos del juego base
    ├── ai_system.gd          # Fase 8: IA estratégica, económica, militar y diplomática del juego base
    └── save_system.gd        # Fase 8: Serialización y carga de partidas en user://saves/
```

## Plan de 9 Fases (Juego Base de EU3)

1. **Fase 1 — Mapa táctil y datos reales (Completada)**
   - Preprocesamiento de `provinces.bmp`, `definition.csv`, `adjacencies.csv`, `common/countries/`, `history/provinces/`, `localisation/` y `gfx/flags/`.
   - Shader `province_map.gdshader`, cámara táctil/ratón y panel inferior de provincia.

2. **Fase 2 — Selección de país, reloj pausable, economía base y movimiento de ejércitos (Completada)**
   - Selección inicial con botón **Jugar**, HUD superior táctil, economía mensual con **tesoro infinito (`∞`) exclusivo para el jugador** y marcha terrestre con flechas.

3. **Fase 3 — Combate terrestre, desgaste, reclutamiento, soldadesca, fortalezas y asedios (Completada)**
   - **Fase 3A (Completada)**: auditoría de `eu3game.exe` (`docs/combat_formulas_audit.md`), 237 unidades, 16 terrenos, regimientos reales, batallas Fuego/Choque y `BattlePanel`.
   - **Fase 3B (Completada)**: límite de suministro, atrición, fortalezas (`fort1..fort6`), asedios por ciclos (`SiegePanel`), ocupación diagonal en shader (`occ_lut`), manpower (`MP`), refuerzos y reclutamiento táctil.

4. **Fase 4 — Flotas navales, zonas marítimas, transporte, exploración y colonización (Completada)**
   - Auditoría naval (`docs/naval_colonial_audit.md`), 640 puertos (`positions.txt`), astillero, flotas, desgaste/reparación, combate naval, transporte de ejércitos, Terra Incognita (`ti_lut`) y colonización hasta 1,000 hab.

5. **Fase 5 — Diplomacia completa, guerras, warscore y tratados de paz (Completada)**
   - Historial diplomático inicial (`history/diplomacy/`), contador `Dip` en HUD, reputación (badboy) y prestigio.
   - Relaciones (`-200` a `+200`), alianzas, matrimonio real, acceso militar, vasallaje con tributo mensual, regalo (oro `∞` jugador vs real IA), insulto, garantía, advertencia y Casus Belli del juego base (cores, garantía, insulto).
   - Guerras completas con llamado a aliados/vasallos, `warscore` (`-100%..+100%` por batallas, ocupaciones y bloqueos), panel de negociación de paz (Paz Blanca, cesión de provincias, vasallización forzada, liberar vasallos, anular tratados, ducados) y treguas de 5 años.

6. **Fase 6 — Tecnología, estabilidad, políticas internas, ideas nacionales, consejeros, edificios base, religión y rebeldes (Completada)**
   - Inversión presupuestaria del juego base (5 tecnologías + estabilidad `-3..+3`), deslizadores de políticas internas, ideas nacionales, consejeros, edificios del juego base (sin magistrados), misioneros y rebeldes.

7. **Fase 7 — Comercio (Centros de Comercio y mercaderes) e intérprete de eventos del juego base (Completada)**
   - Centros de Comercio (CoTs), envío/competencia de mercaderes e ingresos comerciales.
   - Motor de eventos históricos del juego base (MTTH, triggers y efectos).

8. **Fase 8 — Inteligencia Artificial completa y sistema de Guardar/Cargar partidas (Completada)**
   - IA completa para economía real, diplomacia, guerras, paz, comercio y colonización.
   - Guardado y carga íntegra de `GameState` y `GameClock` en `user://saves/`.

9. **Fase 9 — Audio y música original, pulido de interfaz móvil, optimización y exportación final del APK (Completada)**
   - Música y efectos originales de EU3 convertidos a OGG ligero (`AudioSystem` con controles persistentes en `user://settings.cfg`).
   - Safe Area móvil, 4 modos de mapa base (Político, Religioso, Diplomático, Comercial), botones completos de `WarPeacePanel` (*Liberar vasallo* y *Ofrecer oro*), botón Atrás y pausa automática en segundo plano.
   - Exportación ARM64 automatizada y verificada (`eu3_android/build/eu3_base_arm64.apk` + `build_apk.ps1`).
