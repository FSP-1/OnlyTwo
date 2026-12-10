# Probar Bluetooth en dos Android

1. Instala la APK en los dos móviles. Activa Bluetooth y empareja los teléfonos entre sí desde **Ajustes de Android → Bluetooth**. Comprueba que se muestran en las listas de dispositivos emparejados.
2. Vincula las dos instalaciones en OnlyTwo con la [guía de vinculación](../003-secure-pairing/quickstart.md). El emparejamiento de Android establece el enlace de radio y el vínculo de OnlyTwo autentica el texto.
3. En ambos móviles, abre **Mi perfil → Bluetooth**, pulsa **Cargar dispositivos** y concede el permiso que Android solicite. Pulsa **Activar recepción**.
4. En A, selecciona B, escribe un texto de prueba y pulsa **Enviar por Bluetooth**. Verifica que B muestra exactamente el mensaje en **Último texto autenticado**.
5. Repite desde B hacia A con un texto diferente.

| Sentido | Llegaron los bytes al socket | Coincide el texto autenticado | Resultado |
| --- | --- | --- | --- |
| A → B | Pendiente | Pendiente | Pendiente |
| B → A | Pendiente | Pendiente | Pendiente |

Deja Bluetooth activado durante la prueba. El Wi-Fi y los datos móviles pueden permanecer desactivados. La prueba Bluetooth física y la prueba bidireccional de SMS de la Spec 005 se registran por separado.
