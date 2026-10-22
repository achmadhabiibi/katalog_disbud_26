import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';

// ============================================================
// ISIAN KONTAK & MEDIA SOSIAL SANGGAR
// ============================================================
//
// Kolom tabel sanggar yang diisi lewat form Tambah & Edit Sanggar.
// Nilai disimpan apa adanya (username, @handle, atau URL penuh);
// TautanSosial di widgets/kartu_kontak.dart yang membentuk tautannya.
// ============================================================

typedef IsianSosial = ({
  String kolom,
  String label,
  String hint,
  TextInputType keyboard,
});

List<IsianSosial> isianSosialSanggar() => [
  (
    kolom: 'email',
    label: tr('Email Sanggar', 'Studio Email'),
    hint: tr('Contoh: sanggar@gmail.com', 'Example: studio@gmail.com'),
    keyboard: TextInputType.emailAddress,
  ),
  (
    kolom: 'instagram_url',
    label: tr('Instagram (Username / URL)', 'Instagram (Username / URL)'),
    hint: tr(
      'Contoh: @sanggarku atau instagram.com/sanggarku',
      'Example: @mystudio or instagram.com/mystudio',
    ),
    keyboard: TextInputType.url,
  ),
  (
    kolom: 'youtube_url',
    label: tr('YouTube (Handle Kanal / URL)', 'YouTube (Channel Handle / URL)'),
    hint: tr(
      'Contoh: @sanggarku atau youtube.com/@sanggarku',
      'Example: @mystudio or youtube.com/@mystudio',
    ),
    keyboard: TextInputType.url,
  ),
  (
    kolom: 'facebook_url',
    label: tr('Facebook (opsional)', 'Facebook (optional)'),
    hint: tr('Nama halaman atau URL', 'Page name or URL'),
    keyboard: TextInputType.url,
  ),
  (
    kolom: 'tiktok_url',
    label: tr('TikTok (opsional)', 'TikTok (optional)'),
    hint: tr('Contoh: @sanggarku atau URL', 'Example: @mystudio or URL'),
    keyboard: TextInputType.url,
  ),
  (
    kolom: 'website_url',
    label: tr('Website (opsional)', 'Website (optional)'),
    hint: 'https://...',
    keyboard: TextInputType.url,
  ),
];

/// Validator isian 'email': boleh kosong, tapi formatnya harus benar.
String? validasiEmailSanggar(String? nilai) {
  final v = nilai?.trim() ?? '';
  if (v.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
    return null;
  }
  return tr('Format email tidak valid.', 'Invalid email format.');
}
