# Plan — Desvinculación y ciclo de vida

Un registro versionado en almacenamiento seguro conserva la sesión vigente y las relaciones archivadas. Cada desvinculación sustituye la sesión por un registro de historial sin material de comunicación, en una sola escritura. La lectura admite también el registro independiente de la Spec 003. El identificador de sesión de la vinculación es el identificador de relación.

El aviso se genera al copiarlo desde el historial local. Firma el identificador de relación, el identificador del receptor y el hash de la respuesta de vinculación. La respuesta firmada ya incluye el hash de la invitación. El receptor verifica la firma con la clave Ed25519 de la instalación que aceptó durante la vinculación y comprueba los otros campos antes de cambiar el estado. El aviso permanece válido para esa relación aunque se entregue después. Una confirmación local que aún espera la confirmación ajena también se puede cerrar si recibe un aviso válido de esa misma relación.

## Control de la constitución

- I–III. Sin backend, permisos adicionales ni envío automático. La baja local funciona con el otro dispositivo desconectado.
- IV–V. Cada persona puede revocar localmente. El aviso está firmado y queda ligado a la relación y al receptor.
- VI–VIII. El perfil usa el repositorio de vinculación existente y un modelo de vista. Las pruebas cubren la transición, persistencia, compatibilidad y repeticiones.
- IX–X. Una escritura elimina la clave de comunicación del registro y conserva metadatos separados por relación. Un diálogo confirma la acción. El historial usa la misma columna y márgenes de la pantalla de vinculación.
- XI–XII. Se ejecutan las pruebas, el análisis y la compilación Android. La prueba física de SMS queda fuera de esta verificación.
