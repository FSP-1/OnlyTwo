# Spec 021 — Security Hardening

- Android marca como sensibles los códigos de vinculación y los avisos copiados con los botones de OnlyTwo. Se pueden pegar de la forma habitual.
- La versión de producción protege la ventana contra capturas y vistas previas del sistema. El APK de depuración permite capturas para las pruebas.
- Android excluye los datos privados de OnlyTwo de las copias automáticas y de la migración del sistema, y bloquea el tráfico HTTP en claro en las API que respetan esa política. La copia local explícita de la Spec 018 y los transportes locales conservan sus flujos.
- Se rechazan códigos pegados demasiado largos y tramas cifradas con tamaños incompatibles antes de procesar su contenido.
- El lanzador Android usa la nueva imagen proporcionada en assets.
