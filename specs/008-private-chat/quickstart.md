# Probar el chat privado

1. Vincula las dos instalaciones de OnlyTwo. En ambas, abre **Mi perfil → Chat privado** y elige el mismo transporte.
2. Configura la conexión desde la pantalla elegida. Para SMS en la APK de depuración, concede el permiso e indica el número. Para Bluetooth, empareja en Android y habilita la recepción. Para Wi-Fi Direct, crea el grupo en un móvil y conéctate desde el otro.
3. Mantén abierto el chat por el transporte elegido en los dos móviles. Escribe un mensaje y pulsa **Enviar**. En el otro móvil, comprueba el texto y su estado **Recibido**. Responde con algo distinto.
4. Vuelve a **Chat privado** y abre otro transporte. Debes ver el mismo historial. Reinicia OnlyTwo y comprueba que la conversación sigue disponible.
5. Si desvinculas una pareja, abre **Mi perfil → Vincular dispositivos → Relaciones archivadas** para consultar sus mensajes. La conversación de una vinculación nueva empieza vacía.

**Aceptado por el transporte** significa que Android aceptó el SMS, que el socket Bluetooth confirmó la lectura de bytes o que OnlyTwo escribió en la conexión Wi-Fi Direct. Comprueba la recepción en el otro móvil. El chat no reintenta automáticamente una operación sin confirmación.
