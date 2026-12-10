# Plan — Transporte Wi-Fi Direct

Android usa WifiP2pManager para descubrir dispositivos y crear o unir un grupo. Se solicita NEARBY_WIFI_DEVICES en Android 13 o posterior y el permiso de ubicación requerido por las API antiguas en Android 12 o anterior. En versiones que exigen activar la ubicación del sistema para descubrir, se indica al usuario. El permiso INTERNET habilita sockets locales de Android.

El propietario abre un socket TCP en la dirección del grupo. El cliente se conecta a esa única dirección y el socket admite mensajes en los dos sentidos. Cada trama lleva una longitud de 16 bits en orden de red y hasta 1434 bytes ASCII. El puente limita el tiempo de conexión y de lectura de tramas parciales y cierra los sockets con el ciclo de vida de la pantalla.

Se reutiliza AES-256-GCM con el prefijo OT7:, el contexto HKDF de Wi-Fi Direct y una ventana independiente contra repeticiones. La aplicación verifica la autenticación y registra el contador antes de mostrar texto.

## Control de la constitución

- I–III. Sin backend, sin router, sin cuentas. El número de teléfono no interviene. La identidad de la relación es independiente de las direcciones de radio.
- IV–V. Descubrimiento y conexión iniciados por el usuario. La aplicación verifica la autenticación del sobre y el estado de la relación.
- VI–VIII. Flutter coordina la vista y el cifrado. Kotlin crea el grupo y gestiona el socket. Las pruebas revisan la separación de canales y la interacción con la plataforma.
- IX–X. Solo se guardan contadores por relación. La pantalla usa una columna con margen de 16 dp, separaciones de 8 a 16 dp y estados explícitos.
- XI–XII. Se ejecutan las pruebas y el análisis y se compila la APK. Se registra por separado la prueba de radio.

[Wi-Fi Direct en Android](https://developer.android.com/develop/connectivity/wifi/wifi-direct)
