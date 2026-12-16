# Auditoría de Inteligencia Artificial y Persistencia — Juego Base de EU3

- **Objetivo analizado (solo lectura)**: `eu3game.exe` (SHA-256 `92b6116cc651aab7d112ca51142d93bfa168c7f05110a23faacb1ea4e4fc07ad`, Ghidra 12.1.4 vía Craft Anything + apertura verificada en REA) y `common/defines.txt`.
- **Alcance estricto**: Juego base de Europa Universalis III (se excluyen planes de expansiones/DLCs).

## 1. Arquitectura de Ministros y Planes de la IA en `eu3game.exe`
- **Jerarquía RTTI verificada (`.data` `0xd057ec..0xd05e04` y `0xcf703c..0xcf709c`)**:
  - `CAIKing` (`0xd05b30`): coordinador principal de la nación IA.
  - `CAIFinancialMinister` (`0xd058bc`) + `CAIBuilder` (`0xd057ec`) + `CAIBuildBuildingPlan` (`0xd05824`) + `CAISendMerchantPlan` (`0xd05898`).
  - `CAIRecruitMinister` (`0xd05b6c`) + `CAIArmy` (`0xcf703c`) + `CAIMilitaryPlan` (`0xd05da8`).
  - `CAIAdmiral` (`0xd05b48`) + `CAINavalBlockadePlan` (`0xd05ddc`) + `CAINavalPatrolPlan` (`0xd05e04`).
  - `CAIForeignMinister` (`0xd05910`) + `CAIStrategy` (`0xd05c08`).
  - `CAIExpansionMinister` (`0xd05870`) + `CAISendColonistPlan` (`0xd0584c`) + `CAIExplorePlan` (`0xd0597c`) + `CAIExploreSeaZonePlan` (`0xd05b0c`).
  - `CAIReligionMinister` (`0xd05bb8`) + `CAISendMissionaryPlan` (`0xd05b94`).
  - Módulo central de evaluación: `ai.cpp` (`0xbfc9b0`, rutinas `sub_9db380`, `sub_9dbc40`).

## 2. Tabla de Planes y Prioridades de la IA (`0xd05c40..0xd05d94`)
- **Presupuesto y desarrollo**: `_CAI_PLAN_BOOST_STABILITY_` (`0xbff4bc`), `_CAI_PLAN_BOOST_LANDTECH_` (`0xbff46c`), `_CAI_PLAN_BOOST_NAVALTECH_` (`0xbff450`), `_CAI_PLAN_BOOST_PRODUCTION_` (`0xbff488`), `_CAI_PLAN_BOOST_TRADE_` (`0xbff4a4`), `_CAI_PLAN_BUILD_FORTRESS_` (`0xbff0a0`), `_CAI_PLAN_BUILD_COURTHOUSE_` (`0xbff0bc`), `_CAI_PLAN_BUILD_BARRACK_` (`0xbff084`), `_CAI_PLAN_BUILD_SHIPYARD_` (`0xbff068`).
- **Militar y naval**: `_CAI_PLAN_BUILDARMY_` (`0xbff5d0`), `_CAI_PLAN_BUILDFLEET_` (`0xbff5b8`), `_CAI_PLAN_MOVEARMY_` (`0xbff618`), `_CAI_PLAN_LANDCOMBAT_` (`0xbff5a0`), `_CAI_PLAN_CONQUER_` (`0xbff574`), `_CAI_PLAN_DEFEND_` (`0xbff560`), `_CAI_PLAN_BLOCKADE_` (`0xbff518`), `_CAI_PLAN_TRANSPORT_` (`0xbff5e8`), `_CAI_PLAN_NAVALCOMBAT_` (`0xbff588`).
- **Diplomacia, comercio y expansión**: `_CAI_PLAN_DECLARE_WAR_` (`0xbff3c8`), `_CAI_PLAN_OFFER_PEACE_` (`0xbff174`), `_CAI_PLAN_INVITE_ALLIANCE_` (`0xbff234`), `_CAI_PLAN_OFFER_ROYAL_MARRIAGE_` (`0xbff3a8`), `_CAI_PLAN_MILITARY_ACCESS_` (`0xbfefe8`), `_CAI_PLAN_SEND_MERCHANT_` (`0xbff418`), `_CAI_PLAN_SEND_COLONIST_` (`0xbff434`).

## 3. Reglas Adoptadas para `AISystem` (Optimizado para Android)
- **Escalonamiento por lotes (staggered ticks)**: los ~200 países IA se reparten en cubos diarios (para órdenes militares/navales en guerra o frente a rebeldes) y lotes mensuales (para economía, edificios, consejeros, diplomacia, comercio, religión y colonización) para mantener 60 FPS en móvil incluso a `5x`.
- **Economía real estricta para la IA**: reserva mínima de liquidez (`max(70, 12 * mantenimiento_mensual)`) antes de construir edificios, contratar consejeros o enviar mercaderes/misioneros/colonos, preservando siempre la regla de tesoro `∞` exclusiva para el jugador humano.

## 4. Formato de Guardado (`SaveSystem`, `user://saves/*.eu3save`)
- JSON versionado (`save_version = 1`) comprimido con GZIP (`FileAccess.open_compressed(..., COMPRESSION_GZIP)`) con metadatos de cabecera (`player_tag`, `player_name`, `date_str`, `timestamp`, `slot_name`) para listado instantáneo en el menú móvil.
- Serializa íntegramente: reloj (`GameClock`), países (marcando `treasury_inf = true` para el jugador humano y tesoro real para la IA), provincias (dueño, ocupación, edificios, fortalezas, religión, colonias, colas y *Terra Incognita*), ejércitos, flotas, batallas, asedios, diplomacia, guerras, CoTs, mercaderes en viaje y estado de eventos.
