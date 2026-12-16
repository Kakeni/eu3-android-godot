# Auditoría de Comercio, Centros de Comercio (CoT) y Eventos (MTTH) — Juego Base de EU3

- **Objetivo analizado (solo lectura)**: `eu3game.exe` (SHA-256 `92b6116cc651aab7d112ca51142d93bfa168c7f05110a23faacb1ea4e4fc07ad`, Ghidra 12.1.4 vía Craft Anything + apertura verificada en REA) junto con `common/defines.txt`, `common/tradegoods.txt`, `common/prices.txt` y `events/*.txt`.
- **Alcance estricto**: Juego base de Europa Universalis III (se excluyen ligas comerciales de DLC, magistrados, facciones chinas, legitimidad y decisiones exclusivas de expansiones).

## 1. Centros de Comercio (CoT) e Ingreso Comercial (`CCenterOfTrade`, `centeroftrade.cpp`)
- **Rutinas verificadas**:
  - `FUN_0053b800`: comprueba si algún país posee monopolio (`merchants >= _EDEF_COT_MONOPOLY_ = 6`).
  - `FUN_0053b8e0`: calcula la cuota anual del país en el CoT (`cot_value * effective_slots / max_slots * trade_efficiency`).
    - Lee `_EDEF_COT_MONOPOLY_` (índice `2` = **`6`** mercaderes) y `_EDEF_COT_MAX_LEVELS_` (índice `3` = **`20`** plazas).
    - Si el país tiene monopolio (`>= 6` mercaderes), suma todas las plazas vacías del CoT (`effective_slots = merchants + (20 - total_occupied)`).
    - Multiplica la cuota por el valor total del CoT (`FUN_00561ae0`), la eficiencia comercial (`FUN_005b0930`) y el modificador de ingreso comercial del país (`*(country+0x18)+0x2e8`).
  - `FUN_0053c430`: acumula el ingreso mensual del CoT dividiendo el ingreso anual entre `12` (`(val * 1000) / 12000` en punto fijo ×1000).
- **Constantes de `common/defines.txt`**:
  - `_EDEF_MERCHANT_COST_ = 5`, `_EDEF_MERCHANT_TIME_DISTANCE_ = 0.25`.
  - `_EDEF_MERCHANT_CHANCE_ = 0.35` (colocación base `35%` + `0.5 * TE` + `0.05 * estabilidad` + modificadores).
  - `_EDEF_MERCHANT_COMPETE_ = 0.50` (competencia base `50%` + `0.5 * (TE_propia - TE_rival)` + `(compete_propio - compete_rival)` + `(prestigio_propio - prestigio_rival) * 0.002` - `badboy * 0.02` + bono si es CoT propio).
  - `_EDEF_COT_MAX_LEVELS_ = 20`, `_EDEF_COT_MONOPOLY_ = 6` (desbloqueado en Tecnología Comercial Nv.15).

## 2. Evaluación de `mean_time_to_happen` (MTTH) (`meantimetohappen.cpp`)
- **Rutinas verificadas**:
  - `FUN_0073ab00`: analiza `days` (`*1`), `months` (`*30`, `0x1e`) y `years` (`*365`, `0x16d`) guardando el MTTH base en días en `this+0x08`, e instancia cada `CMTTHModifier` (`0x20` bytes) vía `FUN_0073a5c0`.
  - `FUN_0073a630(this, scope, pulse_days)`:
    1. Parte de `effective_days = base_days` (punto fijo ×1000).
    2. Recorre la lista de `CMTTHModifier` (`this+0x0c..0x10`), evalúa cada condición (`vtable+0x18`) y si se cumple multiplica `effective_days *= factor`.
    3. Calcula la probabilidad de disparo en el intervalo `pulse_days` (`param_3`) en partes por millón (`1,000,000`):
       `p_ppm = clamp((pulse_days * 1_000_000) / effective_days, 1, 1_000_000)` → **`p = clamp(pulse_days / effective_days, 1e-6, 1.0)`**.
