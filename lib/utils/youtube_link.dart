/// Merapikan tautan YouTube yang diketik admin.
///
/// Mengembalikan `null` bila kosong, URL https lengkap bila valid,
/// atau melempar [FormatException] bila bukan tautan YouTube.
String? normalizeYoutubeUrl(String? input) {
  final text = input?.trim() ?? '';
  if (text.isEmpty) return null;

  final withScheme = text.contains('://') ? text : 'https://$text';
  final uri = Uri.tryParse(withScheme);
  final host = uri?.host.toLowerCase() ?? '';

  final isYoutube =
      host == 'youtu.be' ||
      host == 'youtube.com' ||
      host.endsWith('.youtube.com');

  if (uri == null || !isYoutube) {
    throw const FormatException(
      'Tautan video harus dari YouTube (youtube.com atau youtu.be).',
    );
  }

  return uri.replace(scheme: 'https').toString();
}
