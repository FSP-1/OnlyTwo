# Spec 038 — Exportación del historial compartido en PDF

En Ajustes, desde Datos y copias, se puede generar y guardar un PDF local para una relación activa o archivada.

## Criterios de aceptación

- La persona elige la relación antes de exportar y confirma que el PDF es legible por quien tenga el archivo.
- El PDF incluye los hitos, metas y deseos, fotos, entradas compartidas y mensajes recibidos o confirmados como entregados de esa relación.
- Las entradas privadas, los mensajes pendientes, los identificadores técnicos y los datos de vinculación quedan fuera.
- El documento puede ocupar varias páginas con numeración. Usa una fuente incluida en la app y representa con su código Unicode los caracteres que la fuente no admite.
- Android guarda el PDF mediante su selector de documentos y el tipo application/pdf. Cancelar el selector no cuenta como una exportación guardada.
- JSON y las copias cifradas conservan sus propios flujos.
