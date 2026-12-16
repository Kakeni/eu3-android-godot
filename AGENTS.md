# Protocolo Colaborativo Gemini (Antigravity) + OpenAI Codex (`gpt-6.3-astra`) en `eu3_android`

- **Coordinador / Validador:** Antigravity (Gemini) — coordina bloques, audita parches, ejecuta Godot 4.7.2 y `smoke_test.gd`, verifica capturas reales.
- **Programador principal:** OpenAI Codex (`-m gpt-6.3-astra`, `model_reasoning_effort="high"`, `--sandbox workspace-write`).
- **Límites estrictos:**
  - Trabajar EXCLUSIVAMENTE dentro de `eu3_android/`. Prohibido modificar `..\eu3game.exe` o archivos del EU3 original.
  - Mantener compatibilidad `gl_compatibility` / ARM64, Safe Area, 0 rutas absolutas de Windows en runtime (`res://` y `user://` únicamente), `Tesoro: ∞` solo humano, y economía real para IA.
  - En GDScript (Godot 4.7.2): evitar `:=` al indexar `Dictionary`/`Array`/`Node` sin tipo explícito, usar tipado explícito y validar sintaxis cuidadosamente.
