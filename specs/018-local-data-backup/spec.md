# Spec 018 — Exportación y copia de seguridad local

En **Ajustes → Datos y copias** se puede exportar un JSON legible, guardar una copia local cifrada con contraseña y recuperar sus datos desde el selector de archivos de Android.

- Se incluyen los historiales archivados y una instantánea del vínculo activo, con conversaciones, reacciones, citas, recuerdos completos, diario y metas.
- La exportación JSON informa antes de guardar que el archivo es legible. La copia cifrada requiere al menos 12 caracteres y su contraseña se solicita al restaurar.
- La restauración incorpora relaciones al historial de solo lectura y conserva el vínculo activo y los archivos existentes. Si una relación ya está presente, se omite. Una instantánea de un vínculo activo muestra la fecha de captura.
- Las exportaciones excluyen claves privadas y de sesión, contadores, invitaciones, credenciales de revocación y colas de envío. La copia no reanuda comunicaciones ni reemplaza la identidad del móvil.
- La operación es local. Los archivos admiten hasta 16 MiB. Si la copia es incompatible, está dañada, o se introduce otra contraseña, el historial permanece intacto.
