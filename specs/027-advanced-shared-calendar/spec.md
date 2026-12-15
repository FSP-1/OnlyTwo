# Spec 027 — Advanced Shared Calendar

## Primer incremento

Alternar entre Mes, Semana, Día y Agenda desde el calendario compartido. Las cuatro vistas muestran las citas y el aniversario que ya guarda y sincroniza OnlyTwo.

## Criterios de aceptación

- Mes conserva la cuadrícula, permite elegir un día y diferencia los puntos de cita y aniversario.
- Semana respeta el primer día de la semana del idioma, permite elegir el día para una cita nueva y lista las citas agrupadas dentro de la semana, incluso al cruzar el año.
- Día muestra las citas de la fecha seleccionada. Agenda muestra el mes agrupado por fecha, en orden ascendente.
- Las vistas conservan la fecha al cambiar de modo. Las flechas desplazan el periodo por mes, semana o día según corresponda.
- Las acciones de creación, edición, borrado y aniversario conservan la cola y los formatos de almacenamiento existentes.

## Continuación

Las categorías configurables, horarios, ubicación, recurrencia avanzada y confirmación de asistencia necesitan ampliar el modelo de eventos. Los recordatorios y los vínculos con otras funciones se coordinan en las Specs 028 y 034.
