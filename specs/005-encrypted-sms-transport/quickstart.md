# Probar el SMS cifrado en dos Android

1. Instala la APK de depuración en dos móviles Android con SIM, cobertura y una SIM predeterminada para SMS.
2. Vincula las dos instalaciones según la [guía de vinculación](../003-secure-pairing/quickstart.md). Comprueba que ambas muestran el vínculo activo.
3. En los dos móviles, abre **Mi perfil → SMS cifrado** y pulsa **Habilitar permisos SMS**. Mantén la pantalla abierta.
4. En A, escribe el número de B en formato internacional y un texto breve de prueba. Pulsa **Enviar SMS cifrado**. Anota si Android confirmó el envío. En B, verifica que el texto aparece bajo **Último texto autenticado** y coincide.
5. Repite desde B hacia A con un texto diferente.

| Sentido | Android confirmó el envío | El texto autenticado coincide | Resultado |
| --- | --- | --- | --- |
| A → B | Pendiente | Pendiente | Pendiente |
| B → A | Pendiente | Pendiente | Pendiente |

Puedes mantener el Wi-Fi y los datos móviles en su estado habitual. La prueba física queda pendiente hasta comprobar ambos sentidos.
