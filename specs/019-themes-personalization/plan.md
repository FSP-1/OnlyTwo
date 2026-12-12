# Plan — Spec 019

1. Guardar de forma local tres preferencias independientes, estilo, color base y modo. Construir los temas claro y oscuro a partir del mismo color.
2. Integrar marcos de [nes_ui](https://pub.dev/packages/nes_ui), licencia MIT, y empaquetar [Press Start 2P](https://github.com/google/fonts/tree/main/ofl/pressstart2p) con su licencia OFL. Usar sombreado de Flutter para Soft UI porque neumorphic_ui 1.0.1 no compila con Flutter 3.50.2 por AppBarThemeData y TextTheme.bodyText2.
3. Aplicar los temas a los componentes existentes, incorporar el icono entregado y actualizar la hoja de ruta de la fase 4.
4. Verificar los tres estilos en claro y oscuro, la persistencia, la navegación y la compilación Android.
