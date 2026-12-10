# Plan — Chat privado

Se reutilizan los controles y canales de SMS, Bluetooth y Wi-Fi Direct. Cada sobre de chat lleva una variante autenticada distinta del sobre de diagnóstico. El contenido cifrado contiene el UUID del mensaje y texto UTF-8. El selector de transporte y las pantallas de envío muestran el mismo historial local.

El repositorio de vinculación serializa la escritura del envío antes de pasarlo al puente y la aceptación del mensaje con su contador. El registro seguro existente conserva texto, hora local, dirección y confirmación de transporte. La desvinculación archiva los mensajes sin conservar el material de comunicación, en la misma escritura. Los registros de versiones anteriores pueden abrirse con una conversación inicialmente vacía.

## Control de la constitución

- I–III. Sin backend, cuenta ni permisos adicionales. Se reutilizan las conexiones locales y el almacenamiento seguro.
- IV–V. El chat requiere consentimiento previo mediante un vínculo activo. Cada transporte conserva su cifrado por dirección. Los sobres de chat y diagnóstico usan contextos distintos.
- VI–VIII. La vista del historial y el controlador de chat se comparten entre transportes. Las pruebas cubren cifrado, persistencia, estado de envío y archivo.
- IX–X. El historial pertenece a una relación y se presenta en burbujas separadas por dirección. La hora se asigna al guardar en cada dispositivo. La interfaz mantiene márgenes de 16 dp y estados explícitos.
- XI–XII. Se verifican el análisis, las pruebas y la APK Android. La prueba física de cada radio se registra en su propia especificación.
