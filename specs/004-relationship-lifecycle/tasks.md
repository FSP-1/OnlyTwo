# Tareas — Desvinculación y ciclo de vida

- [x] Definir el ciclo de vida y los criterios de aceptación.
- [x] Verificar mediante pruebas la desvinculación, el rechazo de avisos y la nueva vinculación.
- [x] Implementar el registro de historial, el aviso firmado y la interfaz.
- [x] Ejecutar el análisis, las pruebas y compilar Android.

## Verificación

Flutter completó el análisis sin incidencias y las 14 pruebas pasaron. Las pruebas verificaron la eliminación de la clave del registro, la migración de vínculos de la Spec 003, el rechazo de avisos alterados y antiguos, y la separación de un vínculo nuevo. La prueba de interfaz confirmó que cancelar conserva el vínculo y que confirmar permite copiar desde el historial un aviso que cierra la relación en la otra instalación de prueba. La APK de depuración se compiló correctamente.
