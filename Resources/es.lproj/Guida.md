## Cómo funciona
RMG ejecuta programas de Windows directamente en el Mac, sin máquinas virtuales. Hay dos cosas que conocer:
- **Contenedor**: un pequeño "PC con Windows", con su propio disco C:. Dentro instalas un launcher y sus juegos.
- **Juego**: una ficha de la biblioteca que apunta al ejecutable del juego dentro de un contenedor.

Para volver a ver la presentación inicial: menú **Ayuda → Bienvenido a RMG**.

## Un contenedor por launcher
Crea un contenedor para cada launcher (uno para Steam, otro para Epic) e instala ahí todos los juegos de ese launcher. Así el launcher se instala y se actualiza una sola vez, y los problemas de un contenedor no afectan a los demás.
- Un juego sin launcher puede tener su propio contenedor.
- Antes de experimentar puedes duplicar un contenedor (Contenedores → Duplicar).

## Qué gráficos elegir
Los gráficos traducen DirectX a Metal. Se eligen en «Gráficos» en los ajustes del contenedor, y un juego puede usar otros con «Ajustes personalizados».
- **D3DMetal** (predeterminado): DirectX 11 y 12. El mejor para juegos recientes.
- **DXVK**: DirectX 9, 10 y 11 mediante Vulkan. Para juegos antiguos, instaladores y muchos launchers con interfaz web (usan Direct3D 10, que D3DMetal no tiene).
- **DXMT**: DirectX 10 y 11 directamente sobre Metal. Alternativa experimental.
- **WineD3D**: lento pero compatible, último recurso.

Una combinación que suele funcionar: **contenedor en DXVK** (para que arranque el launcher) y **juego en D3DMetal** con ajustes personalizados. El juego iniciado desde su ficha usa sus gráficos aunque pase por el launcher.

## Instalar un launcher o un juego
Lo más sencillo es **Contenedores → Configuración guiada**: elige el launcher (Steam, Epic Games, GOG Galaxy, EA app, Ubisoft Connect, Battle.net, Rockstar Games, Amazon Games) y RMG crea el contenedor, descarga el setup del sitio oficial y lo ejecuta. Sigue la instalación; al terminar, «Iniciar» abre el launcher directamente. También puedes usar el botón +, o en un contenedor existente la flecha junto a «Iniciar» → «Instalar un launcher». Origin ya no existe: lo sustituye la EA app.

Para otros programas usa «Añadir juego» → «Instalar desde un setup», o Contenedores → «Ejecutar un programa…».
- Los instaladores siempre usan DXVK, aunque el contenedor esté en D3DMetal. Al terminar, el contenedor queda como estaba.
- RMG guarda una copia de los setups (hasta 2 GB) para volver a ejecutarlos con «Reinstalar».
- La primera ventana de algunos launchers queda negra unos segundos: espera antes de cerrarla.

## Juegos añadidos automáticamente
Los juegos que instalas con **Steam, Epic Games, GOG Galaxy y Rockstar Games** aparecen solos en la biblioteca, con portada y fondo (fuera de Steam las imágenes vienen de SteamGridDB, si tienes la API key). RMG revisa los contenedores al iniciarse, al volver a RMG y cada minuto, así que también cuando termina una descarga. Si quitas un juego de la biblioteca no se vuelve a añadir (siempre puedes añadirlo a mano). Se desactiva en **Ajustes → General**.

Los juegos de Epic se inician con el launcher de Epic, como los de Steam. Los de GOG se inician directamente; los de Rockstar con su programa «Play…», que abre el launcher.

Los juegos de Steam solo se inician a través de Steam: con «Jugar» RMG hace que Steam los inicie, abriéndolo si está cerrado. Los argumentos del juego se pasan a Steam.

Si el juego usa Easy Anti-Cheat (carpeta `EasyAntiCheat` junto al juego), Steam iniciaría el anti-cheat, que no funciona en Mac. RMG abre Steam e intenta iniciar el juego directamente sin él: si funciona, se juega sin conexión. Algunos juegos comprueban que se iniciaron con el anti-cheat y piden a Steam que los reinicie: entonces aparece el error del anti-cheat y en Mac no se pueden jugar.

## Juegos que se inician desde un launcher
Al añadir el juego elige el ejecutable de la **carpeta del juego** que lo inicia (suele llamarse «Play…» o «Launcher»). Normalmente abre un launcher reducido y luego el juego.
- RMG considera el juego abierto mientras se ejecute un programa de su carpeta: el tiempo de juego es correcto aunque el primer ejecutable se cierre enseguida.
- Si el juego no se inicia solo, abre primero el launcher (añádelo también a la biblioteca) e inicia el juego desde ahí.

## El juego se cierra enseguida
Si un juego se cierra en pocos segundos, su ficha muestra los errores del registro y las causas probables.
- Si aparece «Usar DXVK» o «Usar D3DMetal», púlsalo y vuelve a intentarlo: RMG ha reconocido los gráficos adecuados en el registro.
- Activa «Modo de diagnóstico» (ajustes → Avanzado) para un registro más detallado, vuelve a intentarlo y abre el registro.
- MetalFX es experimental: si está activado y el juego se cierra enseguida, desactívalo (ajustes → Avanzado).

## El launcher se queda en blanco o en negro
Unos segundos es normal. Si sigue así:
- pon el contenedor en DXVK (muchos launchers usan Direct3D 10);
- muchos launchers basados en Chromium aceptan argumentos para desactivar la aceleración de la interfaz (por ejemplo `-cef-disable-gpu -cef-disable-gpu-compositing`). Añade el launcher a la biblioteca y escríbelos en «Argumentos de inicio».

## Volver a ejecutar un programa
En el contenedor, «Iniciar …» vuelve a ejecutar el último programa. La flecha de al lado muestra los recientes y «Elegir un programa…» para abrir uno nuevo.

## Un launcher deja de iniciarse tras una actualización
Abre el contenedor y, en «Setups guardados», pulsa «Reinstalar» en el setup del launcher: se reinstala sobre la versión rota sin tocar los juegos. Si el setup no está en la lista, ejecútalo una vez con «Ejecutar un programa…» y RMG lo guardará.

## Anti-cheat
RMG reconoce los anti-cheat por sus archivos y te lo indica en la ficha del juego.
- **A nivel de kernel** (Vanguard, Ricochet, EA Javelin, FACEIT…): el juego no puede funcionar en Mac.
- **BattlEye y Easy Anti-Cheat**: el juego en línea casi siempre está bloqueado. El modo de un jugador funciona si el anti-cheat se puede desactivar, normalmente en los ajustes del launcher o con un argumento de inicio indicado por el desarrollador. Con los juegos de Steam con Easy Anti-Cheat RMG lo intenta solo (ver «Juegos añadidos automáticamente»).

## Ajustes gráficos dentro del juego
Si el juego permite elegir entre **DirectX 12** y **Vulkan**, elige DirectX 12: con D3DMetal va directamente a Metal, mientras que Vulkan pasa por MoltenVK y es más lento.
- Si el juego ya arranca en Vulkan y se bloquea antes del menú, cambia la opción en su archivo de ajustes. Suele estar en Documentos del disco C: (Contenedores → Disco C: → users → tu nombre → Documents).

## Mandos
Los mandos de Xbox, PlayStation (DualShock 4, DualSense) y Switch Pro funcionan solos: los juegos los ven como un mando de Xbox, con los botones correctos en pantalla.

Los demás mandos (por ejemplo, un mando de PS2 con adaptador USB o uno genérico) se configuran una vez en **Ajustes → Mandos**: pulsa «Configurar…» y luego los botones que pida RMG. Si el mando tiene un botón «Analog», actívalo antes de empezar. La configuración sirve para todos los contenedores. Si un contenedor ya está abierto (por ejemplo Steam), ciérralo y vuelve a abrirlo.

Para probar botones y joysticks dentro de Windows: página del contenedor → **Controller**.

### Big Picture
Big Picture es RMG a pantalla completa, pensado para la TV y el sofá: fondo grande del juego seleccionado, filas de portadas («Seguir jugando», «Todos los juegos», «Launchers») y textos legibles de lejos.
- Se abre con **Start** (Menú en Xbox, Options en PlayStation), con el botón de la TV en la biblioteca o con **⇧⌘B**. Select y el botón central se dejan a macOS, que los usa para Apple Games y el menú del modo de juego.
- Arriba a la derecha aparece la batería del Mac y, si el mando la indica, también la del mando.
- **Cruceta / joystick**: te mueves entre portadas y filas (también **LB / RB**). **A / ✕** abre la ficha del juego y otra vez **A / ✕** para jugar; **X / □** juega directamente. En los launchers **A / ✕** abre el launcher.
- **B / ○** (o otra vez **Start**) vuelve atrás y sale de Big Picture. También funciona con el teclado: flechas, Intro, Espacio y Esc.
- Al cerrar el juego, RMG vuelve a Big Picture.

**Jugar en la TV.** macOS no permite que las apps inicien AirPlay por su cuenta, así que la TV se conecta desde el Mac: Centro de control → **Duplicar pantalla** → elige la TV o el dispositivo AirPlay. Al duplicar la pantalla, Big Picture aparece enseguida en la TV. Si usas la TV como pantalla independiente (o un cable HDMI), RMG te avisa y **Y / △** mueve Big Picture a la otra pantalla; al salir, la ventana vuelve a su sitio. Sin otras pantallas, **Y / △** muestra estos pasos y abre Ajustes → Pantallas. AirPlay añade algo de retardo: para los juegos más rápidos es mejor el cable.

### Usar RMG con el mando
Con RMG en primer plano pulsa cualquier botón: aparece la selección y, abajo, la leyenda de botones (con los símbolos de Xbox o PlayStation de tu mando).
- **LB / RB** (L1 / R1): cambia entre Biblioteca, Contenedores, Guía y Ajustes. **Start / Options**: Big Picture.
- **Biblioteca**: con la cruceta o el joystick izquierdo te mueves entre el juego destacado, «Seguir jugando» y la cuadrícula. **A / ✕** juega, **Y / △** abre la ficha del juego, **X / □** muestra un contenedor cada vez, **B / ○** vuelve a todos.
- **Contenedores**: **A / ✕** inicia el launcher del contenedor (o abre su página), **Y / △** abre la página. En la página elige «Iniciar», «Cerrar todo» o las herramientas de Windows; **B / ○** vuelve atrás. En los launchers de la configuración guiada **A / ✕** inicia la instalación.
- **Guía**: arriba y abajo por las secciones. **Ajustes**: arriba y abajo para desplazarte; las opciones se cambian con el ratón.
- Al cerrar el juego, RMG vuelve a primer plano solo. Si tocas el ratón la selección desaparece.

## Rendimiento
- Guarda la Biblioteca RMG en un disco APFS rápido (interno, Thunderbolt o USB 3.1 de 10 Gb/s).
- «Advertise AVX» (en Avanzado) lo necesitan muchos juegos recientes: déjalo activado.
- «Mostrar FPS» muestra los FPS y el uso de la GPU: útil para saber si el cuello de botella son los gráficos.
- «Modo Retina» da más nitidez pero exige mucho: déjalo desactivado en los juegos exigentes.

## Contenedores en discos distintos
Puedes tener algunos contenedores en el Mac y otros en un SSD externo.
- En Ajustes → «Otros discos para contenedores» añade el otro disco (APFS), o «Usar también este Mac».
- Abre un contenedor y elige **Mover a…**. RMG copia el contenedor, comprueba la copia y solo después te pregunta si mover el original a la Papelera. Los juegos siguen en la biblioteca.
- Con un disco desconectado, sus contenedores y juegos siguen visibles como «Disco no conectado» y vuelven a estar disponibles en cuanto lo conectas.
- Los juegos de los contenedores del Mac funcionan sin el SSD, aunque la Biblioteca RMG esté en él: el tiempo de juego y los juegos añadidos se guardan en el Mac y vuelven al SSD en cuanto lo conectas.

## Actualizar D3DMetal
Cuando Apple publique un nuevo Game Porting Toolkit, descarga el DMG y elige Ajustes → Avanzado → «Actualizar desde Game Porting Toolkit…». RMG guarda la versión actual y con «Restaurar» puedes volver atrás.
