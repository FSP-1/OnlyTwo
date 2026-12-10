# Probar Wi-Fi Direct en dos Android

1. Instala la APK de depuración y [vincula las dos instalaciones](../003-secure-pairing/quickstart.md). Comprueba que ambas muestran el vínculo activo.
2. Enciende el Wi-Fi en ambos móviles. No necesitas conectarte a un router y puedes dejar apagados los datos móviles.
3. En A, abre **Mi perfil → Wi-Fi Direct**, pulsa **Crear grupo** y acepta el permiso de Android. Espera el mensaje de que el grupo está creado.
4. En B, abre **Wi-Fi Direct**, pulsa **Buscar móviles**, acepta el permiso y selecciona A. Pulsa **Conectar al grupo**. Si Android muestra un diálogo de conexión, confirma la invitación. Si la búsqueda falla, comprueba los permisos y activa la ubicación del sistema si tu versión de Android la requiere.
5. Cuando ambos indiquen **Conexión Wi-Fi Direct lista**, envía un texto de prueba de A a B. Comprueba que coincide en **Último texto autenticado**. Repite de B a A en la misma conexión.
6. Pulsa **Desconectar** al terminar.

| Sentido | Escritura local completada | Coincide el texto autenticado | Resultado |
| --- | --- | --- | --- |
| A → B | Pendiente | Pendiente | Pendiente |
| B → A | Pendiente | Pendiente | Pendiente |

Esta tabla es para Wi-Fi Direct. Los intercambios físicos de SMS y Bluetooth siguen pendientes en sus respectivas especificaciones.
