# Spec 006 — Transporte Bluetooth

Dos móviles Android con un vínculo activo en OnlyTwo pueden intercambiar texto de prueba por Bluetooth clásico usando dispositivos ya emparejados en Ajustes de Android.

## Criterios de aceptación

- OnlyTwo puede mostrar los dispositivos emparejados, solicitar el permiso de conexión y explicar si Bluetooth está apagado o ausente. Usa las direcciones Bluetooth para establecer el socket.
- Se puede activar o detener la recepción desde la pantalla Bluetooth. Al salir de la pantalla se cierran las conexiones.
- El emisor puede enviar de 1 a 512 bytes UTF-8. Solo un receptor con la clave correcta de la relación puede mostrar el texto.
- El transporte Bluetooth rechaza tramas SMS, tramas de otro vínculo, mensajes reflejados, alterados o repetidos. Los contadores se conservan al reiniciar y se eliminan al desvincular.
- El emisor distingue la recepción de bytes por el socket de la autenticación del texto en el otro móvil.
- Se conserva el acceso a la prueba SMS. Su intercambio bidireccional con dos Android reales sigue pendiente.
