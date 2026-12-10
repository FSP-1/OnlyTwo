# Prueba bidireccional con dos móviles Android

## Preparar los teléfonos

1. Compila la APK con `flutter build apk --debug`. Conecta por USB dos teléfonos Android con una SIM activa en cada uno y depuración USB habilitada. Usa `adb devices -l` para identificar sus números de serie.
2. Instala la APK en cada teléfono desde PowerShell. Sustituye `SERIE` por el identificador de cada móvil.
   ```powershell
   adb -s SERIE install -r build/app/outputs/flutter-apk/app-debug.apk
   ```
3. Comprueba en ambos teléfonos que hay cobertura, que el modo avión está desactivado y que se ha elegido una SIM predeterminada para SMS. Puedes mantener el Wi-Fi y los datos móviles en su estado habitual.
4. Abre OnlyTwo, pulsa **Habilitar permisos SMS** y acepta en ambos teléfonos. Mantén OnlyTwo visible durante toda la prueba. Si Android impide conceder los permisos, anota el fallo y el método de instalación. El instalador puede tener que autorizar los permisos restringidos.

## Comprobar ambos sentidos

1. En A, escribe el número de B en formato internacional y pulsa **Enviar SMS de prueba** una vez. Anota el código que muestra A cuando Android confirma el envío.
2. En B, comprueba que **Último código recibido** coincide exactamente con ese código.
3. Repite desde B hacia A. Comprueba que se recibe el nuevo código en A.

| Sentido | Código mostrado al enviar | Código recibido | Resultado |
| --- | --- | --- | --- |
| A → B | Pendiente | Pendiente | Pendiente |
| B → A | Pendiente | Pendiente | Pendiente |

El usuario ha comunicado que los SMS llegan en ambos sentidos. Queda pendiente registrar los códigos de prueba de OnlyTwo para cerrar la aceptación formal.

Registra también el modelo, la versión de Android, el operador y cualquier error de cada teléfono. Omite los números de teléfono en el informe. Si Android agota el tiempo de confirmación, comprueba el receptor antes de volver a enviar para evitar SMS duplicados.

La confirmación local y los SMS inyectados en un emulador sirven como diagnóstico. El criterio de aceptación exige coincidencia de códigos en los dos sentidos en teléfonos físicos.

- [Permisos de Android](https://developer.android.com/reference/android/Manifest.permission)
- [API de envío de Android](https://developer.android.com/reference/android/telephony/SmsManager)
- [API de recepción de Android](https://developer.android.com/reference/android/provider/Telephony.Sms.Intents)
