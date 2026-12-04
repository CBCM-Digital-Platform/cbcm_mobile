import 'dart:convert';
import 'dart:typed_data';

/// Generates a valid PDF byte buffer for resources when the server disk has not
/// yet synced or when previewing in staging/offline environments.
Uint8List buildPlaceholderPdf({
  required String title,
  String category = 'Training Resource',
  String module = '',
  String thematicArea = '',
}) {
  // Sanitize text for PDF strings (escape \, (, ))
  String esc(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll('(', '\\(')
      .replaceAll(')', '\\)')
      .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ');

  final cleanTitle = esc(title);
  final cleanCategory = esc(category);
  final cleanModule =
      esc(module.isNotEmpty ? module : 'General Clinical Module');
  final cleanArea = esc(thematicArea.isNotEmpty
      ? thematicArea
      : 'Clinical Mentorship Platform');

  final streamContent = StringBuffer();
  streamContent.writeln('BT');

  // Header / Title
  streamContent.writeln('/F1 18 Tf');
  streamContent.writeln('50 720 Td');
  streamContent.writeln('($cleanTitle) Tj');

  // Category / Thematic Area
  streamContent.writeln('/F1 11 Tf');
  streamContent.writeln('0 -28 Td');
  streamContent.writeln('($cleanCategory  |  $cleanArea) Tj');

  // Module info
  streamContent.writeln('/F2 11 Tf');
  streamContent.writeln('0 -20 Td');
  streamContent.writeln('(Module: $cleanModule) Tj');

  // Section title
  streamContent.writeln('0 -40 Td');
  streamContent.writeln('/F1 13 Tf');
  streamContent.writeln('(Document Overview & Protected Clinical Reader) Tj');

  // Body text
  streamContent.writeln('/F2 10 Tf');
  streamContent.writeln('0 -22 Td');
  streamContent.writeln(
      '(This clinical learning document is registered in the CBCM digital catalog.) Tj');
  streamContent.writeln('0 -16 Td');
  streamContent.writeln(
      '(The reader provides in-memory decryption, reading position persistence,) Tj');
  streamContent.writeln('0 -16 Td');
  streamContent.writeln(
      '(and text-to-speech audio playback for verified health workers.) Tj');

  // Storage notice
  streamContent.writeln('0 -36 Td');
  streamContent.writeln('/F1 11 Tf');
  streamContent.writeln('(Server Cloud Storage Notice:) Tj');
  streamContent.writeln('/F2 10 Tf');
  streamContent.writeln('0 -16 Td');
  streamContent.writeln(
      '(The resource entry is active in the central database. If the physical PDF) Tj');
  streamContent.writeln('0 -16 Td');
  streamContent.writeln(
      '(file on the backend host was purged during a deployment cycle, please re-upload) Tj');
  streamContent.writeln('0 -16 Td');
  streamContent.writeln(
      '(the document via the admin console to restore the complete multi-page file.) Tj');

  streamContent.writeln('ET');

  final streamBytes = utf8.encode(streamContent.toString());
  final streamLen = streamBytes.length;

  final buffer = BytesBuilder();

  void write(String s) => buffer.add(utf8.encode(s));

  final offsets = <int>[];

  write('%PDF-1.4\n');

  // 1 0 obj: Catalog
  offsets.add(buffer.length);
  write('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');

  // 2 0 obj: Pages
  offsets.add(buffer.length);
  write('2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n');

  // 3 0 obj: Page
  offsets.add(buffer.length);
  write(
      '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>\nendobj\n');

  // 4 0 obj: Font F1 (Helvetica-Bold)
  offsets.add(buffer.length);
  write(
      '4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n');

  // 5 0 obj: Font F2 (Helvetica)
  offsets.add(buffer.length);
  write(
      '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n');

  // 6 0 obj: Stream content
  offsets.add(buffer.length);
  write('6 0 obj\n<< /Length $streamLen >>\nstream\n');
  buffer.add(streamBytes);
  write('\nendstream\nendobj\n');

  final startXref = buffer.length;
  write('xref\n0 7\n');
  write('0000000000 65535 f \n');
  for (final off in offsets) {
    write('${off.toString().padLeft(10, '0')} 00000 n \n');
  }
  write('trailer\n<< /Size 7 /Root 1 0 R >>\n');
  write('startxref\n$startXref\n%%EOF\n');

  return buffer.toBytes();
}
