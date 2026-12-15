# Plan — Advanced Synchronization

1. Reutilizar el flujo por turnos y el sobre autenticado con su contador persistente.
2. Centralizar la comparación de operaciones de pareja completas y utilizarla en cambios compartidos y fragmentos.
3. Separar las escrituras de control de las notificaciones de dominio. Conservar la cola y la lógica de confirmación por ID.
4. Verificar reenvío, reapertura del repositorio y confirmaciones tardías mediante pruebas dirigidas.
