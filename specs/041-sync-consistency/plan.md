# Plan — Consistencia y resolución de conflictos

## Diseño

Reutilizar los registros por autor y las revisiones de CoupleEvent. Compartir la regla de selección entre calendario, metas y álbumes y reutilizar el criterio de baja al recibir eventos versionados. Comparar fechas civiles y títulos antes de crear una revisión del calendario. Ordenar las colecciones al proyectarlas para eliminar la dependencia del orden local de inserción.

## Verificación

Usar dos repositorios vinculados y SimulatedNearbyLink. Ejecutar conflictos con ambas permutaciones de entrega, enviar una baja por delante de una edición antigua y retransmitirla. Comprobar la persistencia reabriendo los repositorios. Probar también el aislamiento de las entradas privadas y de un vínculo anterior.

## Constitución

Se mantiene el intercambio local autenticado y el alcance por vínculo. Las pruebas usan datos sintéticos, almacenamiento simulado y el controlador existente. El diseño mantiene las reglas en dominio y repositorio y no requiere migrar almacenamiento, cambiar tramas ni tocar los transportes físicos.
