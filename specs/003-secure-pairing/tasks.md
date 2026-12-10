# Tareas — Vinculación segura

- [x] Definir el protocolo y los criterios de aceptación.
- [x] Probar consentimiento, persistencia, caducidad y rechazo de mensajes.
- [x] Implementar el intercambio y la pantalla de vinculación.
- [x] Ejecutar el análisis, las pruebas y compilar Android.

## Verificación

El análisis de Flutter pasó sin incidencias y las diez pruebas automatizadas pasaron. Las dos identidades de prueba completaron el flujo y guardaron la misma clave de relación. Las pruebas rechazaron firmas alteradas, confirmaciones propias, claves efímeras de orden bajo e invitaciones caducadas. En un emulador Android se creó una invitación desde el perfil y se recuperó al volver a abrir la aplicación tras forzar su detención.
