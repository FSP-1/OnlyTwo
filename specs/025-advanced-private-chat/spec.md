# Spec 025 — Advanced Private Chat

## Incremento 1.1

Dar prioridad a la conversación. El historial ocupa el espacio disponible, el compositor permanece accesible y la elección del transporte está en el menú superior. Desde el chat privado y desde cada transporte se puede buscar en el contenido local.

## Criterios de aceptación

- El botón de envío de la conversación guarda el mensaje en la cola cuando todavía no se ha seleccionado un transporte. El estado de entrega sigue dependiendo de un acuse.
- SMS, Bluetooth y Wi-Fi Direct conservan sus ajustes y flujos de envío. La opción de SMS mantiene la restricción de la compilación de depuración.
- La búsqueda filtra por texto sin distinguir mayúsculas, se ejecuta en el dispositivo y muestra un estado vacío cuando no hay coincidencias.
- La interfaz utiliza los componentes y temas existentes y ofrece textos en español e inglés.

- En el chat por Wi-Fi Direct, los ajustes, la creación de grupo y la búsqueda de móviles desaparecen al conectar. Si se pierde la conexión, se puede desplegar la configuración. En Bluetooth, la configuración queda plegada.

## Continuación

Las respuestas, reacciones por pulsación prolongada, edición, borrado compartido, favoritos, mensajes fijados y programados requieren sus propios cambios de comportamiento. La lectura confirmada y la selección automática de transporte requieren reglas explícitas de permisos y costes. Fotos y voz se coordinarán con Recuerdos y las transferencias cercanas.
