# Spec 024 — Advanced Synchronization

## Incremento 1.1

Al reconectar, los dos móviles mantienen los turnos acordados. Los cambios compartidos usan los identificadores, revisiones y confirmaciones existentes para poder reintentar una operación sin duplicarla ni sobrescribir una edición posterior.

## Criterios de aceptación

- Un reenvío autenticado con la misma operación vuelve a poner en cola su acuse incluso después de reiniciar la app.
- Una confirmación tardía solo puede limpiar la operación a la que corresponde. Una revisión nueva conserva su estado pendiente.
- Una operación repetida con contenido distinto no se admite como duplicado. Se compara la operación completa con el contenido guardado.
- Los controles de turno actualizan sus contadores persistentes sin publicar cambios de la relación. Un acuse de aplicación sigue dependiendo de la persistencia del dato.
- Los datos guardados en 1.0 y las tramas de datos conservan su formato. Para sincronizar por turnos, ambos móviles deben usar una versión de la app que entienda los controles de turno.

Las transferencias grandes con reanudación, los nuevos tipos de operaciones y la negociación de nuevas capacidades se desarrollarán cuando las specs consumidoras definan sus necesidades.
