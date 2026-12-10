# Spec 001 — Prueba de comunicación por SMS

Como persona que evalúa OnlyTwo, quiero intercambiar mensajes sintéticos entre dos móviles Android físicos para comprobar la viabilidad del transporte telefónico. El estado del Wi-Fi y de los datos móviles es indiferente para la aceptación de esta especificación.

## Criterios de aceptación

- Con la aplicación abierta en ambos móviles y cobertura disponible, A envía un único SMS de prueba a B. B muestra el código recibido y este coincide con el de A.
- Se repite la prueba de B a A con un código nuevo y coincidente.
- Solo una pulsación explícita puede iniciar el envío. El número se valida y el texto se genera automáticamente.
- La pantalla distingue el resultado de envío de Android de la recepción observada en el otro móvil. Ante una denegación de permisos o un fallo de envío muestra un error.
- OnlyTwo ignora SMS ajenos al formato de prueba y conserva únicamente códigos de prueba en memoria. El operador y la aplicación de SMS del teléfono pueden conservar sus propios registros.
- La prueba queda pendiente hasta completar ambos sentidos con dos teléfonos físicos.
