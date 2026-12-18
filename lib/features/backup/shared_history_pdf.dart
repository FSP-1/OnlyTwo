import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../chat/chat_message.dart';
import '../pairing/pairing_repository.dart';
import '../timeline/relationship_milestone.dart';

class SharedHistoryPdf {
  static Future<Uint8List> build(
    ArchivedRelationship history, {
    required String Function(String) translate,
    required String Function(DateTime) formatDate,
  }) async {
    final fontData = await rootBundle.load(
      'assets/fonts/Roboto-PDF-Regular.ttf',
    );
    final font = pw.Font.ttf(fontData);
    final glyphs = TtfParser(fontData).charToGlyphIndexMap;
    String renderable(String value) =>
        value.replaceAll('\r\n', '\n').replaceAll('\r', '\n').runes.map((rune) {
          if (rune == 9) return '    ';
          if (rune == 10 || glyphs[rune] != null && glyphs[rune] != 0) {
            return String.fromCharCode(rune);
          }
          return '[U+${rune.toRadixString(16).toUpperCase()}]';
        }).join();

    const accent = PdfColor(0.35, 0.19, 0.32);
    const muted = PdfColor(0.34, 0.31, 0.35);
    final small = pw.TextStyle(fontSize: 9, color: muted);
    final heading = pw.TextStyle(fontSize: 16, color: accent);
    final title = translate('Historial compartido');
    final state = history.capturedWhileActive
        ? translate('Relación activa')
        : translate('Relación archivada');
    final journal = history.journal.where((entry) => !entry.localOnly);
    final messages = history.messages.where(
      (message) =>
          message.incoming || message.state == ChatMessageState.delivered,
    );

    pw.Widget section(String label) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 18, bottom: 7),
      child: pw.Text(translate(label), style: heading),
    );

    List<pw.Widget> textEntry(String label, String? content) => [
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 6, bottom: 2),
        child: pw.Text(renderable(label), style: small),
      ),
      if (content != null) pw.Text(renderable(content)),
      pw.SizedBox(height: 4),
    ];

    String milestoneLabel(MilestoneKind kind) => translate(switch (kind) {
      MilestoneKind.linked => 'Inicio del vínculo',
      MilestoneKind.unlinked => 'Cierre del vínculo',
      MilestoneKind.anniversary => 'Aniversario',
      MilestoneKind.calendar => 'Cita del calendario',
      MilestoneKind.photo => 'Recuerdo del álbum',
      MilestoneKind.journal => 'Entrada del diario',
      MilestoneKind.goal => 'Meta con fecha límite',
    });

    final document = pw.Document(title: title, creator: 'OnlyTwo');
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(42, 34, 42, 34),
        theme: pw.ThemeData.withFont(base: font),
        header: (_) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 9),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: accent, width: 0.7)),
          ),
          child: pw.Text(
            'ONLYTWO',
            style: pw.TextStyle(color: accent, fontSize: 11, letterSpacing: 2),
          ),
        ),
        footer: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(title, style: small),
              pw.Text(
                '${context.pageNumber} / ${context.pagesCount}',
                style: small,
              ),
            ],
          ),
        ),
        build: (_) => [
          pw.SizedBox(height: 24),
          pw.Text(title, style: pw.TextStyle(fontSize: 29, color: accent)),
          pw.Text(state, style: small),
          if (history.timeline.isNotEmpty) ...[
            section('Línea del tiempo'),
            for (final item in history.timeline.reversed)
              ...textEntry(
                '${formatDate(item.day)} - ${milestoneLabel(item.kind)}',
                item.title,
              ),
          ],
          if (history.goals.isNotEmpty) ...[
            section('Metas y deseos'),
            for (final goal in history.goals)
              ...textEntry(
                '${translate(goal.details.planning.wish ? 'Deseo' : 'Meta')} - ${translate(goal.details.completed ? 'Completada' : 'Pendiente')}',
                goal.details.title,
              ),
          ],
          if (history.photos.isNotEmpty) ...[
            section('Recuerdos'),
            for (final photo in history.photos) ...[
              ...textEntry(
                formatDate(photo.createdAt.toLocal()),
                photo.caption.isEmpty ? null : photo.caption,
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 8),
                child: pw.Image(
                  pw.MemoryImage(photo.image),
                  height: 112,
                  width: 156,
                  fit: pw.BoxFit.contain,
                ),
              ),
            ],
          ],
          if (journal.isNotEmpty) ...[
            section('Diario compartido'),
            for (final entry in journal) ...[
              ...textEntry(
                '${formatDate(entry.note.entryDate)} - ${translate(entry.incoming ? 'Tu pareja' : 'Tú')}',
                entry.note.details.title.isEmpty
                    ? null
                    : entry.note.details.title,
              ),
              pw.Text(renderable(entry.note.text)),
            ],
          ],
          if (messages.isNotEmpty) ...[
            section('Chat privado'),
            for (final message in messages)
              ...textEntry(
                '${formatDate(message.localTime.toLocal())} - ${translate(message.incoming ? 'Tu pareja' : 'Tú')}',
                message.text,
              ),
          ],
        ],
      ),
    );
    return document.save();
  }
}
