# Auditoría Naval y Colonial — `eu3game.exe` y Datos Originales

- **Objetivo analizado (solo lectura)**: `eu3game.exe` (SHA-256 `92b6116cc651aab7d112ca51142d93bfa168c7f05110a23faacb1ea4e4fc07ad`) + `common/defines.txt`, `common/technologies/naval.txt`, `common/units/*.txt`, `map/positions.txt` y `history/provinces/*.txt`.
- **Herramienta**: Craft Anything (modo Deep, solo lectura).

## 1. Arquitectura de Combate Naval (`CNavalCombat`)
- **Vtables MSVC RTTI** (evidencia `ev_de7aa94e...`):
  - `CNavalCombat`: TD `0xcf9fb4`, vtable `0xbcf734` (16 slots).
  - `CNavalCombatant`: TD `0xcfa0f8`, vtable `0xbcf944` (17 slots).
- **Herencia de bucle diario**: `CNavalCombat` reutiliza exactamente `CCombat::DailyUpdate` (`0x6bc700`) y `CCombat::CanRetreat` (`0x69fa50`):
  - Fases de **3 días** alternando **Fuego ↔ Choque**.
  - Tiradas de dado **0 a 9** (`idiv 10`) renovadas cada 3 días.
  - Mínimo **12 días** antes de poder retirarse manualmente.
- **Resolución de ronda naval (`CNavalCombatant::ExecuteRound` @ `0x6a7540`, evidencia `ev_d253d8fe...`)**:
  - Reutiliza la misma tabla base de daño **`sub_69f7f0`** (`[20..600]` para tirada neta `-2..+12`) y constantes de escala (`0xbc4150 = 200.5 -> 0.200`, `0xbc4140 = 100.5 -> 0.100`).
  - Aplica los atributos de barco (`base_cannons`, `hull_size`, `sail_speed`) y los multiplicadores de fase de `common/technologies/naval.txt` (nivel 3 en 1399: `bigship_fire=0.25, lightship_fire=0.25, galley_fire=0.25, transport_fire=0.25, bigship_shock=0.25, lightship_shock=0.5, galley_shock=0.7, transport_shock=0.5`).

## 2. Constantes Navales y Coloniales Confirmadas (`common/defines.txt`)
- **Barcos (coste / tiempo / velocidad / mantenimiento)**:
  - `big_ship` (`carrack`): coste `50`, `365` días, velocidad `6.0`, mantenimiento factor `0.08`.
  - `light_ship` (`barque`): coste `20`, `180` días, velocidad `10.0`, mantenimiento factor `0.08`.
  - `galley` (`galley`): coste `10`, `180` días, velocidad `4.0`, mantenimiento factor `0.03`.
  - `transport` (`cog`): coste `12`, `180` días, velocidad `6.0`, mantenimiento factor `0.02`.
- **Reparación naval**: `0.1` (`10%` del casco por mes al estar atracado en puerto propio).
- **Colonización**:
  - `COLONIST_COST = 20` (el jugador humano nunca se bloquea por costo gracias a su tesoro `∞`; la IA paga el costo real).
  - `COLONIST_CHANCE = 0.35`, `COLONIST_TIME = 0.4`, `COLONIAL_GROWTH = 50` habitantes/año, `COLONIAL_MAINTENANCE_FACTOR = 20` (mantenimiento anual base de colonia para la IA).
  - Umbral de ciudad/provincia completa: **1,000 habitantes**.
