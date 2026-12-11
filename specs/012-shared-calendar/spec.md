# Spec 012 — Calendario compartido

Desde **Inicio → Calendario**, una pareja vinculada puede consultar las fechas de su relación activa y añadir, editar o eliminar citas de día completo. Los cambios se guardan en el móvil y se envían mediante **Sincronizar** en el transporte de chat elegido.

## Criterios de aceptación

- El calendario mensual distingue las fechas que tienen citas. Seleccionar una fecha muestra las citas del día.
- Cada cita tiene una fecha civil y un título de hasta 26 bytes UTF-8. La misma fecha se conserva aunque los móviles tengan husos horarios distintos. Este tamaño permite enviar la cita por cualquiera de los tres transportes.
- Ambas personas pueden editar y eliminar citas. Las ediciones simultáneas convergen por revisión y rol de vinculación. La eliminación prevalece sobre cualquier edición concurrente o atrasada de la misma cita.
- Las citas y los cambios pendientes persisten tras reiniciar. Cada cambio permanece pendiente hasta que se autentica el acuse del otro móvil.
- La agenda pertenece al vínculo activo. Al desvincular se elimina su agenda local y una relación nueva comienza vacía.
- Las pruebas físicas bidireccionales de SMS, Bluetooth y Wi-Fi Direct continúan pendientes.

## Diseño

El calendario reutiliza los sobres cifrados del chat, los acuses y el registro seguro de la relación. Cada cambio lleva un identificador de operación, el identificador de la cita y una revisión. El alta o edición añade la fecha y el título. La eliminación conserva una marca que impide que una revisión anterior restaure la cita. La pantalla funciona sin Internet y no solicita permisos adicionales.

## Uso y verificación

Abre **Inicio → Calendario** y selecciona un día. Usa **Añadir cita** o el menú de una cita para editarla o eliminarla. Cuando los cambios estén listos para compartir, abre el chat con el mismo transporte en ambos móviles y usa **Sincronizar**.

El análisis de los archivos afectados pasó sin incidencias. Pasaron solo las cuatro pruebas de esta especificación. Cubrieron el tamaño de un SMS, los acuses, las ediciones concurrentes, la eliminación, la persistencia, la edición sin conexión y el acceso desde Inicio.
