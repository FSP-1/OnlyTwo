import 'package:material_ui/material_ui.dart';

import '../../core/l10n/onlytwo_localization.dart';

enum HelpTopic {
  home(
    'Inicio',
    Icons.home_outlined,
    'El corazón de Nuestro espacio resume vuestro vínculo. En Cómo estamos puedes cambiar tu estado. Las tarjetas abren las funciones compartidas.',
  ),
  chat(
    'Chat privado',
    Icons.chat_bubble_outline,
    'Escribe un mensaje y elige Bluetooth, Wi-Fi Direct o SMS si está disponible. Con el transporte listo, la app intercambia los cambios pendientes. Desconectar cierra el transporte y conserva el vínculo.',
  ),
  calendar(
    'Calendario compartido',
    Icons.calendar_today_outlined,
    'Toca un día para consultar sus citas. Añadir cita guarda un plan para ambos. Las opciones de cada cita permiten editarla o eliminarla.',
  ),
  album(
    'Recuerdos',
    Icons.photo_library_outlined,
    'Añadir foto abre el selector del móvil. Las copias reducidas se comparten por Bluetooth o Wi-Fi Direct. Puedes quitar tus propias fotos.',
  ),
  journal(
    'Diario de pareja',
    Icons.menu_book_outlined,
    'Nueva entrada guarda un texto para compartir. El menú de una entrada propia permite editarla o borrarla. Se comparte por Bluetooth o Wi-Fi Direct.',
  ),
  goals(
    'Metas compartidas',
    Icons.flag_outlined,
    'Nueva meta añade un deseo. La casilla lo marca como completado, y el menú permite editarlo o borrarlo. Se comparte por Bluetooth o Wi-Fi Direct.',
  ),
  timeline(
    'Línea del tiempo',
    Icons.timeline,
    'Consulta la vinculación, las citas, los recuerdos y las fechas del diario ordenados por día.',
  ),
  pairing(
    'Vincular dispositivos',
    Icons.link,
    'Vincula exactamente dos móviles y conserva el control del vínculo desde Nosotros.',
  ),
  archives(
    'Relaciones archivadas',
    Icons.archive_outlined,
    'Consulta el contenido de un vínculo anterior en modo de solo lectura. Si lo cerraste desde este móvil, puedes copiar su aviso de desvinculación.',
  ),
  settings(
    'Ajustes',
    Icons.settings_outlined,
    'Edita tu foto, nombre y fecha de nacimiento. Desde aquí también puedes cambiar la apariencia y abrir Datos y copias.',
  ),
  appearance(
    'Apariencia',
    Icons.palette_outlined,
    'Combina un estilo, una paleta y el modo claro, oscuro o del sistema. Los cambios se guardan en este móvil.',
  ),
  backup(
    'Datos y copias',
    Icons.folder_outlined,
    'Exporta tus datos en JSON o guarda una copia cifrada con contraseña. Restaurar añade el contenido al historial de solo lectura.',
  );

  const HelpTopic(this.title, this.icon, this.description);
  final String title;
  final IconData icon;
  final String description;
}

class HelpButton extends StatelessWidget {
  const HelpButton(this.topic, {super.key, this.readOnly = false});
  final HelpTopic topic;
  final bool readOnly;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tr(context, 'Ayuda'),
    icon: const Icon(Icons.info_outline),
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppHelpScreen(topic: topic, readOnly: readOnly),
      ),
    ),
  );
}

class AppHelpScreen extends StatelessWidget {
  const AppHelpScreen({super.key, this.topic, this.readOnly = false});
  final HelpTopic? topic;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final current = topic;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          current == null
              ? tr(context, 'Ayuda de OnlyTwo')
              : tr(context, 'Ayuda · {tema}', {
                  'tema': tr(context, current.title),
                }),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (current == null) ...[
            const CopyText(
              'OnlyTwo es un espacio privado para dos personas. El vínculo y los datos se guardan en el móvil.',
            ),
            const SizedBox(height: 12),
            for (final section in HelpTopic.values)
              ListTile(
                leading: Icon(section.icon),
                title: CopyText(section.title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AppHelpScreen(topic: section),
                  ),
                ),
              ),
          ] else ...[
            Icon(current.icon, size: 36),
            const SizedBox(height: 12),
            Text(
              readOnly
                  ? tr(
                      context,
                      'Consulta el contenido de esta relación en modo de solo lectura.',
                    )
                  : tr(context, current.description),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AppHelpScreen()),
              ),
              child: const CopyText('Ver todas las guías'),
            ),
            if (current == HelpTopic.pairing) const PairingGuide(),
            if (current == HelpTopic.chat && !readOnly) ...[
              const SizedBox(height: 12),
              const CopyText(
                'El icono de reacción abre las respuestas rápidas. La hora y el estado de entrega aparecen al pie de cada mensaje.',
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class PairingGuide extends StatelessWidget {
  const PairingGuide({super.key});

  static const _steps = [
    (
      'Crea una invitación',
      'En el primer móvil, abre Nosotros y pulsa Crear invitación. Copia el código y entrégalo a tu pareja por un medio de confianza.',
    ),
    (
      'Intercambiad la respuesta',
      'En el segundo móvil, pega la invitación y ábrela. Copia la respuesta y pégala en el primer móvil.',
    ),
    (
      'Comparad los códigos',
      'Comprobad los ocho grupos en persona o en una llamada de confianza. Aceptad en ambos móviles si todos coinciden.',
    ),
    (
      'Intercambiad las confirmaciones',
      'Cada persona copia su confirmación y abre la de su pareja. El vínculo está listo cuando los dos móviles muestran Vínculo activo.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (index, (title, description)) in _steps.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(child: Text('${index + 1}')),
          title: CopyText(title),
          subtitle: CopyText(description),
        ),
    ],
  );
}
