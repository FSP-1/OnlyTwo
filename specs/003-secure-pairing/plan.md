# Plan — Vinculación segura

Flutter presenta el estado de la vinculación desde el perfil. El repositorio utiliza la identidad Ed25519 de la instalación para firmar los mensajes. Cada participante genera un par efímero X25519. La invitación y la respuesta firman los roles, los identificadores, las claves públicas y la caducidad. La respuesta también firma el hash de la invitación. El transcript ordenado se incorpora a HKDF-SHA256. Se comprueba que el resultado de X25519 no sea todo ceros.

HKDF deriva por separado la clave de verificación visible de 128 bits, la clave HMAC para las pruebas de confirmación y la clave de relación. Las confirmaciones firman la prueba, la sesión y el rol. Cada instalación conserva su confirmación exportable para que la otra pueda terminar. Al activar el vínculo se elimina la semilla efímera del registro y se conserva la clave de relación en almacenamiento seguro.

## Control de la constitución

- I–III. Sin número de teléfono ni backend. El intercambio manual funciona fuera de la red de datos de OnlyTwo.
- IV–V. Comparación por un canal de confianza, aprobación local explícita, confirmaciones autenticadas, caducidad y un vínculo activo como máximo.
- VI–VIII. La vista usa un modelo de vista y un repositorio. Las pruebas ejercitan dos identidades y los rechazos relevantes.
- IX–X. Un registro privado de vinculación. La pantalla usa una columna con margen de 16 dp, separaciones de 8 a 16 dp y controles visibles según el estado.
- XI–XII. Se usan las bibliotecas instaladas para X25519, Ed25519, HKDF y HMAC. Se ejecutan las pruebas, el análisis y la compilación Android. El flujo de vinculación requiere revisión del protocolo antes de una distribución pública.

Referencias de primitivas. [X25519](https://www.rfc-editor.org/rfc/rfc7748.html) · [HKDF](https://www.rfc-editor.org/rfc/rfc5869.html) · [Ed25519](https://www.rfc-editor.org/rfc/rfc8032.html)
