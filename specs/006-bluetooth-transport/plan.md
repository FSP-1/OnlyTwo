# Plan — Transporte Bluetooth

Android utiliza RFCOMM seguro con un UUID de servicio fijo, sobre dispositivos ya emparejados. Desde Android 12 se solicita BLUETOOTH_CONNECT. Se conservan los permisos equivalentes para Android anteriores. La interfaz abre Ajustes del sistema para encender Bluetooth y emparejar. OnlyTwo no solicita acceso a la ubicación ni inicia búsquedas.

El puente Kotlin usa una longitud big-endian de 16 bits, una trama ASCII acotada y un acuse de recepción a nivel de socket. El receptor procesa la trama en Flutter. Las operaciones de conexión, lectura y escritura se ejecutan fuera del hilo de interfaz y los sockets se cierran al detener la recepción o abandonar la pantalla.

Se reutiliza el formato autenticado de la Spec 005 con prefijo OT6:, un contexto HKDF distinto y contadores independientes. Las claves direccionales se derivan de la relación activa. El máximo de 512 bytes produce una trama de hasta 751 bytes. El acuse del socket no modifica el estado criptográfico y no afirma que el mensaje se haya autenticado.

## Control de la constitución

- I–III. Sin Internet, servidor, ubicación ni descubrimiento. El perfil y el historial de relaciones no almacenan la dirección Bluetooth ni el texto de prueba.
- IV–V. Recepción y envío explícitos, relación activa y validación de AEAD y repetición. Bluetooth y SMS usan contextos criptográficos distintos.
- VI–VIII. Flutter encapsula el protocolo y el estado. Kotlin gestiona los sockets. Las pruebas ejercitan ambos lados del cifrado y el canal de plataforma.
- IX–X. Estado privado asociado a la relación, una columna con margen de 16 dp, separaciones de 8 a 16 dp y estados visibles.
- XI–XII. Se ejecutan las pruebas y el análisis y se compila Android. La radio se verifica por separado en teléfonos con Bluetooth clásico.

[Conexiones RFCOMM en Android](https://developer.android.com/develop/connectivity/bluetooth/connect-bluetooth-devices) · [Permisos Bluetooth](https://developer.android.com/develop/connectivity/bluetooth/bt-permissions)
