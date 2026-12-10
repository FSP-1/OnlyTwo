# Tareas — Transporte SMS cifrado

- [x] Definir el formato, los límites y los criterios de aceptación.
- [ ] Verificar confidencialidad, autenticación, repetición y desvinculación con pruebas.
- [x] Integrar Flutter y Android y compilar la APK.
- [ ] Registrar el intercambio bidireccional de SMS en dos Android reales.

## Verificación

El análisis de Flutter pasó sin incidencias y las 19 pruebas automatizadas pasaron. La prueba de interfaz verificó el envío de un sobre cifrado al canal Android simulado y la visualización del texto autenticado. La APK de depuración se compiló y se comprobó en un emulador que la pantalla cifrada exige un vínculo y que la prueba SMS original sigue recibiendo mensajes inyectados. El envío del SMS cifrado por la red telefónica y su recepción en ambos sentidos quedan pendientes en dos teléfonos físicos.
