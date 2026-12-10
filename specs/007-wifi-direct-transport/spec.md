# Spec 007 — Transporte Wi-Fi Direct

Dos móviles Android con un vínculo activo pueden intercambiar mensajes de prueba a través de un grupo Wi-Fi Direct, sin router ni acceso a Internet. Un móvil crea el grupo y el otro lo busca y se une. La misma conexión local permite enviar en ambos sentidos.

## Criterios de aceptación

- La aplicación solicita el permiso de Android cuando el usuario inicia la configuración. Puede crear un grupo o descubrir y elegir un dispositivo cercano. La pantalla distingue entre un grupo iniciado y una conexión de datos lista.
- Se aceptan de 1 a 1024 bytes UTF-8. Solo una instalación con la clave correcta de la relación puede mostrar el texto.
- Los sobres de Wi-Fi Direct tienen claves direccionales y contadores independientes de SMS y Bluetooth. Se rechazan tramas alteradas, reflejadas, repetidas o de otra relación.
- Desconectar, cerrar la pantalla o pasar la aplicación al fondo cierra el socket y solicita a Android retirar el grupo que OnlyTwo estaba gestionando.
- No se guarda el texto ni se crea una cola. La confirmación de escritura local se distingue del texto autenticado en el otro móvil.
- Las pruebas físicas en ambos sentidos de SMS y Bluetooth siguen pendientes. La prueba física de Wi-Fi Direct lleva su propio registro.
