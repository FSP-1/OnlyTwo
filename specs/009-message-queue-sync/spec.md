# Spec 009 — Cola de mensajes y sincronización

El chat conserva mensajes en cola sin conexión. **Sincronizar** envía los acuses pendientes y reintenta los mensajes que aún carecen de acuse.

## Criterios de aceptación

- La cola persiste al reiniciar. Cada reintento conserva el UUID y usa un contador nuevo, incluso al cambiar de transporte.
- El receptor guarda una sola copia y prepara un acuse al registrar el mensaje. Un reintento permite volver a emitir un acuse perdido.
- El estado **Entregado** exige un acuse autenticado del otro móvil. La aceptación local del transporte sigue siendo un estado distinto.
- Una interrupción conserva lo pendiente. Un mensaje demasiado largo permanece en cola para otro transporte.
- La desvinculación conserva el historial sin permitir sincronizar mensajes de esa relación.

Se reutiliza el historial cifrado persistente junto con los contadores. El acuse lleva solo los 16 bytes del UUID dentro del sobre autenticado. Un mensaje de texto lleva el UUID seguido de UTF-8 no vacío. Los registros de la Spec 008 siguen siendo legibles.

La sincronización se inicia desde el chat con ambas pantallas abiertas. Las pruebas físicas de SMS, Bluetooth y Wi-Fi Direct continúan pendientes.

## Verificación

Flutter completó el análisis sin incidencias y las 35 pruebas pasaron. Las pruebas verificaron la cola sin conexión, un envío interrumpido, el reintento por otro transporte, la recuperación de un acuse perdido, la actualización de Entregado y el bloqueo tras desvincular.
