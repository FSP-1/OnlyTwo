# Spec 099 — Quality of life

- Elegir SMS, Bluetooth o Wi-Fi Direct desde Chat mantiene el transporte y su configuración al navegar por OnlyTwo. La barra de conexión muestra el transporte, su disponibilidad y la actividad autenticada más reciente de la pareja. Desconectar libera el transporte sin desvincular.
- El editor cuenta caracteres visibles, incluidos acentos y emojis compuestos. El sobre cifrado conserva su capacidad física. Si una combinación de caracteres no cabe por el transporte elegido, el editor pide acortar el texto.
- El botón y la reacción aparecen dentro de la esquina inferior derecha de la burbuja, junto a la hora.
- Un transporte listo reintenta trabajo pendiente cada 10 segundos mientras la app está activa. Cuando la cola elegible está vacía, el transporte no está listo o el usuario se desconecta, se detienen los reintentos. La llegada de datos se refleja sin pulsar Sincronizar.
- SMS no vuelve a enviar automáticamente un mensaje aceptado por Android mientras espera el acuse. Cada SMS puede tener coste. La selección se mantiene mientras la app sigue abierta.
