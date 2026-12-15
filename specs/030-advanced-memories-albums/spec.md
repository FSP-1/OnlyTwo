# Spec 030 — Advanced Memories & Albums

## Primer incremento

Organizar la galería de recuerdos en Fotos, Álbumes y Favoritos. Los nombres, las colecciones y sus fotos se comparten por Bluetooth o Wi-Fi Direct. Los favoritos son personales de cada móvil.

## Criterios de aceptación

- Se puede crear, renombrar y eliminar un álbum compartido, y cambiar qué fotos contiene. Una foto puede aparecer en varios álbumes sin duplicar su archivo.
- Se puede añadir o quitar de favoritos una foto propia o recibida.
- Eliminar una colección conserva sus fotos. Si se elimina una foto compartida, también se retiran sus referencias locales de álbumes y favoritos al aplicar el borrado.
- Las colecciones y los favoritos persisten al reabrir la app y se conservan en el historial archivado, en solo lectura.
- El visor abre la foto a pantalla completa con zoom. La fecha de la miniatura se mantiene en una sola línea.
- El nombre, la pertenencia de cada foto y el borrado del álbum usan operaciones de la cola existente. El otro móvil puede recibir esas referencias antes o después de la foto. Las incorporaciones simultáneas se conservan y borrar un álbum prevalece sobre un cambio de nombre concurrente.

- Desde un álbum, «Añadir fotos» abre la cuadrícula de Fotos para marcar varias. «Importar del móvil» abre el selector de fotos y álbumes de Android. Las imágenes nuevas se añaden a Fotos y al álbum abierto en una sola operación, con el formato y cola existentes.

- Los álbumes personales activos de la primera implementación pasan a la cola compartida al abrir la app. Las fotos se referencian por ID y se usa su envío existente. Ambos móviles deben actualizarse para leer los eventos de álbum.

## Continuación

La edición de metadatos, las reacciones, los comentarios, las presentaciones, los collages y el control visible de transferencias requieren próximos incrementos.
