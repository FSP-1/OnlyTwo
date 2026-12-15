# Plan — Local Notifications & Reminders

1. Añadir la acción a las citas existentes usando su identificador y fecha civil.
2. Programar alarmas inexactas en Android mediante un canal de plataforma. Solicitar el permiso desde la acción explícita del usuario.
3. Guardar identificador, día y hora en el almacenamiento privado de Android. Restaurar los avisos futuros al reiniciar.
4. Conciliar las alarmas con las citas del vínculo al iniciar y al recibir cambios. Verificar permisos, navegación de datos y cancelación.
5. Separar el canal y el observador reutilizable del adaptador de calendario. Conciliar por ámbito para aislar futuros orígenes y conservar los avisos ya registrados.
