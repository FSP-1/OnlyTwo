# Spec 042 — Motor de sincronización

## Alcance

Añadir carga inicial, rondas incrementales y recuperación entre los dos dispositivos de un vínculo activo. Reutilizar la cola persistida de mensajes, operaciones y acuses y el protocolo de turnos para Bluetooth y Wi-Fi Direct.

## Aceptación

- La primera ronda intercambia la carga compartida pendiente de ambos dispositivos y registra localmente su avance por vínculo. Las notas privadas y los archivos de vínculos anteriores quedan fuera de la carga.
- Una ronda incremental transmite únicamente operaciones y acuses pendientes. Las nuevas escrituras durante un turno quedan en cola para una ronda posterior.
- Si se corta una ronda, los dispositivos pueden reiniciar la app, iniciar otra ronda y recuperar los pendientes. Un cambio cuyo acuse se perdió puede retransmitirse sin volver a aplicarse.
- Los puntos de control se guardan por vínculo y una respuesta atrasada no puede cerrar una ronda distinta. La confirmación de una ronda y los acuses de sus operaciones mantienen significados distintos.
- Se conserva la compatibilidad con las tramas de turno de la versión anterior y el recorrido actual de SMS.

[Plan](plan.md) · [Tareas](tasks.md)
