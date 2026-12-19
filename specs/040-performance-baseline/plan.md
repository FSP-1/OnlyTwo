# Plan — Línea base y benchmarks

## Diseño

Ejecutar calentamiento y repeticiones por escenario, conservar una referencia por plataforma y ajustar los objetivos con los resultados.

## Constitución

Reutilizar el dominio y los transportes existentes. Ejercitar datos sintéticos sin telemetría ni dependencia de Internet para el intercambio. Comprobar el aislamiento del vínculo y registrar aparte las pruebas que dependan del hardware.

## Protocolo de medición

El benchmark reutiliza el generador y el simulador de la Spec 039. Mide una ronda bidireccional de Wi-Fi Direct simulada con 13 o 100 mensajes nuevos. Cada repetición empieza con dos repositorios recién vinculados y las colas preparadas. El cronómetro empieza al solicitar la sincronización en ambos extremos y termina al agotarse el enlace simulado. Incluye procesamiento de tramas, aplicación y acuses con almacenamiento simulado. El emparejamiento, el encolado inicial y la validación posterior quedan fuera del intervalo.

Se ejecutan dos rondas de calentamiento y veinte medidas por volumen. P50, P95 y P99 se calculan por rango más próximo. Con veinte muestras, P99 es el máximo observado. El caudal resulta de dividir los mensajes confirmados o los bytes UTF-8 de todas las tramas por el tiempo acumulado. El RSS del proceso de pruebas se captura al final de cada ronda.

Para reproducirlo, ejecuta desde la raíz en PowerShell:

    $rev = git rev-parse --short HEAD
    $flutter = (flutter --version --machine | ConvertFrom-Json).frameworkVersion
    $cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name.Trim()
    flutter test --no-pub "--dart-define=ONLYTWO_BENCH_OUTPUT=build/sync-baseline" "--dart-define=ONLYTWO_BENCH_REVISION=$rev" "--dart-define=ONLYTWO_BENCH_CPU=$cpu" "--dart-define=ONLYTWO_BENCH_FLUTTER=$flutter" test/sync_baseline_test.dart

La prueba verifica la convergencia y los acuses al finalizar cada ronda. Los tiempos se registran como referencia descriptiva. Para comparar cambios, repetir en el mismo equipo con versiones, semillas y cargas equivalentes. El caudal de radio, el almacenamiento seguro real y el consumo de batería requieren una campaña separada en Android físico.

## Referencia obtenida

Consulta el [resumen CSV](results/baseline.csv) y las [muestras JSON](results/baseline.json). La primera medición registra Windows, Ryzen 5 2600 y Flutter 3.50.2 sobre el commit de la Spec 039. La comparación posterior debe conservar la convergencia y todos los acuses. Los objetivos de rendimiento en Android quedan sujetos a una primera medición física con almacenamiento y radios reales.
