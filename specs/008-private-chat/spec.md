# Spec 008 — Chat privado

Una pareja vinculada puede escribir mensajes breves y ver una conversación común en OnlyTwo. Elige un transporte ya disponible y la conversación se mantiene al cambiar de transporte o reiniciar la app.

## Criterios de aceptación

- **Mi perfil → Chat privado** muestra la conversación del vínculo activo y permite elegir Bluetooth, Wi-Fi Direct o SMS en la APK de depuración. Cada transporte conserva sus pasos de conexión y permiso.
- Se aceptan textos UTF-8 no vacíos. Los límites de SMS, Bluetooth y Wi-Fi Direct son 53, 496 y 1008 bytes respectivamente. El sobre de chat reserva 16 bytes para el identificador de mensaje.
- El receptor solo guarda y muestra mensajes autenticados de la relación activa. Las tramas de prueba, las repeticiones y los mensajes de otra relación quedan fuera de la conversación.
- El historial persiste cifrado en almacenamiento seguro. Cada envío tiene estado local. La aceptación por Android o por un socket se distingue de una entrega o lectura confirmada.
- La desvinculación conserva la conversación en el historial de solo lectura y elimina las claves y los contadores de comunicación. Una relación nueva empieza con una conversación vacía.
- El chat se prueba con ambas pantallas de transporte abiertas. La cola, el reenvío automático y la entrega en segundo plano quedan para la sincronización. Las pruebas físicas de SMS, Bluetooth y Wi-Fi Direct siguen pendientes.
