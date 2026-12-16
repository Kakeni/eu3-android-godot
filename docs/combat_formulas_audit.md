# Auditoría de Fórmulas de Combate Terrestre — `eu3game.exe`

- **Objetivo analizado (solo lectura)**: `eu3game.exe` (PE32 x86, 10 173 952 bytes)
- **SHA-256**: `92b6116cc651aab7d112ca51142d93bfa168c7f05110a23faacb1ea4e4fc07ad`
- **Herramientas**: Craft Anything (modo Deep, análisis estático sobre PE/pseudo-C/ensamblador) + inspección directa de RTTI/`.rdata` y archivos de texto originales (`common/defines.txt`, `common/technologies/land.txt`, `common/static_modifiers.txt`, `map/terrain.txt`).
- **Regla respetada**: `eu3game.exe` y los datos originales del juego no fueron modificados ni ejecutados.

## 1. Clases y Vtables (MSVC RTTI)

| Clase C++ | TypeDescriptor | Vtable | Evidencia |
|---|---|---|---|
| `CCombat` | `0xcf9f80` | `0xbcf6a4` (16 slots) | `ev_2e338f52...` |
| `CLandCombat` | `0xcf9f98` | `0xbcf6ec` (16 slots) | `ev_54ec6d62...` |
| `CCombatant` | `0xcfa0dc` | `0xbcf8fc` (17 slots) | `ev_2e338f52...` |
| `CLandCombatant` | `0xcfa118` | `0xbcf98c` (17 slots) | `ev_54ec6d62...` |

## 2. Alternancia de Fases, Duración y Dados (`CCombat::DailyUpdate` @ `0x6bc700`)

Evidencia: `ev_74fdbdf1...`, `ev_6dd66306...`

- **Contador total de días**: `[this + 0x18]` se incrementa en 1 cada día de batalla (`inc dword ptr [esi+0x18]`).
- **Día dentro de la fase actual**: `[this + 0x14]` empieza en `-1` antes del primer día; al entrar al día 1 pasa a `0` tras tirar dados iniciales y comprobar overrun instantáneo (`sub_6bc400`).
- **Duración de cada fase**: **3 días** exactos (`cmp dword ptr [esi+0x14], 3` @ `0x6bc77b`).
- **Alternancia Fuego ↔ Choque**: al cumplirse los 3 días (`>= 3`), se reinicia `[esi+0x14] = 0` y se alterna `[esi+0x1c]` entre `0` (**Fuego**) y `1` (**Choque**) mediante `cmp [esi+0x1c], 0; sete dl; mov [esi+0x1c], edx` (`0x6bc7b5..0x6bc7be`).
- **Tirada de dado**: ambos bandos tiran un dado de **0 a 9** (`mov ecx, 0xa; idiv ecx` -> resto en `edx`, guardado en `[combatant + 0x30]`) el día 1 y en cada cambio de fase cada 3 días.

## 3. Rejilla de Batalla y Modificadores de Línea (`CLandCombatant::ExecuteRound` @ `0x6a7eb0`)

Evidencia: `ev_c66c1c81...`, `ev_61084743...` (`sub_6a3380`)

- **Despliegue**: 32 slots frontales (`[this + 0x70]`) y 32 slots de retaguardia (`[this + 0xf0]`), recorriendo 30 posiciones centradas (`0..0x1e` alrededor del centro `+0xb0`).
- **Línea frontal**: obtiene el modificador `military[0x21]` = **`1.0`** (`_MDEF_FRONT_LINE_MODIFIER_` en `common/defines.txt`).
- **Línea de retaguardia**: solo dispara la **artillería** (`*(uint32_t*)(unit_def + 0x24) == 2`) con el modificador `military[0x22]` = **`0.5`** (`_MDEF_BACK_LINE_MODIFIER_` en `common/defines.txt`).

## 4. Tabla Base de Bajas y Moral (`sub_69f7f0`)

Evidencia: `ev_37d0eebe...` + volcado de `.rdata` (`0xbc4128`..`0xbc4190`)

`sub_69f7f0` toma `net_roll`, calcula `idx = clamp(net_roll + 2, 0, 14)` (rango `net_roll` de `-2` a `+12`) y devuelve el valor truncado (`floor` en punto fijo escala `1000`):

| `net_roll` | Índice | Dirección `.rdata` | Valor `double` | Punto fijo (`/1000`) |
|---:|---:|---|---:|---:|
| ≤ -2 | 0 | `0xbc4128` | `20.5` | `20` (`0.020`) |
| -1 | 1 | `0xbcf698` | `40.5` | `40` (`0.040`) |
| 0 | 2 | `0xbcf690` | `60.5` | `60` (`0.060`) |
| +1 | 3 | `0xbc9140` | `80.5` | `80` (`0.080`) |
| +2 | 4 | `0xbc4140` | `100.5` | `100` (`0.100`) |
| +3 | 5 | `0xbc4278` | `120.5` | `120` (`0.120`) |
| +4 | 6 | `0xbcf688` | `160.5` | `160` (`0.160`) |
| +5 | 7 | `0xbc4150` | `200.5` | `200` (`0.200`) |
| +6 | 8 | `0xbc4158` | `250.5` | `250` (`0.250`) |
| +7 | 9 | `0xbc4160` | `300.5` | `300` (`0.300`) |
| +8 | 10 | `0xbc4288` | `350.5` | `350` (`0.350`) |
| +9 | 11 | `0xbc4170` | `400.5` | `400` (`0.400`) |
| +10 | 12 | `0xbc4178` | `450.5` | `450` (`0.450`) |
| +11 | 13 | `0xbc4180` | `500.5` | `500` (`0.500`) |
| ≥ +12 | 14 | `0xbc4190` | `600.5` | `600` (`0.600`) |

## 5. Cálculo Diario de Bajas y Daño a Moral (`sub_6a33d0`)

Evidencia: `ev_37d0eebe...`, `ev_4d7a96ee...` (`sub_b5e310`), `ev_638bc80d...` (`sub_b5e700`), `ev_0e03520c...` (`sub_b5e640`)

Constantes globales inicializadas en CRT:
- `0xd20230` (desde `0xbc4150`, `200.5` → `200 / 1000`): **`strength_mult = 0.200`**
- `0xd20238` (desde `0xbc41f8`, `1750.5` → `1750 / 1000`): **`morale_mult = 1.750`**
- `0xd201ec` (desde `0xbc41d8`, `1250.5` → `1250 / 1000`): **`tactics_combined_bonus = 1.250`**
- Divisor de moral máxima en `0x6a38eb` (`idiv 0xbb8` = `3000`): **`morale_divisor = 3.0`**

Fórmulas aplicadas por regimiento atacante contra su objetivo en la fase actual (`0 = Fuego`, `1 = Choque`):

1. **Tirada neta de bajas**:
   $$\text{net\_roll}_{\text{str}} = \text{dado}(0..9) + \text{pip\_ataque\_fase} - \text{pip\_defensa\_fase} - \lfloor\text{pip\_def\_artillería\_trasera}/2\rfloor - \text{defensa\_terreno}_{\text{si atacante}}$$
2. **Bajas diarias (hombres)**:
   $$\text{bajas} = \text{tabla}(\text{net\_roll}_{\text{str}}) \times \text{mod\_línea} \times \text{mult\_tech\_fase} \times \frac{\text{fuerza}}{1000} \times \frac{\text{disciplina}}{\text{táctica\_defensor}} \times 0.200$$
3. **Tirada neta de moral**:
   $$\text{net\_roll}_{\text{mor}} = \text{dado}(0..9) + \text{pip\_moral\_ataque} - \text{pip\_moral\_defensa} - \text{defensa\_terreno}_{\text{si atacante}}$$
4. **Daño diario a la moral**:
   $$\Delta \text{moral} = \frac{\text{tabla}(\text{net\_roll}_{\text{mor}})}{1000} \times \frac{\text{moral\_máx\_atacante}}{3.0} \times \frac{\text{fuerza}}{1000} \times \text{disciplina} \times \text{mult\_tech\_fase} \times 1.750$$

### Referencia de archivos de datos (escenario 1399, tech terrestre nivel 3)
- `common/technologies/land.txt` (nivel 3): `military_tactics = 1.0`, `infantry_fire = 0.05`, `infantry_shock = 0.40`, `cavalry_fire = 0.0`, `cavalry_shock = 0.80`, `artillery_fire = 0.05`, `artillery_shock = 0.044`.
- `common/static_modifiers.txt`: `land_maintenance` aporta `land_morale = 2.0`, más `monarch_mil` (`0.1` por nivel; base inicial `2.5` en Fase 3A hasta implementar monarcas completos en Fase 6).
- `map/terrain.txt`: penalización `defence` al atacante: `woods = 1`, `forest = 2`, `jungle = 2`, `marsh = 3`, `hills = 4`, `mountain = 5`.

## 6. Retirada y Aniquilación (`CCombat::CanRetreat` @ `0x69fa50`, `sub_6bc700`, `sub_6bc400`)

- **Días mínimos para retirarse manualmente** (`0x69fa50`: `cmp dword ptr [ecx+0x18], 0xc; setge al`): **12 días** (4 fases completas de 3 días).
- **Aniquilación (overrun / stackwipe)**:
  1. Al caer un bando (sin moral o sin tropas) en `sub_6bc700`: si $\text{tropas\_ganador} \ge 10 \times \text{tropas\_perdedor}$ (`0x3e8 / 0x2710 = 0.1`), el ejército perdedor es **aniquilado** (`sub_6a0570` + `sub_6a0640`).
  2. Derrota temprana / overrun en `sub_6bc400`: si el perdedor cae a moral 0 antes de poder retirarse (`day_count < 12`) con proporción $\ge 2:1$ (`0x3e8 / 0x7d0 = 0.5`), también es **aniquilado**.
  3. En cualquier otro caso, el perdedor ejecuta **retirada automática** (`sub_6a2ae0`) hacia una provincia vecina segura, quedando bloqueado para nuevas órdenes hasta completar su llegada. Si no existe destino válido, es aniquilado.

> Nota de alcance Fase 3A: los bonos de líder/general, flanqueo de caballería por maniobra y bonos de terreno de hordas nómadas (`0x28`) quedan documentados en `sub_6a33d0` y se integrarán progresivamente con líderes y tecnología en fases posteriores.

## 7. Auditoría de Asedios, Fortalezas y Reclutamiento (`CSiegeCombat` @ `0x6b9460`)

Evidencia: `ev_df937f57...` (RTTI `CSiegeCombat` TD `0xcfa064`, vtable `0xbcf7f4`), `ev_4f0bd331...`, `ev_3dc2c493...`

- **Rutina diaria de asedio**: `CSiegeCombat::DailyUpdate` (`0x6b9460`, slot 13 de `0xbcf7f4`).
- **Progreso de asedio (`[esi + 0x30]`)**: entero acotado a un máximo de **`8`** (`if (*(uint32_t*)(esi + 0x30) > 8) *(uint32_t*)(esi + 0x30) = 8;`).
- **Eventos de fase de asedio verificados en `0x6b9460`**:
  - `STATUS_QUO` (`0xbcfca8`): sin avance.
  - `FOOD_SHORTAGE` (`0xbcfc98`): `progress += 1`, desgaste de guarnición (`-5%`).
  - `WATER_SHORTAGE` (`0xbcfc80`): `progress += 3`, desgaste de guarnición (`-5%`).
  - `BREACH` (`0xbcfc70`): abre brecha en murallas (`+2` progreso, habilita asalto eficaz).
  - `DEF_DESERT` (`0xbcfc5c`): deserción de defensores (`+2` progreso, `-10%` guarnición).
  - `SURRENDER` (`0xbcfc48`): rendición de la guarnición y cambio de controlador de la provincia (`on_siege_won` @ `0x6bb459`).
- **Requisito mínimo de tropas**: `GetAttacker().GetUnits().GetTotalStrength()` frente a `GetLocation()->GetGarrison()` (`0x6ba574`, `0x6ba6b6`); si las tropas sitiadoras bajan de la guarnición requerida, el asedio se detiene (*stalled*).
- **Constantes confirmadas en `common/defines.txt` y `common/buildings.txt`**:
  - `GARRISON_SIZE = 1000` por nivel de fortaleza (`fort1..fort6`, cada nivel suma `fort_level = 1` y `supply_limit = 0.5`).
  - `MDEF_ASSAULT_ATTACKER_LOSS_ = 1.0`, `_MDEF_ASSAULT_DEFENDER_LOSS_ = 0.05`, `_MDEF_ASSAULT_DICE_MODIFIER_ = 5`.
  - Refuerzos mensuales: `0.1` (`10%` de 1,000 = `100` hombres/mes por regimiento).
  - Soldadesca: `_MDEF_REGIMENT_MANPOWER_COST_ = 1` (`1,000` hombres/regimiento), `_MDEF_MAX_MANPOWER_ = 10` (reserva equivalente a 10 años).
  - Tiempos de reclutamiento: infantería `60` días, caballería `90` días, artillería `120` días.

