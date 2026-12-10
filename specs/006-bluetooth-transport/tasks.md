# Tareas — Transporte Bluetooth

- [x] Definir el protocolo, los permisos y los criterios de aceptación.
- [x] Verificar cifrado, separación respecto a SMS, repeticiones y desvinculación.
- [x] Integrar el puente Android y la pantalla Flutter. Compilar la APK.
- [ ] Probar el intercambio Bluetooth en ambos sentidos con dos Android reales.

## Verificación

El análisis Flutter pasó sin incidencias y las 23 pruebas pasaron. Las pruebas verificaron la separación entre los sobres SMS y Bluetooth, el límite de tamaño, el rechazo de repeticiones y la eliminación de los contadores al desvincular. La prueba de interfaz ejercitó una lista simulada de dispositivos emparejados, el transporte de ciphertext y el cierre de recepción. Se compiló la APK de depuración y en un emulador se comprobó que la pantalla exige el vínculo de OnlyTwo y abre Ajustes Bluetooth. Los dos emuladores exponen la misma dirección Bluetooth. Queda pendiente el intercambio por radio en dos móviles Android reales, así como la prueba física bidireccional de SMS.
