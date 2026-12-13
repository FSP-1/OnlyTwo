# Plan — Spec 099

1. Mantener el transporte seleccionado en la navegación principal y reutilizar las pantallas y canales existentes. Liberar la sesión explícitamente o al desvincular.
2. Señalar actividad de la pareja. Usar una ventana de 10 segundos reiniciada por la interacción o por datos que requieren intercambiar cambios. Programar envíos a intervalos de 3 segundos solo mientras el transporte esté listo y haya trabajo elegible. Las confirmaciones locales de los reintentos no prolongan la ventana.
3. Notificar a las vistas abiertas cuando el registro cambia y ocultar el acceso al chat mientras haya un transporte seleccionado.
4. Contar caracteres visibles en el editor, conservar las validaciones del sobre y colocar las reacciones en el pie de la burbuja.
5. Recuperar el emblema del Inicio y extender Retro a las burbujas, los indicadores y los accesos de funciones, respetando la paleta y el modo.
6. Reutilizar los fragmentos autenticados para el perfil compartido. Usar una única fecha de aniversario sincronizable y proyectar su repetición en Calendario. Añadir filtros y tarjetas horizontales a la cronología.
7. Verificar los casos nuevos con canales simulados. Las pruebas bidireccionales en Android real se mantienen pendientes.
