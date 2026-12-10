# Spec 003 — Vinculación segura

Dos personas pueden vincular sendas instalaciones de OnlyTwo mediante un intercambio manual de invitación, respuesta y confirmaciones. Cada una debe comparar el código de verificación con la otra persona por un medio de confianza y aprobar el vínculo en su propio móvil.

## Criterios de aceptación

- La invitación caduca a los 15 minutos. La respuesta corresponde a una única invitación y el código de verificación coincide en ambos móviles.
- Cada instalación exige una aprobación local y una confirmación criptográfica válida de la otra antes de activar el vínculo.
- Se rechazan códigos corruptos, firmas inválidas, invitaciones propias o caducadas, confirmaciones de otro intercambio y la presentación de una confirmación propia como si fuera de la pareja.
- El progreso y el vínculo activo sobreviven al reinicio. Una instalación con vínculo activo no puede crear otro.
- Los códigos de intercambio contienen datos públicos y pruebas criptográficas. Las claves privadas y la clave de relación permanecen en almacenamiento seguro.
- El intercambio se puede hacer sin SMS. La prueba bidireccional de SMS en teléfonos reales sigue pendiente en la Spec 001.
