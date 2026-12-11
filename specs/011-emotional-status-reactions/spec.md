# Spec 011 — Estado emocional y reacciones

En Inicio, una persona vinculada puede elegir o quitar su estado emocional y consultar el último estado compartido por su pareja. En Chat puede añadir, cambiar o quitar su reacción a un mensaje recibido.

## Criterios de aceptación

- El estado y las reacciones son opcionales. Se guardan en la relación activa aun sin conexión y son visibles al reabrir OnlyTwo.
- **Sincronizar** envía los cambios mediante el transporte del chat elegido. Los cambios se conservan hasta que la otra instalación autentica el cambio y devuelve su acuse.
- Al recibir actualizaciones repetidas o desordenadas, el último cambio de cada persona prevalece. Un cambio anterior no puede restaurar una reacción o un estado eliminado.
- Solo se puede reaccionar a mensajes recibidos y de la relación activa. Los cambios se mantienen fuera del historial de texto.
- Al desvincular, se elimina la actividad emocional del vínculo. El historial de texto archivado sigue disponible.
- Las pruebas físicas bidireccionales de SMS, Bluetooth y Wi-Fi Direct continúan pendientes.

Los eventos tienen un UUID y una revisión por estado o mensaje. El sobre cifrado del chat separa el tipo de evento del texto. El acuse reutiliza el UUID autenticado del evento. Las actualizaciones caben en un segmento SMS y no requieren permisos nuevos.

## Uso y verificación

En una relación activa, **Inicio → Editar mi estado** guarda el estado elegido. En **Chat**, el botón **Reaccionar** aparece en los mensajes recibidos. Usa **Sincronizar** en el transporte elegido para compartir y devolver los acuses.

El análisis de los archivos afectados pasó sin incidencias. Se ejecutaron solo las cinco pruebas de esta especificación. Cubrieron cambios desordenados, acuses, eliminación de reacciones, desvinculación y los controles de Inicio y Chat.
