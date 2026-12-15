# Spec 031 — Advanced Couple Journal

## Primer incremento

Adoptar el recorrido del diario de Daymark en OnlyTwo: entradas agrupadas por mes con vista previa, editor de página completa y pantalla de lectura. El editor permite añadir un título, elegir la fecha y enlazar una foto de Recuerdos.

## Criterios de aceptación

- Se puede filtrar el listado por autor. La lectura presenta el texto completo y permite editar o borrar las entradas propias.
- El editor parte del texto y la fecha existentes al editar. Si hay cambios sin guardar, volver pide confirmación.
- El título y la fecha elegida se conservan al sincronizar y archivar. Las entradas antiguas conservan el contenido y usan la fecha de creación.
- La foto se referencia por ID. El diario no crea otra copia ni otro envío de la imagen. Si falta en el móvil, se informa en la lectura.
- El diario de este incremento es compartido. Los campos nuevos requieren una versión compatible en ambos móviles y conservan el límite del transporte cercano.

## Continuación

El formato enriquecido, entradas privadas y borradores persistentes, etiquetas, favoritos, búsqueda, reacciones, comentarios, preguntas y cartas quedan para próximos incrementos. El dibujo de Daymark queda fuera de esta adaptación.
