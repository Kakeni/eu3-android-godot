# EU3 Base Android (Godot 4) — Port Completo (Fases 1 a 9)

Port modular completo del **juego base de Europa Universalis III** para **Android ARM64** en **Godot 4.7.2**, reutilizando exclusivamente datos y audio derivados de la instalación local (sin modificar ningún archivo original ni `eu3game.exe`, y sin mecánicas de DLCs/expansiones).
Ver [ROADMAP.md](ROADMAP.md) para el registro completo de las 9 fases y `docs/` para las auditorías en modo solo lectura de `eu3game.exe`.

## APK Android ARM64 listo para instalar
- **Archivo generado y firmado**: `eu3_android/build/eu3_base_arm64.apk` (paquete `com.personal.eu3base`, ARM64-v8a, orientación horizontal, verificación `apksigner` v2/v3).
- **Recompilar en un clic**:
  ```powershell
  .\eu3_android\build_apk.ps1
  ```

## Regenerar datos y audio desde la copia local de EU3
Desde la carpeta raíz de EU3:
```powershell
python eu3_android/tools/preprocess_eu3.py
python eu3_android/tools/validate_data.py
python eu3_android/tools/extract_audio.py
```

## Abrir y probar en escritorio (Godot 4.7.2)
1. Abre Godot 4.7.2 (`eu3_android/.tools/godot/`), importa `eu3_android/godot/project.godot` y pulsa **F5**.
2. **Controles táctiles y móvil**:
   - **HUD superior** (con soporte de *Safe Area*): bandera (abre **Gobierno/País**), tesoro (`∞` infinito exclusivo para el jugador; economía real para la IA), `MP`, `Col`, `Dip`, `Mis`, `Mer`, guerra activa (`⚔ +X%`), reloj `1x`–`5x` y menú **`≡`**.
   - **Barra de Modos de Mapa** (esquina superior derecha): **Político**, **Religioso**, **Diplomático** y **Comercial (CoTs)**.
   - **Menú de Partida (`≡`)**: **Continuar**, **Guardar / Cargar / Borrar** en `user://saves/` (JSON GZIP + autoguardado anual), **Volumen de Música / SFX / Silenciar** (`user://settings.cfg`) y **Selector de país**.
   - **Android**: el botón **Atrás** cierra paneles abiertos o abre el menú de pausa; al pasar la app a segundo plano se pausan automáticamente reloj y audio.

## Prueba de humo automática completa (149 checks, Fases 1 a 9)
Desde la raíz de EU3:
```powershell
.\eu3_android\.tools\godot\Godot_v4.7.2-stable_win64_console.exe --path eu3_android\godot --rendering-driver opengl3 --resolution 1280x720 -- --smoke --out=C:/ruta/captura.png
```
Debe imprimir `SMOKE OK`.
