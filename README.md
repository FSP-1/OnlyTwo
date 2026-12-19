# OnlyTwo

OnlyTwo es un espacio privado para dos personas en Android. Funciona sin cuentas en la nube ni servidores propios. Los móviles se vinculan directamente y conservan sus datos en el dispositivo.

Versión en desarrollo **1.2.0+3**. La [guía de la fase 3](specs/phase-3.md) detalla las specs de optimización y pruebas. La entrega anterior corresponde al tag **v1.1** y a la versión **1.1.0+2**. La [guía de la fase 2](specs/phase-2.md) recoge los incrementos de la 1.1 y el orden de las siguientes funcionalidades.

## Cómo funciona

1. Cada persona crea su perfil local con nombre, fecha de nacimiento y una foto opcional. El tutorial explica cómo vincular los móviles.
2. En **Nosotros**, una persona crea la invitación y la otra la pega en su móvil. Intercambian una respuesta, comparan el código por un canal de confianza y se envían las confirmaciones. La fecha de inicio de la relación se edita por separado y figura como aniversario en el calendario.
3. En **Chat**, la pareja elige Bluetooth o Wi-Fi Direct. Los cambios se guardan en la cola y ambos móviles los intercambian por turnos. El móvil que creó la invitación envía su lote primero. Los cambios pendientes se pueden reintentar tras una desconexión.
4. Mientras haya cambios pendientes y una sesión apta, la actividad en la app habilita intentos automáticos cada 3 segundos. Tras 10 segundos de inactividad se detienen.
5. En **Ajustes** se pueden editar el perfil, el idioma y la apariencia o crear una copia local cifrada. Al desvincularse, el historial disponible queda archivado en el dispositivo.

La compilación de depuración también permite probar SMS cifrados. Un mensaje o un acuse puede tener coste. Las fotos y los álbumes compartidos se intercambian por Bluetooth o Wi-Fi Direct. Para usar los nuevos formatos compartidos de la 1.1, ambos móviles deben estar actualizados.

## Sincronización entre móviles

Por Bluetooth y Wi-Fi Direct, OnlyTwo intercambia los cambios por turnos. El móvil que creó la invitación envía primero. Cada vínculo conserva su propio punto de control local.

| Modo | Qué hace |
| --- | --- |
| Carga inicial | Intercambia los mensajes y cambios compartidos pendientes en ambos móviles. |
| Incremental | Envía solo los cambios y acuses pendientes. Las nuevas escrituras durante un turno quedan en cola para la próxima ronda. |
| Recuperación | Tras un corte o reinicio, reintenta los cambios que siguen sin acuse. Si ya se habían recibido, se confirma su recepción sin duplicarlos. |

## Qué puedes hacer

| Sección | Funciones disponibles |
| --- | --- |
| Inicio | Consultar los estados de ambos, guardar una nota de estado y enviar gestos como un abrazo. |
| Preguntas y actividades | Abrir la pregunta del día u otra propuesta sin conexión. Escribir la respuesta en el diario o llevar una actividad a Metas. |
| Diario | Leer entradas por mes y autor, editar el título y la fecha y enlazar una foto de Recuerdos. Las respuestas privadas se quedan en el móvil, incluso al archivar el vínculo, y se excluyen de la sincronización, de la línea del tiempo y de las exportaciones. |
| Calendario | Consultar las vistas Mes, Semana, Día y Agenda, compartir citas y configurar recordatorios locales en Android. |
| Metas | Separar metas y deseos, ver el progreso y añadir categoría, prioridad o fecha límite. |
| Recuerdos | Importar varias fotos desde el móvil, compartir álbumes y abrir las fotos en un visor ampliable. Los favoritos se guardan en cada móvil. |
| Línea del tiempo | Recorrer los hitos y los recuerdos de la relación en vista vertical u horizontal, con filtros. |
| Exportación PDF | En **Ajustes → Copia de seguridad**, elige una relación activa o archivada y guarda su historial compartido en un PDF local. El archivo se guarda sin cifrar y excluye las entradas privadas y los mensajes en cola. |

## Stack

| Capa | Implementación |
| --- | --- |
| App | Flutter y Dart, interfaz Material y estilos Predeterminado, Retro con `nes_ui` y Soft UI |
| Android | Kotlin y canales de plataforma para SMS, Bluetooth, Wi-Fi Direct, el selector de fotos y los recordatorios locales |
| Datos | Almacenamiento local protegido mediante `flutter_secure_storage` |
| Vinculación y cifrado | Ed25519 para firmas, X25519 y HKDF-SHA-256 para derivar claves, AES-256-GCM para cifrar |
| Copias de seguridad | Archivo local cifrado, con una clave derivada de la contraseña mediante PBKDF2-HMAC-SHA-256 |
| Idiomas | Español e inglés, con fechas formateadas según el idioma de la app |

## Flujo general

```mermaid
flowchart TD
    Start["Primera apertura"] --> Profile["Perfil local y tutorial"]
    Profile --> Link["Vinculación mutua verificada"]
    Link --> Features["Chat y funciones compartidas"]
    Features --> Queue["Cambios compartidos en la cola local"]
    Features --> Private["Respuestas privadas en este móvil"]
    Queue --> Transport["Bluetooth, Wi-Fi Direct o SMS según el contenido"]
    Transport <-->|Intercambio cifrado y acuses| Partner["Móvil de la pareja"]
    Link --> Close["Desvinculación"]
    Close --> Archive["Historial local archivado"]
    Features --> Backup["Copia de seguridad local cifrada"]
```

## Secuencia de vinculación

```mermaid
sequenceDiagram
    autonumber
    participant A as Móvil A (invita)
    participant B as Móvil B (responde)
    A->>A: Crear invitación firmada válida durante 15 minutos
    A-->>B: Compartir la invitación para que B la pegue
    B->>B: Verificar invitación y crear respuesta firmada
    B-->>A: Compartir la respuesta para que A la pegue
    A->>A: Verificar la respuesta y su correspondencia con la invitación
    Note over A,B: Los dos comparan los ocho grupos del código por un canal de confianza
    alt Coincidencia y aprobación en ambos móviles
        A->>A: Aprobar y generar confirmación firmada
        B->>B: Aprobar y generar confirmación firmada
        A-->>B: Compartir confirmación de A
        B-->>A: Compartir confirmación de B
        A->>A: Verificar confirmación de B y activar vínculo local
        B->>B: Verificar confirmación de A y activar vínculo local
    else Discrepancia o caducidad
        Note over A,B: Cancelar el intento o iniciar una nueva invitación
    end
```

## Ejecutar y compilar en Android

Necesitas Flutter, el SDK de Android y JDK 17. Los siguientes comandos instalan las dependencias, ejecutan la app y generan el APK de depuración.

```powershell
flutter pub get
flutter run
flutter build apk --debug
```

El APK para pruebas internas se genera en `build/app/outputs/flutter-apk/app-debug.apk`. El tag anotado `v1.1` incluye el inicio avanzado, las estadísticas de pareja y la exportación del historial compartido en PDF. Consulta la nota de la versión con `git show v1.1`.

Siguen pendientes las pruebas de SMS, Bluetooth y Wi-Fi Direct en ambos sentidos con dos Android reales, así como la entrega de recordatorios tras reiniciar un móvil.

## Documentación

- [Hoja de ruta](specs/roadmap.md) y [guía de la fase 2](specs/phase-2.md).
- [Spec 033 · Preguntas y actividades](specs/033-couple-questions-activities/spec.md), [plan](specs/033-couple-questions-activities/plan.md) y [tareas](specs/033-couple-questions-activities/tasks.md).
- [Spec 022 · Release & Distribution](specs/022-release-distribution/spec.md), [plan](specs/022-release-distribution/plan.md) y [tareas](specs/022-release-distribution/tasks.md).
- [Spec 038 · Exportación del historial compartido en PDF](specs/038-shared-history-pdf/spec.md), [plan](specs/038-shared-history-pdf/plan.md) y [tareas](specs/038-shared-history-pdf/tasks.md).
- [Spec 042 · Motor de sincronización](specs/042-sync-engine/spec.md), [plan](specs/042-sync-engine/plan.md) y [tareas](specs/042-sync-engine/tasks.md).
