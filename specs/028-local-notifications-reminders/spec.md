# Spec 028 — Local Notifications & Reminders

## Primer incremento

Cada persona puede programar un recordatorio local para una cita compartida desde su menú del calendario. Elige la hora del mismo día y puede cambiarla o quitar el recordatorio.

## Criterios de aceptación

- Android pide el permiso de notificaciones al programar si corresponde. Una denegación deja la cita sin un nuevo recordatorio.
- Cada cita puede tener un único recordatorio por móvil. Cambiar la hora sustituye el anterior.
- Mover la cita a otro día, borrarla o cerrar el vínculo cancela el aviso pendiente en el dispositivo que aplica el cambio. Editar el título conserva el aviso.
- El horario y el estado del aviso son locales. El aviso muestra texto genérico en el idioma seleccionado al programarlo.
- El aviso pendiente se consolida con el calendario al abrir la app. Tras reiniciar Android, se vuelven a programar los avisos locales cuya hora sigue en el futuro.
- Android puede retrasar la entrega de las alarmas inexactas. Esta entrega no requiere permiso de alarmas exactas.

Los recordatorios de aniversarios recurrentes y otros orígenes se ampliarán con sus funciones consumidoras.

## Núcleo y observadores

`lib/core/notifications/local_notifications.dart` gestiona el permiso, el canal nativo y el ciclo de los observadores. Cada origen registra un ámbito y entrega los identificadores y revisiones que siguen vigentes. Una actualización de un ámbito no cancela avisos de otro.

`lib/features/calendar/calendar_notifications.dart` observa el repositorio de pareja y traduce las citas en identificadores y fechas civiles. El calendario conserva su lógica de fechas. `main.dart` solo conecta y libera el observador en Android. Los avisos de calendario ya programados conservan su identificador nativo.

Si la instalación no tiene el puente nativo, el calendario informa de que los recordatorios no están disponibles en esa instalación. La denegación del permiso tiene un mensaje distinto.
