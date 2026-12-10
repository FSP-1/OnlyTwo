# Spec 004 — Desvinculación y ciclo de vida de la relación

Cualquiera de las dos personas puede terminar el vínculo en su dispositivo aunque la otra esté desconectada. La relación pasa a un historial local de solo lectura y deja de ser elegible para la comunicación.

## Criterios de aceptación

- Al confirmar la desvinculación, OnlyTwo elimina la sesión activa y su clave de relación del almacenamiento local en la misma escritura que conserva el registro archivado.
- La persona que desvincula puede copiar después un aviso firmado. El otro móvil solo acepta el aviso si procede de la identidad verificada y corresponde exactamente a su relación actual.
- La desvinculación y el historial persisten tras reiniciar. Cada registro archivado conserva su identificador de relación, el identificador de la otra instalación, la fecha local de cierre y el origen de la baja.
- Una relación archivada no se reactiva al repetir sus invitaciones o confirmaciones. Un aviso antiguo no modifica una relación posterior.
- Se puede vincular la misma instalación u otra mediante una invitación nueva. El vínculo nuevo tiene un identificador y una clave distintos y conserva los registros anteriores por separado.
- Las sesiones guardadas por la Spec 003 siguen siendo válidas. Aún no existen mensajes ni recuerdos que archivar.
- El aviso se copia manualmente. La prueba SMS en ambos sentidos con dos Android reales sigue pendiente en la Spec 001.
