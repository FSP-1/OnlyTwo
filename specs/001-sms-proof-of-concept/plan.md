# Plan — Prueba de comunicación por SMS

La pantalla Flutter usa un modelo de vista y un adaptador de plataforma. Kotlin solicita SEND_SMS y RECEIVE_SMS y utiliza SmsManager y SMS_RECEIVED mientras está abierta la actividad. El código de prueba ASCII ocupa un segmento. El manifiesto de depuración declara los permisos y la aplicación de distribución omite la pantalla experimental.

## Control de la constitución

- I–III. Sin backend ni acceso a la bandeja de SMS. La comunicación usa la red telefónica y la app solo procesa códigos sintéticos.
- IV–V. Cada envío es voluntario. El experimento utiliza exclusivamente datos sintéticos, sin cuentas ni vínculo de pareja.
- VI–VIII. La vista usa un modelo de vista y un adaptador de Flutter. Las pruebas verifican la acción explícita y los estados visibles.
- IX–X. El experimento mantiene datos en memoria. Utiliza una columna con margen de 16 dp, separaciones de 8 a 16 dp y estados de envío y recepción en la misma pantalla.
- XI–XII. Análisis, pruebas Flutter, compilación APK y prueba bidireccional física. Se reutilizan las API nativas, sin nuevas dependencias.
