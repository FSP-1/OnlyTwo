# Spec 041 — Consistencia y resolución de conflictos

## Alcance

Unificar la resolución de cambios sobre el mismo ID en calendario, metas y álbumes compartidos. Conservar la autoría de las entradas de diario y los identificadores independientes de mensajes y fotos. Mantener el formato de sincronización existente.

## Reglas y aceptación

- Una edición con mayor revisión lógica gana. En empate, gana el dispositivo que inició el vínculo, con independencia del orden de llegada y de los relojes.
- Una baja persistida prevalece sobre una edición concurrente o retrasada. Guardar una cita o aniversario con el mismo título y fecha civil conserva su revisión y su estado de envío.
- Una retransmisión idéntica puede renovar su acuse sin aplicar de nuevo el cambio. Una entrega antigua no reemplaza una revisión más reciente.
- La vista de álbumes compartidos presenta el mismo orden por nombre e ID en ambos extremos. Las escrituras independientes del diario se conservan y las privadas permanecen en su dispositivo.
- Al desvincularse, una trama del vínculo anterior no modifica el historial archivado ni un vínculo posterior.

[Plan](plan.md) · [Tareas](tasks.md)
