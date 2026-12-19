# OnlyTwo 1.2 — Rendimiento, sincronización y fiabilidad

La fase 3 mejora la infraestructura de las funciones existentes. Los datos permanecen en los dispositivos autorizados y las mediciones emplean datos sintéticos. Se continúa la numeración tras la Spec 038, que pertenece a la 1.1.

| Spec | Entrega | Alcance |
| --- | --- | --- |
| [039](039-test-infrastructure/spec.md) | Infraestructura de pruebas y datos sintéticos | Extraer los helpers de emparejamiento existentes. Añadir un generador de mensajes y un transporte simulado en test. Documentar la matriz Dart, emuladores y Android físico. |
| [040](040-performance-baseline/spec.md) | Línea base y benchmarks | Ejecutar calentamiento y repeticiones por escenario, conservar una referencia por plataforma y ajustar los objetivos con los resultados. |
| [041](041-sync-consistency/spec.md) | Consistencia y resolución de conflictos | Reutilizar revisiones y reglas de dominio. Fijar las invariantes del almacenamiento antes de introducir manifiestos. |
| [042](042-sync-engine/spec.md) | Motor de sincronización | Extender el coordinador actual, negociar capacidades, verificar el vínculo activo y aplicar lotes con acuses tras persistir. |
| [043](043-adaptive-transfer/spec.md) | Transporte adaptativo y carga masiva | Reutilizar los transportes actuales y definir presupuestos por canal y una cola con prioridad y contrapresión. |
| [044](044-bulk-testing/spec.md) | Pruebas de volumen | Extender los generadores y ejecutar inserción, sincronización y eliminación de volumen. |
| [045](045-fuzz-testing/spec.md) | Pruebas generativas y entradas inválidas | Generar Unicode y estructuras inválidas acotadas con Flutter Test y comprobar sus invariantes. |
| [046](046-fault-injection/spec.md) | Inyección de fallos y recuperación | Extender el simulador e introducir dobles de persistencia. Reservar radio y reinicios reales para Android físico. |
| [047](047-stress-testing/spec.md) | Pruebas de estrés | Ejecutar cargas mixtas con las semillas y el simulador de fallos. Medir también la navegación durante transferencias. |
| [048](048-sync-optimization/spec.md) | Optimización medida de la sincronización | Comparar deltas, lotes, compresión, deduplicación y ventanas. Adoptar reconciliación avanzada solo si mejora los resultados medidos. |
| [049](049-soak-testing/spec.md) | Pruebas prolongadas y cierre de calidad | Separar verificaciones rápidas de las ejecuciones largas y repetir los benchmarks de referencia antes de cerrar 1.2. |

Las herramientas y la línea base preceden a los cambios del protocolo. La consistencia precede al motor, y el transporte adaptativo se apoya en ese motor. Las pruebas de volumen, entradas inválidas, fallos y estrés dan evidencia para optimizar. Las sesiones prolongadas y la comparación final cierran la fase.

## Cómo ejecutar la Spec 039

| Nivel | Entorno | Qué valida |
| --- | --- | --- |
| 1 | Flutter Test con dos repositorios vinculados y un enlace simulado | Colas, entrega bidireccional, acuses y persistencia. Se ejecuta localmente y en GitHub Actions. |
| 2 | Dos emuladores Android | Integración de la app y del ciclo de vida. Pendiente de incorporar escenarios a la automatización. |
| 3 | Dos Android físicos | SMS, Bluetooth y Wi-Fi Direct en ambos sentidos, consumo y caudal. Pendiente de ejecución. |

Desde la raíz, ejecuta:

    flutter test test/sync_infrastructure_test.dart

La prueba usa las semillas 39 y 40 y compara el historial persistido en ambos extremos. El simulador limita las tramas procesadas para detectar rondas que no terminan. Los tamaños de volumen y las mediciones se incorporan en las specs siguientes.
