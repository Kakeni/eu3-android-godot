# Auditoría Diplomática, Warscore y Paz — Juego Base de EU3

- **Objetivo analizado (solo lectura)**: `eu3game.exe` (SHA-256 `92b6116cc651aab7d112ca51142d93bfa168c7f05110a23faacb1ea4e4fc07ad`) + `common/defines.txt` + `history/diplomacy/*.txt`.
- **Alcance estricto**: Mecánicas del **juego base de EU3** (se excluyen esferas de influencia, shogunato, facciones chinas, dinastías/legitimidad y reformas del SIR).

## 1. Clases y Puntos de Entrada Verificados en `eu3game.exe`
- `CWar`: TD `0xcf9f18`, vtable `0xbcf464` (evidencia `ev_5fd4104e...`), rutina `0x6972c0` (`ev_060c6527...`).
- `CPeaceOffer`: TD `0xcf9c88`, vtable `0xbcd134` (evidencia `ev_1115dd6b...`), aplicación de tratados en `0x687480` (`ev_f9e2b930...`).
- `CWarScoreTrigger`: `0x7945a0` (`ev_1d8fd1c8...`, referencias a `WARSCORE_MORE_THAN` / `WARSCORE_LESS_THAN`).

## 2. Constantes Diplomáticas del Juego Base (`common/defines.txt`)
- **Tregua (juego base)**: **5 años** (1,825 días) entre los beligerantes al firmar la paz.
- **Límite de reputación / infamia (Badboy)**: `25.0` (`_CDEF_BADBOY_LIMIT_`).
- **Costes en warscore de términos de paz**:
  - Cesión de provincia ocupada: proporcional al impuesto base (`clamp(8 + base_tax * 2, 8, 40)`, capital `+10`).
  - Vasallización forzada: coste combinado de provincias del objetivo (acotado `15..90`).
  - Liberar vasallo: `5` (`_DDEF_PEACE_COST_RELEASE_`) + provincias del vasallo.
  - Anular tratados: `10` (`_DDEF_PEACE_COST_ANNUL_`).
  - Indemnización en ducados: `1` punto de warscore por bloque de `25` ducados (`_DDEF_PEACE_COST_GOLD_STEP_`).
- **Infamia y Prestigio de paz**:
  - Exigir provincia sin núcleo (core): `+4` badboy (`_DDEF_PO_DEMAND_PROVINCES_BADBOY_`), con núcleo: `0` badboy; `+5` prestigio (`0.05`).
  - Vasallización forzada: `+4` badboy (`_DDEF_PO_BECOME_VASSAL_BADBOY_`), `+10` prestigio (`0.10`).
  - Anular tratados: `0` badboy, `+5` prestigio.

## 3. Cálculo de Warscore (`-100%` a `+100%`) y Aceptación IA
- **Batallas (terrestres y navales)**: acumulable hasta `±40%` según bajas/barcos hundidos de cada batalla ganada.
- **Ocupaciones**: suma del valor de provincias enemigas ocupadas (con bono `+15%` por capital enemiga), alcanzando `100%` al ocupar todas las provincias del rival.
- **Bloqueos navales**: `+2%` por puerto enemigo bloqueado por flota hostil en zona marítima adyacente (hasta `±25%`).
- **Aceptación de paz IA**: acepta Paz Blanca si `warscore >= -5` (o `>= -15` tras 180 días); acepta exigencias de coste `C` cuando `warscore >= C` (margen `+5` si su capital está ocupada o `warscore >= 85`).
