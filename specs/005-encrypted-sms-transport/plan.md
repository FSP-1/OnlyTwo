# Plan — Transporte SMS cifrado

OnlyTwo reutiliza el puente Kotlin y los permisos de depuración de la Spec 001. Flutter cifra y verifica por encima del puente. AES-256-GCM usa un nonce aleatorio de 96 bits y claves direccionales HKDF-SHA256 derivadas de la clave de relación. El identificador de relación y el rol separan contextos. Cada clave se limita a menos de 2^32 mensajes. El prefijo y la cabecera se autentican como datos asociados.

Formato de un segmento. El prefijo ASCII OT5: precede a Base64 URL sin relleno de una cabecera con UUID de 16 bytes, contador big-endian de 4 bytes y nonce de 12 bytes, seguida del cifrado y una etiqueta de 16 bytes. Con 69 bytes de texto, se usan 160 caracteres. Android confirma que el sobre final cabe en un segmento mediante SmsManager.divideMessage.

El repositorio de vinculación serializa la reserva del contador y la recepción con los cambios de relación, y escribe los contadores en el mismo registro seguro. Se reserva antes de entregar el sobre a Android. Una confirmación de Android solo describe el envío local. El operador puede observar el número, el momento y el sobre cifrado, incluido el identificador de relación que lleva la cabecera.

## Control de la constitución

- I–III. Sin backend. El número se usa como dirección de transporte. La aplicación conserva contadores, no el teléfono ni el texto de prueba.
- IV–V. El envío exige un vínculo y una acción del usuario. La recepción verifica contexto, AEAD y repetición antes de mostrar texto.
- VI–VIII. El formato y el cifrado son independientes de Kotlin. El repositorio protege el ciclo de vida y la vista expone estado y errores.
- IX–X. El contenido autenticado solo se muestra durante la prueba. Los contadores quedan asociados a la relación activa. La pantalla usa una columna con margen de 16 dp y espaciado de 8 a 16 dp.
- XI–XII. Pruebas Dart y Flutter, compilación Android y verificación de recepción simulada cuando haya emulador. La prueba física queda pendiente.

[AES-GCM y límites de uso](https://www.rfc-editor.org/rfc/rfc9053.html) · [HKDF](https://www.rfc-editor.org/rfc/rfc5869.html) · [SmsManager de Android](https://developer.android.com/reference/android/telephony/SmsManager)
