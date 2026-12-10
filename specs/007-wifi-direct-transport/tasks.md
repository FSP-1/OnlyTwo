# Tareas — Transporte Wi-Fi Direct

- [x] Definir el protocolo y los criterios de aceptación.
- [x] Verificar cifrado, separación de transportes, repetición y desvinculación.
- [x] Integrar la pantalla y el puente Android. Compilar la APK.
- [ ] Registrar el intercambio Wi-Fi Direct en ambos sentidos en dos móviles Android reales.

## Verificación

El análisis Flutter pasó sin incidencias y las 27 pruebas pasaron. Las pruebas verificaron la separación entre Wi-Fi Direct, Bluetooth y SMS, el tamaño máximo, la autenticación y la eliminación de los contadores al desvincular. La prueba de interfaz ejercitó el descubrimiento y la conexión simulados, el envío de una trama cifrada y el cierre. La APK de depuración se compiló correctamente.

En dos emuladores Android conectados a la misma red Wi-Fi virtual se creó el grupo y se abrió la conexión directa. El emulador B mostró el texto autenticado enviado por A, y A mostró un texto distinto enviado por B. También se verificó la desconexión del grupo. La aceptación en móviles físicos queda pendiente.
