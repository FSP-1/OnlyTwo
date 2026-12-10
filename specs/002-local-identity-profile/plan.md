# Plan — Identidad local y perfil

Flutter abre la pantalla de perfil. El modelo de vista coordina la carga y el guardado con un repositorio local. El repositorio genera el UUID y las semillas con las bibliotecas instaladas y deriva las claves públicas con Ed25519 y X25519. Guarda un registro JSON versionado en flutter_secure_storage, protegido por el mecanismo Android Keystore de la dependencia. Guardar la identidad y el perfil en un solo registro permite conservar las semillas cuando cambia el nombre. Si falla la lectura, se ofrece reintentar sin borrar el registro.

## Control de la constitución

- I–III. Sin acceso a Internet, número de teléfono ni permisos nuevos. El perfil queda en el dispositivo y se excluye de las copias del sistema.
- IV–V. Esta especificación prepara la identidad para una futura vinculación. Las claves de firma y acuerdo son independientes. El almacenamiento seguro conserva las semillas.
- VI–VIII. La vista usa un modelo de vista y un repositorio. Las pruebas crean instalaciones independientes y verifican persistencia, validación y recuperación ante errores.
- IX–X. El usuario edita su nombre en una columna con margen de 16 dp, separaciones de 8 a 16 dp y estados visibles de carga, error y guardado. El perfil pertenece a la instalación.
- XI–XII. Se ejecutan pruebas Flutter, análisis estático y una comprobación en Android. Se reutilizan las dependencias del proyecto.
