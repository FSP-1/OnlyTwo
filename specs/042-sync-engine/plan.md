# Plan — Motor de sincronización

## Diseño

Persistir el identificador de la última ronda terminada y el de la ronda abierta dentro del ciclo de vida del vínculo. Una instalación sin punto de control comienza en modo inicial, una ronda abierta se retoma en modo recuperación y una ronda finalizada pasa a incremental. Un nuevo vínculo empieza con un punto de control vacío.

Capturar mensajes y cambios compartidos en una sola lectura serializada al comenzar el turno. Esta fotografía local de la cola es el manifiesto del lote. Construir los envíos a partir de sus IDs y verificar que siguen pendientes al preparar cada trama. El manifiesto de carga no se transmite ni incluye entradas privadas. El protocolo de control conserva los pasos y la versión de la Spec 024. Los acuses persistidos siguen determinando qué elementos pueden dejar de retransmitirse.

## Verificación

Ejercitar el flujo real con dos repositorios vinculados, el transporte simulado y datos sintéticos. Comparar una ronda con cambios con una ronda equivalente tras acumular historial. Interrumpir una ronda después de recibir contenido y antes de su acuse, reabrir ambos repositorios y verificar su convergencia. Introducir cambios durante una carga inicial y comprobar la cola después del turno.

## Constitución

Mantener la separación entre la coordinación de turnos, la cola de dominio y la persistencia. Reutilizar las tramas autenticadas y el almacenamiento existente. La ejecución local usa datos sintéticos. Las mediciones y pruebas de radios reales corresponden a su matriz de fase 3.
