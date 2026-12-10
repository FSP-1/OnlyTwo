# Spec 005 — Transporte SMS cifrado

Una pareja vinculada puede enviar texto breve de prueba por SMS desde la APK de depuración. El número de destino se escribe al enviar. La autenticación se basa en la clave del vínculo.

## Criterios de aceptación

- El puente Android recibe exclusivamente el sobre cifrado para enviar. Solo el móvil con el vínculo y la clave correctos puede autenticarlo y mostrar el texto.
- El sobre cabe en un segmento. El texto admite de 1 a 69 bytes UTF-8. Android verifica la segmentación antes de enviar.
- OnlyTwo ignora SMS ajenos al formato, sobres modificados, mensajes de otra relación y mensajes reflejados o repetidos. Los mensajes desordenados se admiten dentro de una ventana de 64 posiciones.
- Los contadores se conservan al reiniciar. La desvinculación elimina los contadores junto con la sesión. Otra vinculación empieza con claves y contadores independientes.
- La pantalla distingue la confirmación de envío de Android de la recepción verificada. La sesión debe estar activa, con la pantalla abierta en ambos móviles para la prueba. El prototipo no guarda el texto ni el teléfono, y aún no hay cola.
- La prueba de SMS en ambos sentidos con dos Android reales queda pendiente. El estado de Wi-Fi y datos móviles es indiferente para la prueba.
