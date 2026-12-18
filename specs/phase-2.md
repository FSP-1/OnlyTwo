# OnlyTwo 1.1 — Fase 2

Conectar las funciones existentes para que la pareja pueda planificar, registrar y recorrer su historia desde dos móviles. Las capturas son referencias de composición. Los nombres, cifras e imágenes de ejemplo pertenecen a esas referencias.

Cada fila se trabaja por separado, con `spec.md`, `plan.md` y `tasks.md`. La numeración continúa después de la Spec 023. La Spec 099 sigue siendo el lugar de los ajustes transversales de calidad de vida.

| Spec | Entrega | Alcance y dependencias |
| --- | --- | --- |
| [024](024-advanced-synchronization/spec.md) | Advanced Synchronization | Reutilizar la cola, UUID, revisiones y confirmaciones existentes. Mejorar idempotencia, reintentos, borrados y compatibilidad. Validar integridad y reanudación con las funciones que transfieren archivos. |
| [025](025-advanced-private-chat/spec.md) | Advanced Private Chat | Conversación y compositor en primer plano, con transportes en configuración. Respuestas, edición y borrado, reacciones, búsqueda, favoritos, fijados y programación. Entrega y lectura con confirmaciones reales. Fotos y voz en colaboración con Recuerdos. SMS sujeto a permiso, preferencias y coste. |
| [026](026-our-relationship-space/spec.md) | Our Relationship Space | Nombre compartido, perfiles y apodos, fecha real de inicio independiente del vínculo técnico, aniversarios, historia, canción local y gestión de seguridad o cierre. La información nutre el calendario y el panel. |
| [027](027-advanced-shared-calendar/spec.md) | Advanced Shared Calendar | Vistas mensual, semanal, diaria y agenda. Categorías con iconos y colores, horarios, recurrencia, lugar y confirmación de asistencia. Los vínculos con otras funciones llegan en la Spec 034. |
| [028](028-local-notifications-reminders/spec.md) | Local Notifications & Reminders | Recordatorios programados en cada móvil desde el calendario, con permisos y cancelación al editar o borrar. Extender a otros orígenes mediante su identificador cuando lo necesiten. |
| [029](029-advanced-shared-goals/spec.md) | Advanced Shared Goals & Bucket List | Subtareas, categorías, prioridades, fechas, responsables, progreso, notas, portadas, lista y tablero. Recurrencia, estados de cierre y celebración. Publicar los logros en la historia mediante la Spec 034. |
| [030](030-advanced-memories-albums/spec.md) | Advanced Memories & Albums | Colecciones, importación múltiple, metadatos, favoritos, filtros, visualizador y collages. Miniaturas y transferencia cercana con progreso, cancelación y reanudación. Fechas legibles. |
| [031](031-advanced-couple-journal/spec.md) | Advanced Couple Journal | Títulos, formato, etiquetas, filtros, búsqueda, adjuntos por referencia al álbum, favoritos y borradores. Reacciones, comentarios y cartas compartidas. Las entradas privadas quedan en el móvil. |
| [032](032-emotional-connection/spec.md) | Emotional Connection | Estados con iconos, notas, caducidad e historial privado opcional. Corazones, abrazos, besos y «Pienso en ti». Sin puntuaciones de relación ni rachas obligatorias. |
| [033](033-couple-questions-activities/spec.md) | Couple Questions & Activities | Preguntas y actividades opcionales. Guardar respuestas en el diario respetando la visibilidad que elija cada persona. |
| [034](034-cross-feature-integration/spec.md) | Cross-feature Integration | Asociar calendario, metas, recuerdos y diario por ID. Ejemplo de aceptación: planificar un viaje, añadir las fechas, guardar fotos y entradas y completar la meta. Resolver referencias rotas al borrar. |
| [035](035-advanced-relationship-timeline/spec.md) | Advanced Relationship Timeline | Proyección de los datos originales. Agrupación y orden por fecha, filtros, hitos, destacados, vistas vertical, horizontal y tarjetas, navegación al origen, planes futuros y «Un día como hoy». |
| [036](036-relationship-statistics/spec.md) | Relationship Statistics | Calcular cifras a partir de las fuentes existentes. Resumen anual y agregados para el inicio, con reglas claras de visibilidad. |
| [037](037-advanced-couple-dashboard/spec.md) | Advanced Couple Dashboard | Contador desde la fecha real, perfiles y estados, próximas citas y aniversarios, recuerdos, estadísticas y gestos rápidos. Bloques que se puedan ordenar y ocultar. |
| [038](038-shared-history-pdf/spec.md) | Shared History Export | Exportar la historia en PDF generado en el dispositivo y mantener las opciones de copia cifrada en su flujo existente. |

## Criterios de implementación

- Reutilizar modelos, repositorios, pantallas y componentes Flutter existentes cuando sus responsabilidades encajen. Compartir lógica cuando haya más de un consumidor real.
- Mantener las reglas de cada función en su propia área. El transporte autentica y envía tramas. Los consumidores interpretan los datos. Entre funciones se pasan IDs y se consulta al propietario del dato cuando haga falta.
- Aplicar el estilo de las referencias con el sistema de temas de la Spec 019. Conservar diseño predeterminado, retro y Soft UI, modo claro y oscuro, paletas y formatos de fecha en español e inglés.
- Comprobar el alcance de cada spec con pruebas dirigidas. La validación bidireccional de SMS, Bluetooth y Wi-Fi Direct sigue pendiente con dos Android reales.
