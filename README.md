# OnlyTwo

OnlyTwo es un espacio privado para dos personas en Android. Funciona sin cuentas en la nube ni servidores propios. La pareja puede intercambiar mensajes cifrados y compartir estados, citas, recuerdos, entradas y metas.

## Cómo funciona

1. Cada persona crea su perfil local con nombre, fecha de nacimiento y una foto opcional. El tutorial muestra cómo vincular los móviles.
2. En **Nosotros**, una persona crea la invitación y la otra la pega en su móvil. Intercambian una respuesta, comparan el código por un canal de confianza y se envían las confirmaciones.
3. Tras vincularse, pueden elegir Bluetooth o Wi-Fi Direct para intercambiar cambios. La compilación de depuración también permite probar SMS cifrados. Los cambios pendientes se conservan localmente hasta que puedan enviarse.
4. Mientras haya cambios pendientes y una sesión apta, la actividad en la app habilita intentos automáticos cada 3 segundos. Tras 10 segundos de inactividad se detienen.
5. En **Ajustes** se pueden editar el perfil, el idioma y la apariencia o crear una copia de seguridad local cifrada. Al desvincularse, el historial disponible queda archivado en el dispositivo.

## Stack

| Capa | Implementación |
| --- | --- |
| App | Flutter y Dart, interfaz Material, tema retro con `nes_ui` |
| Android | Kotlin y canales de plataforma de Flutter para SMS, Bluetooth y Wi-Fi Direct |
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
    Features --> Queue["Cambios guardados en la cola local"]
    Queue --> Transport["Transporte elegido disponible"]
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

Con Flutter, el SDK de Android y JDK 17 configurados:

```powershell
flutter pub get
flutter run
flutter build apk --debug
```

El APK para pruebas internas se genera en `build/app/outputs/flutter-apk/app-debug.apk`. La referencia de código de la entrega es el tag anotado `v1.0`, que corresponde a la versión de app `1.0.0+1`. Usa `git show v1.0` para consultar la descripción de la entrega.

Siguen pendientes las pruebas de SMS, Bluetooth y Wi-Fi Direct en ambos sentidos con dos móviles Android reales.

[Spec 022](specs/022-release-distribution/spec.md) · [Plan](specs/022-release-distribution/plan.md) · [Tareas](specs/022-release-distribution/tasks.md)
