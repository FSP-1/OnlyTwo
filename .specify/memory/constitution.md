<!--
Informe de sincronización de Spec Kit
Versión: plantilla inicial → 1.0.0
Principios incorporados: I–XII
Plantillas: plan-template.md actualizado con controles de constitución.
Las plantillas de especificación y tareas conservan sus secciones de aceptación y pruebas.
-->

# Constitución de OnlyTwo

## Principios

### I. Privacidad desde el diseño

Los datos personales y el contenido compartido DEBEN permanecer en los dispositivos autorizados. Cada especificación DEBE justificar los datos y permisos que utiliza. La telemetría estará desactivada por defecto. Los registros y diagnósticos DEBEN excluir contenido privado, claves y otros secretos.

### II. Funcionamiento sin Internet

Las funciones esenciales locales DEBEN seguir disponibles sin acceso a Internet. Cada especificación que use un transporte DEBE definir el comportamiento ante su indisponibilidad y cómo se informa del estado al usuario.

### III. Arquitectura descentralizada

OnlyTwo DEBE funcionar sin cuentas en la nube ni servidores centrales de aplicación. Las funcionalidades compartidas DEBEN usar una interfaz de transporte común que permita sustituir el medio de comunicación sin cambiar su lógica de dominio.

### IV. Consentimiento explícito y revocable

Cada instalación PUEDE mantener como máximo un vínculo activo, que DEBE requerir la aceptación expresa de ambas personas. Cualquiera de ellas DEBE poder desvincularse unilateralmente. La revocación DEBE surtir efecto local de inmediato, incluso cuando el otro dispositivo esté incomunicado. Para volver a vincularse se requieren una nueva invitación y claves nuevas.

### V. Comunicación segura

El contenido privado DEBE transmitirse con cifrado autenticado de extremo a extremo y verificación mutua de la identidad criptográfica. El número de teléfono solo sirve como dirección de transporte. La implementación DEBE usar bibliotecas criptográficas consolidadas, proteger las claves mediante Android Keystore y almacenamiento seguro, y contemplar repetición de mensajes y revocación. Una prueba de transporte anterior al vínculo seguro solo PUEDE intercambiar datos sintéticos sin valor privado.

### VI. MVVM y separación de responsabilidades

El código Flutter DEBE organizarse por funcionalidad. La presentación seguirá MVVM y el dominio permanecerá separado de la persistencia, la interfaz y el transporte. Las integraciones nativas Android DEBEN mantenerse detrás de interfaces que permitan probar el comportamiento sin hardware.

### VII. Desarrollo guiado por pruebas

Antes de implementar un comportamiento, se DEBE expresar mediante una prueba que falle por la ausencia de ese comportamiento. Se automatizarán las pruebas repetibles. Cuando una aceptación dependa de hardware o de la red telefónica, la especificación DEBE definir una prueba reproducible en dispositivos reales.

### VIII. Desarrollo guiado por especificaciones

Toda funcionalidad DEBE partir de una especificación de Spec Kit con alcance y criterios de aceptación verificables, seguida por un plan y tareas antes de implementarla. El plan DEBE revisar esta constitución antes de la investigación y volver a hacerlo tras el diseño.

### IX. Control de los datos locales

Cada persona DEBE controlar sus datos locales. Los datos compartidos DEBEN asociarse a su relación y permanecer aislados de cualquier relación futura. El historial que se conserve tras una desvinculación DEBE quedar en solo lectura y sin comunicaciones. La base de datos que contenga información privada y las copias de seguridad locales DEBEN estar cifradas. Las claves privadas y de sesión se custodiarán fuera de la base de datos de la aplicación.

### X. Coherencia de la interfaz

Las especificaciones con interfaz DEBEN concretar los diseños de pantalla, rejillas y espaciados, así como los estados visibles y la navegación afectados. Los diseños de Inicio y Chat del plan sirven como referencia conceptual.

### XI. Controles de calidad

La CI DEBE ejecutar el análisis estático y las pruebas automatizadas aplicables. Todo cambio DEBE superar los controles correspondientes antes de integrarse. Cuando existan criterios que dependan de dispositivos reales, se DEBE registrar el resultado de esas pruebas.

### XII. Simplicidad

Cada cambio DEBE implementar el alcance justificado por la especificación. Se aplicarán SOLID, KISS y YAGNI. Las dependencias, abstracciones y carpetas se introducirán cuando tengan un uso concreto.

## Prioridad del MVP

Android es la plataforma inicial. Tras establecer la base del proyecto, se DEBE validar la comunicación entre dos móviles Android reales con Wi-Fi y datos móviles desactivados y cobertura telefónica disponible, antes de desarrollar las funcionalidades de pareja y su interfaz completa. La prueba de transporte es un paso previo. La aceptación del MVP exige verificar en esos dispositivos los criterios del plan para identidad, vínculo, cifrado, persistencia, revocación y aislamiento del historial.

## Gobernanza

Esta constitución rige las especificaciones, los planes y las revisiones de OnlyTwo. El control de constitución del plan DEBE identificar los principios aplicables y aportar evidencia o criterios de aceptación para cada uno. Si un diseño contradice un principio, se DEBE corregir el diseño o aprobar primero una enmienda.

El mantenimiento del proyecto DEBE aprobar las enmiendas mediante revisión en Git. Cada enmienda DEBE documentar su motivo, su impacto sobre las especificaciones vigentes y los cambios necesarios en las plantillas. La versión sigue SemVer. Se incrementará la versión mayor cuando se elimine o redefina de forma incompatible una obligación, la menor cuando se añada un principio o requisito compatible y la de parche para aclaraciones editoriales.

**Versión** 1.0.0 · **Ratificada** 2026-12-10 · **Última enmienda** 2026-12-10
