# Spec 032 — Emotional Connection

## Primer incremento

Ampliar «Cómo estamos» con estados representados por iconos, una nota opcional y cuatro gestos breves. Los cambios se comparten por la cola cifrada existente.

## Criterios de aceptación

- Se conservan los estados anteriores y se añaden enamorado, cansado, triste, preocupado, enfadado y «Te extraño». Los selectores y las tarjetas usan iconos con etiquetas.
- Se puede guardar una nota junto al estado. La nota tiene un máximo de 46 bytes UTF-8 para que pueda viajar en una sola trama SMS cifrada. Quitar el estado también quita su nota.
- Corazón, abrazo, beso y «Pienso en ti» se envían como operaciones independientes. El móvil que recibe muestra el último gesto de su pareja y se mantienen pendientes hasta obtener acuse.
- Las reacciones del chat conservan su propio flujo. Los estados anteriores siguen leyéndose y el envío de novedades requiere actualizar ambos móviles.

## Continuación

La caducidad de estados, el historial privado opcional, las preguntas y los estados personalizados quedan para próximos incrementos. Las preguntas y actividades se coordinan en la Spec 033.
