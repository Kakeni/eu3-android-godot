# Auditoría de Mecánicas Internas — Juego Base de EU3

- **Objetivo analizado (solo lectura)**: `eu3game.exe` (SHA-256 `92b6116cc651aab7d112ca51142d93bfa168c7f05110a23faacb1ea4e4fc07ad`, Ghidra 12.1.4 vía Craft Anything + verificación de apertura binaria REA) junto con `common/defines.txt`, `common/technology.txt`, `common/technologies/*.txt` y `common/static_modifiers.txt`.
- **Alcance estricto**: Juego base de Europa Universalis III (se excluyen magistrados/officials, facciones chinas, legitimidad, foco nacional de DLC y reformas del SIR).

## 1. Costo de Tecnología (`CTechnologyStatus`, `FUN_00615a10`)
- **Punto de entrada**: `FUN_00605350` (panel de presupuesto/tecnología, referencias a `TIME_AHEAD` en `0xbca918` y `TECH_NEXT_LEVEL` en `0xbca908`) llama a:
  - `FUN_00615a10`: cálculo de coste del siguiente nivel tecnológico (aritmética de punto fijo ×1000 con `DAT_00c418f0 = 1000.0`).
  - `FUN_00615610`: años adelantados (`average_year[level] - current_year`).
  - `FUN_00614f90`: multiplicador por tamaño del país (número de provincias `N`).
  - `FUN_00615200`: divisor efectivo por grupo tecnológico (`modifier` y `slow_limit`).
- **Constantes verificadas en `.rdata`**:
  - Coste base por intervalo de años entre niveles: `(year_next - year_cur) * 210.0` (`0xbcb300 = 210.0`), con ajuste temprano `0xbcb2f8 = 6.5` (0.65% por año hasta `year_next`).
  - **Penalización por adelantarse en fecha (`TIME_AHEAD`)**: `0xbc4150 = 200.5` → **`+20%` (+0.20) por cada año adelantado** respecto al `average_year` del nivel actual.
  - **Escalado por número de provincias (`FUN_00614f90`)**: tabla exacta en `0xbc4180..0xbc41c8`:
    - `1 prov`: `0.50` · `2`: `0.60` · `3`: `0.70` · `4`: `0.75` · `5`: `0.80` · `6`: `0.90` · `7`: `0.95` · `8`: `1.00`.
    - Para `N > 8`: `1.0 + 0.10 * (N / 8.0 - 1.0)` (`0xbc4140 = 100.5`, es decir `+1.25%` neto por provincia adicional).
  - **Grupo tecnológico (`common/technology.txt` + `FUN_00615200`)**: el coste se divide entre el modificador del grupo (`western = 1.0`, `eastern = 0.85`, `ottoman = 0.80`, `muslim = 0.75`, `indian = 0.50`, `chinese = 0.40`, `sub_saharan = 0.20`, `new_world = 0.10`), multiplicado por `(1.0 + technology_cost + branch_cost_mod)`.

## 2. Costo de Estabilidad (`-3` a `+3`)
- **Rutinas verificadas**: `FUN_008e81c0` (`policyview.cpp`, referencia a `STABILITY_COST` en `0xbc5080`) consulta `FUN_00608aa0` y `FUN_00608ac0`, aplicando un mínimo de `1.0` y duplicando coste en niveles positivos altos.
- **Componentes base (`common/static_modifiers.txt` + `common/religion.txt`)**:
  - Por provincia: `5` (`land_province`) + coste base por religión (`catholic/sunni/shiite = 20`, `orthodox = 15`, `protestant/reformed = 30`) + `+10` si cultura no aceptada + `+10` por tolerancia religiosa negativa, menos reducciones de edificios (`temple = -4`, `spy_agency = -2`).
  - Multiplicador por nivel actual de estabilidad (`+1`: ×1.5, `+2`: ×2.0) y modificadores globales (`stability_cost_modifier` de políticas e ideas nacionales).
- **Efectos de Estabilidad (`common/static_modifiers.txt`)**:
  - Impuestos globales: `+10%` por cada punto positivo (`+1..+3`).
  - Riesgo de revuelta global: `-1%` por cada punto de estabilidad (y `-1%` adicional en negativo: `-1 → +2%`, `-2 → +4%`, `-3 → +6%`).

## 3. Riesgo de Revuelta (Revolt Risk) y Rebeldes
- **Rutinas verificadas**: `sub_56da90` (`PW_REVOLT_RISK` @ `0xbc7bc0`), `sub_779970` (`REVOLT_RISK_HIGHER_THAN` @ `0xbdbb50`), `sub_8b0580` (`PROV_REVOLT_INSTANT` @ `0xbea3d4`) y clases `CRebelFaction` (`0xcf83b8`) / `CRebelType` (`0xcf8470`).
- **Fórmula mensual por provincia (`common/static_modifiers.txt` + `common/defines.txt`)**:
  - Estabilidad: `-stab` (y `-2 * stab` si `stab < 0`).
  - Tolerancia religiosa: base propia `+3` (`-3%` RR), hereje `-2` (`+2.5%`), pagana `-3` (`+3.75%`); misionero activo `+6%` RR.
  - Cultura no aceptada: `+1%` RR.
  - Nacionalismo (provincias recién conquistadas sin core): `+0.3%` por año restante (30 años iniciales = `+9%` máx., `_CDEF_YEARS_OF_NATIONALISM_ = 30`).
  - Fatiga de guerra (`war_exhaustion`): `+1%` RR por punto.
  - Ocupación enemiga: `+1%` RR.
  - Tropas amigas estacionadas: `-1.0%` por regimiento presente.
  - Edificios (`courthouse = -1%`), ideas (`bill_of_rights = -2%`) y políticas.
- **Disparo de revuelta**: si `RR > 0`, probabilidad mensual aproximada `RR / 12 %` (por chequeo mensual) de generar un ejército rebelde `REB` en la provincia que combate y asedia usando el motor de la Fase 3.
