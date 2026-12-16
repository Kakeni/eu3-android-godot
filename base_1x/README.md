# Atlas de las Tres Costas · entrega 0.1

Primera campaña jugable de una reconstrucción independiente de Europa Universalis III base (2007) para Android. Se desarrolla en GDScript con Godot 4.7.2. El escenario contiene tres países ficticios, diez provincias terrestres y dos marítimas. El mapa, los nombres, la interfaz y el icono son propios. La exportación sólo lee esta carpeta de proyecto.

## Jugar en Android

1. Copia [tres_costas_0_1.apk](../build/tres_costas_0_1.apk) al teléfono y abre el archivo para instalarlo. Android puede pedir permiso al gestor de archivos para instalar aplicaciones de ese origen. El paquete de prueba está firmado en modo depuración. Admite ARM64 y x86-64 desde Android 7 (API 24).
2. Abre **Atlas de las Tres Costas** en horizontal. Escoge Almara, Verdal o Caldera y pulsa **Comenzar campaña**. El reloj empieza en pausa el 30 de mayo de 1453.
3. Toca una provincia para ver su propietario, terreno y base fiscal. Arrastra para recorrer el mapa y pellizca con dos dedos para acercar o alejar. Los botones **+** y **−** también ajustan el zoom. **Mapa político** alterna entre colores de país y terreno.
4. Para probar la economía, abre una provincia propia y construye un taller. Empiezas con 65 ducados y el coste inicial es 50. En **País y presupuesto**, toca **A tesorería** para cambiar el porcentaje de acuñación y **Investigar** para elegir una de las cinco ramas. Pulsa **Reanudar**. Cada primer día de mes se liquida el presupuesto. Cambia la velocidad con **1×**.
5. Abre **Partida** para guardar o cargar. Hay una ranura local con copia del guardado anterior. Al cargar se recuperan fecha, país, velocidad, tesoros, inversiones, inflación y obras. La campaña queda en pausa. Todo funciona sin conexión.

## Ejecutar y comprobar en Windows

En Godot 4.7.2, importa [project.godot](project.godot) y pulsa **F6** con la escena de campaña abierta o **F5** para ejecutar el proyecto. El mapa también admite clic, arrastre con el botón izquierdo y rueda.

Desde la carpeta que contiene el juego de PC, ejecuta las pruebas de simulación, persistencia y entrada táctil con este comando.

```powershell
& '.\eu3_android\.tools\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path eu3_android/base_1x --script res://tests/campaign_test.gd
```

Para recompilar con las plantillas Android de esa misma versión, configura Java, Android SDK y la firma de depuración en los ajustes de exportación del editor. El equipo de desarrollo usa JDK 21 y Android SDK Build Tools 36. El siguiente comando importa el proyecto, ejecuta las pruebas, exporta y verifica la firma.

```powershell
.\eu3_android\base_1x\android\build.ps1
```

El script admite los parámetros `-Godot` y `-AndroidSdk` para otras instalaciones. Las partidas viven en el almacenamiento privado de la aplicación bajo `user://`.

## Alcance y fidelidad

| Sistema | Disponible en 0.1 | Referencia del juego base |
| --- | --- | --- |
| Mapa y calendario | Selección, fronteras, modos político y físico, cinco velocidades. La fecha límite es el 31 de diciembre de 1792. | Manual, «Starting a Game», «Date/Pause», «Game Speed» y apéndice A |
| Hacienda | Impuestos mensuales, cobro anual, tesorería finita y acuñación con inflación. | Manual, «Domestic Economy» y «Investments» |
| Tecnología | Cinco ramas con niveles. La parte del presupuesto destinada a investigación se concentra en la rama elegida. | Manual, sección de inversiones tecnológicas |
| Taller | Requiere nivel 1 en producción. El escenario cobra 50 ducados antes de inflación, cuenta 12 cambios de mes y aumenta la base fiscal en 2. | Manual, apéndice B, «Workshop» |

Los ingresos, los umbrales de investigación, la inflación y la duración exacta de cada paso son valores de prueba. El siguiente hito histórico requiere identificar un conjunto de datos autorizado y verificable como versión 1.x. El mapa mundial, los países históricos, el comercio con mercaderes, la diplomacia, la guerra, la colonización, la exploración, los eventos y la IA estratégica quedan pendientes en esta implementación.

El escenario, los contornos y la selección se definen en [data/atlas.gd](data/atlas.gd). Las reglas de campaña y el guardado están en [systems](systems/). La cámara y los gestos están en [map/chart.gd](map/chart.gd). Los controles táctiles están en [ui/campaign_screen.gd](ui/campaign_screen.gd).

[Manual de Europa Universalis III, Paradox Interactive, edición base de 2007](https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/25800/manuals/EU3Manual%20english.pdf)
