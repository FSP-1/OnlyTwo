# Spec 014 — Diario de pareja

Desde **Inicio → Diario**, cada persona puede escribir, editar y borrar sus entradas. El diario muestra las entradas de ambos autores en orden de creación. Los cambios se guardan aunque el otro móvil esté desconectado.

- Cada entrada admite hasta 440 bytes UTF-8. Solo su autor puede editarla o borrarla.
- Desde **Chat → Sincronizar**, Bluetooth y Wi-Fi Direct intercambian cambios cifrados y sus acuses. Las entradas quedan en cola al sincronizar por SMS.
- Las revisiones antiguas y los reintentos mantienen una única versión por entrada. Un borrado impide que una edición atrasada restaure la entrada.
- Al desvincular, las entradas visibles pasan al diario archivado de solo lectura y quedan separadas de cualquier vínculo nuevo.
- Las pruebas físicas de SMS, Bluetooth y Wi-Fi Direct en ambos sentidos siguen pendientes.

Ejecutar las pruebas específicas con `flutter test --no-pub test/couple_journal_test.dart`.
