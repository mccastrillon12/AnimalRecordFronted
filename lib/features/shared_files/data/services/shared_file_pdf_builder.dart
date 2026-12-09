import 'dart:typed_data';

import 'package:animal_record/features/shared_files/domain/entities/shared_file_analysis_entity.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Builds the Animal Record summary page that precedes the original file.
class SharedFilePdfBuilder {
  static final _navy = PdfColor.fromHex('#203B66');
  static final _text = PdfColor.fromHex('#2E3949');
  static final _secondary = PdfColor.fromHex('#A8AFBD');
  static final _blue = PdfColor.fromHex('#67C1FF');
  static final _divider = PdfColor.fromHex('#E8E9EC');

  Future<Uint8List> build({
    required SharedFileAnalysisEntity analysis,
    Uint8List? logoBytes,
    Map<String, Uint8List> labelImages = const {},
  }) => buildMany(
    analyses: [analysis],
    logoBytes: logoBytes,
    labelImages: labelImages,
  );

  Future<Uint8List> buildMany({
    required List<SharedFileAnalysisEntity> analyses,
    Uint8List? logoBytes,
    Map<String, Uint8List> labelImages = const {},
  }) async {
    final document = pw.Document(
      title: analyses.length == 1
          ? analyses.single.documentType
          : 'Documentos Animal Record',
      author: 'Animal Record',
      subject: 'Resumen de paciente y tutor',
    );
    final theme = pw.ThemeData.withFont(
      base: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
    );
    final logo = logoBytes == null ? null : pw.MemoryImage(logoBytes);

    for (final analysis in analyses) {
      if (analysis.isDewormingCard) {
        document.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.fromLTRB(70, 68, 70, 54),
            theme: theme,
            maxPages: analysis.medications.length + 1,
            build: (_) => [
              _summary(analysis, logo),
              ..._dewormingSections(analysis.medications, labelImages),
            ],
          ),
        );
        continue;
      }
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(40, 42, 40, 42),
          theme: theme,
          build: (_) => _summary(analysis, logo),
        ),
      );
    }
    return document.save();
  }

  Iterable<pw.Widget> _dewormingSections(
    List<SharedFileMedicationAnalysisEntity> applications,
    Map<String, Uint8List> labelImages,
  ) sync* {
    final groups = <String, List<SharedFileMedicationAnalysisEntity>>{};
    for (final application in applications) {
      groups.putIfAbsent(application.name, () => []).add(application);
    }
    for (final group in groups.entries) {
      for (final (index, application) in group.value.indexed) {
        yield pw.Inseparable(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.SizedBox(height: 16),
              if (index == 0) ...[
                _partyHeading('Desparasitación', group.key),
                pw.SizedBox(height: 12),
              ] else ...[
                pw.Divider(height: 1, color: _divider),
                pw.SizedBox(height: 12),
              ],
              _dewormingApplication(
                application,
                labelImages[application.originalUrl],
              ),
            ],
          ),
        );
      }
    }
  }

  pw.Widget _summary(SharedFileAnalysisEntity analysis, pw.MemoryImage? logo) {
    final tutor = analysis.pdfTutor ?? analysis.tutor;
    final patient = analysis.pdfPatient ?? analysis.patient;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _header(analysis, logo),
        pw.SizedBox(height: 14),
        pw.Divider(color: _divider, height: 1),
        pw.SizedBox(height: 16),
        if (tutor.hasData || analysis.isDewormingCard) ...[
          _partyHeading(
            'Tutor',
            analysis.isDewormingCard ? _pdfValue(tutor.name) : tutor.name,
          ),
          pw.SizedBox(height: 10),
          _detailsGrid(
            [
              ('Identificación', tutor.identification),
              ('Número celular', tutor.phoneNumber),
              (
                analysis.isDewormingCard ? 'Correo electrónico' : 'Correo',
                tutor.email,
              ),
              for (final detail in tutor.additionalDetails)
                (detail.label, detail.value),
            ],
            columns: 2,
            showMissing: analysis.isDewormingCard,
          ),
          pw.SizedBox(height: 16),
        ],
        if (patient.hasData || analysis.isDewormingCard) ...[
          _partyHeading(
            'Paciente',
            analysis.isDewormingCard ? _pdfValue(patient.name) : patient.name,
          ),
          pw.SizedBox(height: 10),
          _detailsGrid(
            [
              ('AR ID', patient.recordId),
              ('Especie', patient.species),
              ('Sexo', patient.sex),
              ('Raza', patient.breed),
              ('Edad', patient.age),
              ('Peso', patient.weight),
              for (final detail in patient.additionalDetails)
                (detail.label, detail.value),
            ],
            columns: 3,
            showMissing: analysis.isDewormingCard,
          ),
        ],
        pw.SizedBox(height: 14),
        pw.Divider(color: _divider, height: 1),
      ],
    );
  }

  pw.Widget _dewormingApplication(
    SharedFileMedicationAnalysisEntity application,
    Uint8List? labelBytes,
  ) {
    final values = {
      for (final detail in application.details) detail.label: detail.value,
    };
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: _dewormingColumn(['Fecha', 'Tipo de producto'], values),
            ),
            pw.SizedBox(width: 14),
            pw.Expanded(child: _dewormingColumn(['Marca', 'Dosis'], values)),
            pw.SizedBox(width: 14),
            pw.Expanded(child: _dewormingColumn(['Fabricante'], values)),
            pw.SizedBox(width: 14),
            pw.SizedBox(
              width: 84,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _dewormingLabel('Etiqueta'),
                  pw.SizedBox(height: 6),
                  if (labelBytes != null)
                    pw.Center(
                      child: pw.Image(
                        pw.MemoryImage(labelBytes),
                        width: 68,
                        height: 86,
                        fit: pw.BoxFit.contain,
                      ),
                    )
                  else
                    pw.Text(
                      '-',
                      style: pw.TextStyle(color: _text, fontSize: 9.5),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _dewormingColumn(List<String> labels, Map<String, String> values) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final label in labels) ...[
            _dewormingLabel(label),
            pw.SizedBox(height: 6),
            pw.Text(
              _pdfValue(values[label]),
              style: pw.TextStyle(color: _text, fontSize: 9.5),
            ),
            if (label != labels.last) pw.SizedBox(height: 12),
          ],
        ],
      );

  pw.Widget _dewormingLabel(String label) => pw.Text(
    label,
    style: pw.TextStyle(
      color: _secondary,
      fontSize: 9.5,
      fontWeight: pw.FontWeight.bold,
    ),
  );

  pw.Widget _header(SharedFileAnalysisEntity analysis, pw.MemoryImage? logo) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.SizedBox(
          width: analysis.isDewormingCard ? 145 : 180,
          height: analysis.isDewormingCard ? 38 : 44,
          child: logo == null
              ? pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    pw.Text(
                      'AR',
                      style: pw.TextStyle(
                        color: _navy,
                        fontSize: 17,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      'ANIMAL RECORD',
                      style: pw.TextStyle(
                        color: _navy,
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                )
              : pw.Image(
                  logo,
                  fit: pw.BoxFit.contain,
                  alignment: pw.Alignment.centerLeft,
                ),
        ),
        pw.Spacer(),
        pw.RichText(
          textAlign: pw.TextAlign.right,
          text: pw.TextSpan(
            style: pw.TextStyle(
              color: _text,
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
            ),
            children: [
              pw.TextSpan(text: analysis.documentType),
              if (analysis.documentNumber.trim().isNotEmpty)
                pw.TextSpan(
                  text: '  ${analysis.documentNumber.trim()}',
                  style: pw.TextStyle(
                    color: _secondary,
                    fontSize: 10,
                    fontWeight: pw.FontWeight.normal,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _partyHeading(String label, String value) {
    return pw.RichText(
      text: pw.TextSpan(
        style: pw.TextStyle(color: _text, fontSize: 10.5),
        children: [
          pw.TextSpan(
            text: '$label ',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          if (value.trim().isNotEmpty)
            pw.TextSpan(
              text: value.trim(),
              style: pw.TextStyle(color: _blue, fontWeight: pw.FontWeight.bold),
            ),
        ],
      ),
    );
  }

  pw.Widget _detailsGrid(
    List<(String, String)> details, {
    required int columns,
    bool showMissing = false,
  }) {
    final visible = showMissing
        ? details
              .map((detail) => (detail.$1, _pdfValue(detail.$2)))
              .toList(growable: false)
        : details
              .where((detail) => detail.$2.trim().isNotEmpty)
              .toList(growable: false);
    if (visible.isEmpty) return pw.SizedBox.shrink();
    final rows = <pw.Widget>[];
    for (var index = 0; index < visible.length; index += columns) {
      rows.add(
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var column = 0; column < columns; column++) ...[
              if (column > 0) pw.SizedBox(width: 14),
              pw.Expanded(
                child: index + column < visible.length
                    ? _detail(
                        visible[index + column].$1,
                        visible[index + column].$2,
                      )
                    : pw.SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
      if (index + columns < visible.length) rows.add(pw.SizedBox(height: 9));
    }
    return pw.Column(children: rows);
  }

  String _pdfValue(String? value) => switch (value?.trim()) {
    null || '' || '—' || '–' => '-',
    final text => text,
  };

  pw.Widget _detail(String label, String value) {
    return pw.RichText(
      text: pw.TextSpan(
        style: pw.TextStyle(color: _text, fontSize: 9.5),
        children: [
          pw.TextSpan(
            text: '$label ',
            style: pw.TextStyle(color: _secondary),
          ),
          pw.TextSpan(text: value.trim()),
        ],
      ),
    );
  }
}

String pdfSentenceLineBreaks(String value) => value;

bool isVaccinationPdfDocumentType(String documentType) {
  final normalized = documentType.trim().toLowerCase();
  return normalized.contains('vacunación') || normalized.contains('vacunacion');
}
