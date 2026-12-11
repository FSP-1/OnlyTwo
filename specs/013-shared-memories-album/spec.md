# Spec 013 — Recuerdos y álbum compartido

Desde **Inicio → Recuerdos**, una pareja vinculada puede añadir una foto del dispositivo, escribir un pie opcional y consultar las fotos que ha compartido su pareja. El selector de Android solo da acceso a la foto elegida.

## Criterios de aceptación

- OnlyTwo guarda una copia JPEG reducida de hasta 320 píxeles por lado y 24 KiB. La copia contiene los píxeles y el pie elegido. El archivo original y su ubicación en el dispositivo permanecen bajo el control del usuario.
- Las fotos se guardan sin conexión. **Sincronizar** envía fragmentos cifrados por Bluetooth o Wi-Fi Direct. SMS conserva los fragmentos pendientes para un transporte con mayor capacidad.
- La foto aparece al recibir y verificar todos sus fragmentos. Los acuses autentican cada fragmento. Los reintentos completan lo pendiente y las repeticiones mantienen una sola foto.
- Se puede quitar una foto propia del álbum compartido. La baja se sincroniza y descarta fragmentos atrasados de ese recuerdo.
- Al desvincular, las fotos completas quedan disponibles en el álbum archivado de solo lectura y se elimina cualquier transferencia incompleta. Los cambios de una relación anterior no se aplican al vínculo nuevo.
- Las pruebas bidireccionales de SMS, Bluetooth y Wi-Fi Direct en dos móviles Android reales siguen pendientes.

## Diseño

El álbum reutiliza el contexto autenticado del chat, los identificadores por operación y la cola de acuses. Un recuerdo se divide en fragmentos de 440 bytes como máximo. Cada fragmento identifica el recuerdo, su posición y el total. La recepción verifica tamaño, consistencia y dimensiones antes de mostrar la foto. El registro seguro de la relación conserva los fragmentos hasta completar la transferencia.

## Verificación

Ejecutar solo las pruebas del álbum con `flutter test --no-pub test/shared_album_test.dart`. Cubren la selección de una foto con un selector simulado, los límites del archivo, la cola fuera de SMS, la recepción de fragmentos por distintas rutas, los acuses, el borrado y el archivo de fotos completas.

Para compartir, abrir **Recuerdos → Ir al chat para sincronizar**, conectar por Bluetooth o Wi-Fi Direct y pulsar **Sincronizar** en el emisor. Tras la recepción, sincronizar desde el otro móvil para devolver los acuses. La prueba en dispositivos reales sigue pendiente.
