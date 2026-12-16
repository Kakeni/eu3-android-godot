# Bloques 1 y 3 · Reloj, interfaz e IA

## Validación local en Godot 4.7.2

- `godot --headless --path godot -- --smoke` terminó con `SMOKE OK` y 256 comprobaciones correctas. En seis meses simulados la IA ejecutó 797 acciones económicas o comerciales, 476 diplomáticas y 223 movimientos militares o navales.
- `godot --headless --path godot res://tests/clock_ai_test.tscn` terminó con `CLOCK_AI OK` y 47 comprobaciones correctas. En el escenario inicial se repartieron 205 turnos estratégicos en 28 días, con un máximo de ocho países por día. El HUD en guerra midió 1228 px de ancho mínimo y la franja de dos líneas midió 60 px de alto.
- Ambos procesos terminaron con código 0. Godot informó que no pudo leer el almacén de certificados raíz de Windows. No hubo errores de GDScript.

El presupuesto de 9 ms se comprueba entre días completos. En la última medición con IA, 30 días ocuparon 427,778 ms en 29 llamadas al reloj. El cambio de mes alcanzó 63,532 ms en una sola llamada. La medición incluye la simulación síncrona y excluye el renderizado. Queda pendiente medir la fluidez en ARM64 y revisar capturas reales.

## Archivos de ejecución

### [godot/scripts/game_clock.gd](../godot/scripts/game_clock.gd)

El nivel 0 pausa y conserva el nivel de marcha. Los niveles 1 a 4 avanzan a 1, 2, 4 y 10 días por segundo. El nivel 5 comprueba el tiempo entre días, avanza hasta ocho días por fotograma y deja el cambio de mes para un fotograma nuevo. El reloj descarta fracciones pendientes al cambiar de ritmo o pausa y mide los tiempos en milisegundos.

- Se modificaron `reset_to_start`, `_process`, `set_paused`, `set_speed`, `set_state`.
- Se añadieron `push_event_pause`, `pop_event_pause`, `speed_up`, `speed_down`.

### [godot/scripts/systems/event_system.gd](../godot/scripts/systems/event_system.gd)

La primera decisión guarda el estado de pausa. Una cadena de decisiones lo recupera después de la última respuesta.

- Se modificaron `fire_event`, `resolve_player_event`.

### [godot/scripts/top_hud.gd](../godot/scripts/top_hud.gd)

Botones de paso, placa del país y cuatro agentes en dos filas. Se agrupan las actualizaciones de los recursos por fotograma.

- Se modificaron `_ready`, `_make_stat_chip`, `_refresh_clock_controls`.
- Se añadieron `_make_speed_step`, `_request_refresh`, `_process`.

### [godot/scripts/main.gd](../godot/scripts/main.gd)

Placa de pausa centrada bajo el HUD. Se oculta en el selector y durante los diálogos. El registro deja sitio a los paneles abiertos.

- Se modificaron `_ready`, `_process`.
- Se añadió `_create_pause_banner`.

### [godot/scripts/event_log_panel.gd](../godot/scripts/event_log_panel.gd)

Franja inferior de dos entradas con fecha. Al pulsar una línea se centra la provincia si existe o se abre la crónica.

- Se modificaron `_ready`, `_apply_layout`, `set_expanded`, `refresh`.
- Se añadió `_open_recent`.

### [godot/scripts/alert_bar.gd](../godot/scripts/alert_bar.gd)

Agrupa las solicitudes de actualización de alertas producidas por la simulación.

- Se modificaron `_ready`, `_process`, `refresh_alerts`.
- Se añadió `_request_refresh`.

### [godot/scripts/outliner_panel.gd](../godot/scripts/outliner_panel.gd)

Actualiza una vez por fotograma la lista desplegada y evita reconstruirla cuando está plegada.

- Se modificaron `_ready`, `refresh`.
- Se añadieron `_request_refresh`, `_process`.

### [godot/scripts/systems/ai_system.gd](../godot/scripts/systems/ai_system.gd)

Calendario estratégico ordenado de 28 días, detección de rebeldes y ejércitos por país, guarniciones con 45 días de espera, selección de edificios y centros de comercio, rutas navales y reunión de escoltas. Se evalúan acceso militar, garantías, advertencias, alianzas, matrimonios, vasallaje, guerra, llamados y paz.

- Se modificaron `init_ai`, `_country_troops`, `_has_rebels_in_country`, `_update_ai_maintenance`, `on_day_passed`, `on_month_passed`, `step_country_strategic`, `_pick_best_cot_for`, `_ai_react_to_badboy`, `_strategic_diplomacy`, `_ai_manage_attrition_and_stacks`, `_ai_naval_landing_step`, `_next_sea_step_toward_coasts`, `_daily_military_step`, `_find_nearest_enemy_province`, `_next_step_toward`.
- Se añadieron `_building_candidates`, `_run_strategy_slice`, `_begin_offer`, `_seek_access`, `_seek_protection_pact`, `_await_escort`, `_next_sea_step`, `_ai_border_garrison_step`, `_garrison_route`.

### [godot/scripts/systems/diplomacy_system.gd](../godot/scripts/systems/diplomacy_system.gd)

Activa el mantenimiento al entrar en guerra y pide la decisión del jugador aliado. Retira los llamados al firmar la paz. Las noticias de alianzas y matrimonios incluyen al jugador, al emperador o a un país de ocho provincias o más. Las guerras, paces y vasallajes también se registran.

- Se modificaron `_country_mil_strength`, `offer_alliance`, `offer_royal_marriage`, `offer_vassalization`, `declare_war`, `propose_peace`, `_cleanup_after_peace`, `on_month_passed`, `send_offer_to_player`, `respond_to_player_offer`.
- Se añadieron `_newsworthy`, `_needs_player_call`, `call_player_ally`.

### [godot/scripts/systems/economy_system.gd](../godot/scripts/systems/economy_system.gd)

Crédito de emergencia para la IA. El límite equivale a doce meses de ingresos, con un 4 % anual de interés y amortización automática con el saldo disponible. El jugador conserva su tesoro infinito.

- Se modificaron `recalculate_country`, `on_month_passed`.
- Se añadió `_settle_ai_balance`.

### [godot/scripts/systems/tech_system.gd](../godot/scripts/systems/tech_system.gd)

Evita recalcular los costes cuando la inversión aún está por debajo del mínimo posible. Conserva los umbrales de tecnología y estabilidad.

- Se modificaron `get_tech_cost`, `get_stability_cost`, `add_tech_investment`, `on_month_passed`.

### [godot/scripts/systems/trade_system.gd](../godot/scripts/systems/trade_system.gd)

Acumula los ingresos por centro de comercio a partir de los mercaderes presentes, conservando la fórmula mensual.

- Se modificó `recalculate_all_cots`.

## Pruebas añadidas

La escena [clock_ai_test.tscn](../godot/tests/clock_ai_test.tscn) ejecuta [clock_ai_test.gd](../godot/tests/clock_ai_test.gd). Incluye `_check`, `_ready`, `_test_clock`, `_test_month`, `_test_economy`, `_test_diplomacy`, `_test_garrison`, `_test_escort`, `_test_live_clock`, `_test_pacts`, `CountingAI.step_country_strategic`. La prueba de humo original se conserva íntegra.
