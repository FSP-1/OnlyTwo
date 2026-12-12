# Plan — Spec 018

1. Reutilizar el formato de relaciones archivadas para producir una instantánea sin credenciales. Validar todas las entradas antes de agregarlas al historial en una sola escritura.
2. Cifrar la copia con AES-256-GCM y una clave derivada con PBKDF2-HMAC-SHA-256, 600 000 iteraciones y una sal aleatoria. Ejecutar el cifrado fuera del hilo de interfaz. [OWASP ASVS](https://github.com/OWASP/ASVS/blob/master/5.0/en/0x92-Appendix-C_Cryptography.md)
3. Añadir la pantalla de Ajustes y usar el selector local de documentos de Android para guardar y abrir archivos. [Android Storage Access Framework](https://developer.android.com/training/data-storage/shared/documents-files)
4. Probar cifrado, manipulación del archivo, fusión sin duplicados, exclusión de secretos y el flujo de Ajustes con un selector simulado. Mantener pendientes las pruebas de SMS, Bluetooth y Wi-Fi Direct en móviles reales.
