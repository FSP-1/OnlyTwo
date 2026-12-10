# Tareas — Chat privado

- [x] Definir el historial, el estado local y los límites.
- [x] Verificar aislamiento, persistencia, repetición y desvinculación.
- [x] Integrar la conversación en los tres transportes y compilar Android.
- [x] Mantener pendientes las pruebas físicas bidireccionales de los tres transportes.

## Verificación

El análisis Flutter pasó sin incidencias y las 31 pruebas pasaron. Las pruebas verificaron la conversación compartida entre transportes, la autenticación, el límite SMS, el estado local, la persistencia, el aislamiento de la relación anterior y la navegación del chat. Compiló la APK de depuración. Las pruebas bidireccionales de SMS, Bluetooth y Wi-Fi Direct en móviles físicos conservan el estado pendiente en sus propias especificaciones.

En dos emuladores Android vinculados se abrió el chat por Wi-Fi Direct y se intercambiaron dos mensajes distintos, uno en cada sentido. Los dos receptores mostraron el texto autenticado. Después de forzar la detención y volver a abrir OnlyTwo, ambos emuladores recuperaron los dos mensajes en el historial del chat.
