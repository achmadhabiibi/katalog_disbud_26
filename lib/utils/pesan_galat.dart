import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/localized_text.dart';
import '../services/google_auth_service.dart';
import 'image_compress_helper.dart';

// ============================================================
// PESAN GALAT UNTUK PENGGUNA
// ============================================================
//
// Mengubah exception (Supabase, jaringan, storage, dsb.) menjadi
// kalimat yang dimengerti pengguna, dipakai di SnackBar/teks galat:
//   tr('Gagal memuat: ${pesanGalatUmum(e)}', 'Failed to load: ...')
// Teks mentah exception tetap dicatat lewat debugPrint untuk debugging,
// tetapi tidak lagi tampil di layar ("PostgrestException(code: ...)").
//
// Pesan yang sudah ramah dari kode aplikasi sendiri -- Exception(tr(..)),
// StateError(tr(..)), GambarTidakValid, LoginGoogleGagal -- diteruskan
// apa adanya.
// ============================================================

String pesanGalatUmum(Object e) {
  debugPrint('[Galat] $e');

  if (e is GambarTidakValid) return e.pesan;
  if (e is LoginGoogleGagal) return e.pesan;
  // StateError(tr(..)) aplikasi diteruskan; StateError bawaan Dart
  // ("No element", dst.) bukan untuk pengguna.
  if (e is StateError) {
    return _stateErrorBawaan.any(e.message.startsWith) ? _umum : e.message;
  }

  if (_galatJaringan(e)) return _jaringan;

  if (e is PostgrestException) return _postgrest(e);
  if (e is StorageException) return _storage(e);
  if (e is AuthException) return _auth(e);

  // Exception('...') buatan aplikasi: pesannya sudah untuk pengguna.
  final teks = e.toString();
  const awalan = 'Exception: ';
  if (e is Exception && teks.startsWith(awalan)) {
    return teks.substring(awalan.length);
  }

  return _umum;
}

const _stateErrorBawaan = [
  'No element',
  'Too many elements',
  'Too few elements',
  'Future already completed',
  'Stream has already been listened to',
  'Cannot ',
];

String get _umum => tr(
  'Terjadi kesalahan. Silakan coba lagi.',
  'Something went wrong. Please try again.',
);

String get _jaringan => tr(
  'Tidak dapat terhubung ke server. Periksa koneksi internet lalu coba lagi.',
  'Could not reach the server. Check your internet connection and try again.',
);

String get _tanpaIzin => tr(
  'Akun ini tidak punya izin untuk melakukan tindakan ini.',
  'This account is not allowed to perform this action.',
);

bool _galatJaringan(Object e) {
  if (e is TimeoutException) return true;
  final teks = e.toString();
  // SocketException (mobile), ClientException/XMLHttpRequest (web) --
  // dicocokkan lewat teks supaya tidak bergantung pada dart:io.
  return const [
    'SocketException',
    'ClientException',
    'Failed host lookup',
    'Connection refused',
    'Connection reset',
    'Connection closed',
    'Network is unreachable',
    'XMLHttpRequest error',
    'Failed to fetch',
    'HandshakeException',
  ].any(teks.contains);
}

String _postgrest(PostgrestException e) {
  final kode = e.code ?? '';
  if (kode == '42501' || e.message.contains('row-level security')) {
    return _tanpaIzin;
  }
  return switch (kode) {
    '23505' => tr('Data yang sama sudah ada.', 'The same data already exists.'),
    '23503' => tr(
      'Data terkait tidak ditemukan atau masih dipakai data lain.',
      'Related data was not found or is still in use.',
    ),
    '23502' || '23514' || '22P02' || '22001' => tr(
      'Ada isian yang belum lengkap atau tidak valid.',
      'Some fields are incomplete or invalid.',
    ),
    'PGRST116' => tr('Data tidak ditemukan.', 'Data not found.'),
    'PGRST301' || 'PGRST302' => tr(
      'Sesi login berakhir. Silakan masuk lagi.',
      'Your session has expired. Please sign in again.',
    ),
    'PGRST202' || 'PGRST204' || 'PGRST205' || '42P01' || '42703' => tr(
      'Fitur ini belum siap di server. Hubungi admin.',
      'This feature is not ready on the server yet. Contact the admin.',
    ),
    // RAISE EXCEPTION dari fungsi database: pesannya ditulis untuk
    // pengguna.
    'P0001' => e.message,
    _ => _umum,
  };
}

String _storage(StorageException e) {
  final status = e.statusCode ?? '';
  final pesan = e.message.toLowerCase();
  if (status == '413' || pesan.contains('size') || pesan.contains('large')) {
    return tr('Ukuran file terlalu besar.', 'The file is too large.');
  }
  if (pesan.contains('mime') || pesan.contains('type')) {
    return tr('Jenis file tidak didukung.', 'This file type is not supported.');
  }
  if (status == '403' || pesan.contains('row-level security')) {
    return _tanpaIzin;
  }
  if (status == '404') {
    return tr('File tidak ditemukan.', 'File not found.');
  }
  return tr(
    'Gagal memproses file. Silakan coba lagi.',
    'Could not process the file. Please try again.',
  );
}

String _auth(AuthException e) {
  final pesan = e.message.toLowerCase();
  if (pesan.contains('invalid login credentials')) {
    return tr('Email atau kata sandi salah.', 'Incorrect email or password.');
  }
  if (pesan.contains('email not confirmed')) {
    return tr(
      'Email belum diverifikasi. Cek kotak masuk email kamu.',
      'Email not verified yet. Check your inbox.',
    );
  }
  if (pesan.contains('already registered') || pesan.contains('already been')) {
    return tr('Email sudah terdaftar.', 'This email is already registered.');
  }
  if (pesan.contains('password should be')) {
    return tr(
      'Kata sandi terlalu lemah atau terlalu pendek.',
      'The password is too weak or too short.',
    );
  }
  if (pesan.contains('rate limit') ||
      pesan.contains('security purposes') ||
      e.statusCode == '429') {
    return tr(
      'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
      'Too many attempts. Wait a moment and try again.',
    );
  }
  if (pesan.contains('expired') ||
      (pesan.contains('invalid') && pesan.contains('token'))) {
    return tr(
      'Kode atau tautan sudah kedaluwarsa. Minta yang baru.',
      'The code or link has expired. Request a new one.',
    );
  }
  return tr(
    'Gagal memproses akun. Silakan coba lagi.',
    'Could not process your account. Please try again.',
  );
}
