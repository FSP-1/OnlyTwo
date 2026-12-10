# Spec 002 — Identidad local y perfil

Cada instalación genera sin conexión un UUID v4 y dos pares de claves independientes, Ed25519 para firma y X25519 para acuerdo de claves. La identidad se crea al abrir OnlyTwo por primera vez y queda disponible al reiniciar el proceso.

## Criterios de aceptación

- Dos instalaciones nuevas generan identificadores y claves públicas diferentes. El identificador y ambas claves públicas son estables al reabrir la aplicación.
- El usuario puede elegir un nombre de perfil de hasta 40 caracteres y cambiarlo sin modificar su identidad. El perfil se guarda en el dispositivo y puede quedar sin nombre.
- El almacenamiento seguro de Android protege las semillas privadas y el perfil. La interfaz puede mostrar el identificador de instalación, pero no recibe el material privado.
- Un error al leer o escribir se comunica al usuario. Un registro ilegible no se sustituye automáticamente por otra identidad.
- El modo de depuración conserva el acceso a la prueba SMS. Su aceptación física sigue pendiente.
