# Plan — Optimización medida de la sincronización

## Diseño

Comparar deltas, lotes, compresión, deduplicación y ventanas. Adoptar reconciliación avanzada solo si mejora los resultados medidos.

## Constitución

Reutilizar el dominio y los transportes existentes. Ejercitar datos sintéticos sin telemetría ni dependencia de Internet para el intercambio. Comprobar el aislamiento del vínculo y registrar aparte las pruebas que dependan del hardware.
