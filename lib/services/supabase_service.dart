import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'terjual_service.dart';
import '../utils/pesan_galat.dart';

class SupabaseService {
  static final SupabaseClient client = Supabase.instance.client;

  // ============================================================
  // LOGIN
  // ============================================================

  static Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    return await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  // ============================================================
  // REGISTER
  // ============================================================

  /// Sama dengan [AuthService.register] (validasi, redirect, deteksi
  /// email terdaftar saat 'Confirm email' aktif). Bila hasilnya tanpa
  /// sesi, verifikasi kode OTP lewat VerifyEmailScreen.
  static Future<AuthResponse> register({
    required String email,
    required String password,
    String? nama,
  }) {
    return AuthService().register(email: email, password: password, nama: nama);
  }

  // ============================================================
  // LOGOUT
  // ============================================================

  static Future<void> logout() async {
    await client.auth.signOut();
  }

  // ============================================================
  // CURRENT USER
  // ============================================================

  static User? get currentUser {
    return client.auth.currentUser;
  }

  static Session? get currentSession {
    return client.auth.currentSession;
  }

  // ============================================================
  // ROLE
  // ============================================================

  Future<String?> getCurrentUserRole() async {
    final user = currentUser;

    if (user == null) {
      return null;
    }

    final response = await client
        .from('user_roles')
        .select('role')
        .eq('user_id', user.id)
        .maybeSingle();

    return response?['role'] as String?;
  }

  // ============================================================
  // SANGGAR
  // ============================================================

  static Future<List<Map<String, dynamic>>> getSanggar({
    String? search,
    String? grade,
    String? wilayah,
  }) async {
    Future<PostgrestList> jalankan(String? filterWilayah) {
      var query = client.from('sanggar').select();

      if (filterWilayah != null) query = query.or(filterWilayah);

      if (search != null && search.trim().isNotEmpty) {
        query = query.ilike('nama_sanggar', '%${search.trim()}%');
      }

      if (grade != null && grade.isNotEmpty) {
        query = query.eq('grade', grade);
      } else {
        query = query.inFilter('grade', ['A', 'B']);
      }

      return query
          .order('nama_sanggar', ascending: true)
          .order('grade', ascending: true);
    }

    final PostgrestList response;
    try {
      response = await _denganWilayah(
        wilayah: wilayah,
        kolomAlamat: const ['alamat_sanggar', 'alamat'],
        jalankan: jalankan,
      );
    } catch (e) {
      debugPrint('Supabase Sanggar Error: $e');
      rethrow;
    }

    final studios = List<Map<String, dynamic>>.from(response);
    final studioIds = studios
        .map((item) => item['id'])
        .where((id) => id != null)
        .toList();
    final ratingsByStudio = <String, List<double>>{};

    // Rentang harga paket asli untuk kartu; berjalan bersamaan dengan
    // query ulasan di bawah.
    final hargaPaket = _rentangHarga(
      tabel: 'paket_sanggar',
      kolomId: 'sanggar_id',
      ids: studioIds,
      hanyaAktif: true,
    );
    final terjual = TerjualKatalog.instance.muat();

    for (final table in ['ulasan_booking', 'ulasan_pesanan']) {
      try {
        final reviews = await client
            .from(table)
            .select('sanggar_id, rating')
            .inFilter('sanggar_id', studioIds);
        for (final review in reviews) {
          final rating = (review['rating'] as num?)?.toDouble();
          final studioId = review['sanggar_id']?.toString();
          if (rating == null || studioId == null || rating < 1 || rating > 5) {
            continue;
          }
          ratingsByStudio.putIfAbsent(studioId, () => []).add(rating);
        }
      } catch (e) {
        debugPrint('LOAD RATINGS ERROR ($table): $e');
      }
    }

    final rentang = await hargaPaket;
    final jumlahTerjual = await terjual;

    for (final studio in studios) {
      final ratings = ratingsByStudio[studio['id']?.toString()] ?? [];
      studio['rating_count'] = ratings.length;
      studio['rating_average'] = ratings.isEmpty
          ? 0.0
          : ratings.reduce((a, b) => a + b) / ratings.length;
      final harga = rentang[studio['id']?.toString()];
      studio['harga_min'] = harga?.$1;
      studio['harga_max'] = harga?.$2;
      _pasangTerjual(studio, jumlahTerjual);
    }

    return studios;
  }

  /// 'jumlah_terjual' (pesanan selesai) untuk kartu katalog; tidak diisi
  /// bila angkanya gagal dimuat, agar kartu tidak menampilkan 0 keliru.
  static void _pasangTerjual(
    Map<String, dynamic> penyedia,
    Map<String, int>? jumlah,
  ) {
    if (jumlah == null) return;
    penyedia['jumlah_terjual'] = jumlah[penyedia['id']?.toString()] ?? 0;
  }

  /// Harga terendah & tertinggi (> 0) per pemilik di [tabel]. Gagal
  /// dimuat -> peta kosong: kartu memakai teks harga cadangan.
  static Future<Map<String, (double, double)>> _rentangHarga({
    required String tabel,
    required String kolomId,
    required List<Object?> ids,
    bool hanyaAktif = false,
  }) async {
    final hasil = <String, (double, double)>{};
    if (ids.isEmpty) return hasil;
    try {
      var query = client
          .from(tabel)
          .select('$kolomId, harga')
          .inFilter(kolomId, ids)
          .gt('harga', 0);
      if (hanyaAktif) query = query.eq('is_aktif', true);
      for (final row in await query) {
        final id = row[kolomId]?.toString();
        final harga = (row['harga'] as num?)?.toDouble();
        if (id == null || harga == null) continue;
        final lama = hasil[id];
        hasil[id] = lama == null
            ? (harga, harga)
            : (
                harga < lama.$1 ? harga : lama.$1,
                harga > lama.$2 ? harga : lama.$2,
              );
      }
    } catch (e) {
      debugPrint('LOAD HARGA ($tabel) ERROR: $e');
    }
    return hasil;
  }

  /// Teks pengguna yang aman disisipkan ke string filter PostgREST
  /// (`.or(...)`): , ( ) " \ memecah sintaks filter sehingga bisa
  /// menambah kondisi baru; % _ * adalah wildcard.
  static String _kataKunciAman(String? teks) =>
      (teks ?? '').replaceAll(RegExp(r'[,()"\\%_*]'), '').trim();

  /// Filter PostgREST "wilayah = X atau alamat memuat X". Kolom wilayah
  /// diisi admin (dan diisi otomatis dari alamat oleh migrasi
  /// 20261006000100); alamat menangkap data yang wilayahnya belum diisi.
  /// Nilai dikutip karena mengandung spasi ("Jakarta Selatan").
  static String _filterWilayah(
    String wilayah,
    List<String> kolomAlamat, {
    bool denganKolomWilayah = true,
  }) {
    final nilai = _kataKunciAman(wilayah);
    return [
      if (denganKolomWilayah) 'wilayah.eq."$nilai"',
      for (final kolom in kolomAlamat) '$kolom.ilike."%$nilai%"',
    ].join(',');
  }

  /// Jalankan [jalankan] dengan filter wilayah (null = tanpa filter).
  ///
  /// Bila kolom `wilayah` belum ada (migrasi 20261006000100 belum
  /// dijalankan, galat Postgres 42703), query diulang dengan filter
  /// alamat saja: hasilnya tetap sanggar/pemusik di wilayah itu, bukan
  /// seluruh data.
  static Future<PostgrestList> _denganWilayah({
    required String? wilayah,
    required List<String> kolomAlamat,
    required Future<PostgrestList> Function(String? filterWilayah) jalankan,
  }) async {
    if (wilayah == null || wilayah.trim().isEmpty) return jalankan(null);

    try {
      return await jalankan(_filterWilayah(wilayah, kolomAlamat));
    } on PostgrestException catch (e) {
      if (e.code != '42703') rethrow;
      debugPrint(
        'Supabase: kolom wilayah belum ada, filter alamat saja. '
        'Jalankan migrasi 20261006000100. (${pesanGalatUmum(e)})',
      );
      return jalankan(
        _filterWilayah(wilayah, kolomAlamat, denganKolomWilayah: false),
      );
    }
  }

  // ============================================================
  // PEMUSIK - SEMUA DATA
  // ============================================================

  // ------------------------------------------------------------
  // PEMUSIK YANG TAMPIL DI KATALOG PUBLIK
  // ------------------------------------------------------------
  //
  // Mendaftar sebagai pengelola pemusik (RPC daftar_pengelola_pemusik)
  // atau pengajuan pemusik yang disetujui langsung membuat baris pemusik
  // berisi data pendaftaran saja (nama, kontak, wilayah, genre) supaya
  // dashboard pengelola bisa dipakai. Baris itu baru tampil ke pelanggan
  // setelah profil publiknya diisi:
  //
  //   nama_musisi tidak kosong  DAN  (foto_url ATAU deskripsi terisi)
  //
  // NULL tidak lolos keduanya (perbandingan NULL bernilai NULL). Hanya
  // untuk katalog, pencarian, dan saran; dashboard, admin, dan detail
  // per-id tetap membaca tabel tanpa filter ini.
  @visibleForTesting
  static PostgrestFilterBuilder<T> hanyaPemusikPublik<T>(
    PostgrestFilterBuilder<T> query,
  ) {
    return query
        .not('nama_musisi', 'match', r'^\s*$')
        .or(r'foto_url.match.\S,deskripsi.match.\S');
  }

  static Future<List<Map<String, dynamic>>> getPemusik({
    String? jenis,
    String? search,
    bool? unggulan,
    String? wilayah,
  }) async {
    Future<PostgrestList> jalankan(String? filterWilayah) {
      Future<PostgrestList> queryDengan(bool sertakanFoto) {
        var query = hanyaPemusikPublik(
          client.from('pemusik').select(
            sertakanFoto ? '*, pemusik_foto(foto_url, urutan)' : '*',
          ),
        );

        if (filterWilayah != null) query = query.or(filterWilayah);

        // Filter jenis_pemusik
        if (jenis != null && jenis.trim().isNotEmpty) {
          query = query.eq('jenis_pemusik', jenis.trim());
        }

        // Filter unggulan
        if (unggulan != null) {
          query = query.eq('is_unggulan', unggulan);
        }

        // Search
        final keyword = _kataKunciAman(search);
        if (keyword.isNotEmpty) {
          query = query.or(
            'nama_musisi.ilike.%$keyword%,'
            'nama_panggung.ilike.%$keyword%,'
            'deskripsi.ilike.%$keyword%',
          );
        }

        return query
            .order('is_unggulan', ascending: false)
            .order('nama_musisi', ascending: true);
      }

      // Coba join pemusik_foto (foto galeri) supaya kartu katalog punya
      // gambar cadangan bila foto_profil_url & foto_url kosong. Bila
      // relasi belum ada (migrasi lama), fallback ke select tanpa join.
      return queryDengan(true).catchError((_) => queryDengan(false));
    }

    final PostgrestList response;
    try {
      response = await _denganWilayah(
        wilayah: wilayah,
        kolomAlamat: const ['alamat_lengkap'],
        jalankan: jalankan,
      );
    } catch (e) {
      debugPrint('Supabase Pemusik Error: $e');
      rethrow;
    }

    final musicians = List<Map<String, dynamic>>.from(response);
    final musicianIds = musicians
        .map((item) => item['id'])
        .where((id) => id != null)
        .toList();

    if (musicianIds.isNotEmpty) {
      final hargaProduk = _rentangHarga(
        tabel: 'pemusik_karya',
        kolomId: 'pemusik_id',
        ids: musicianIds,
      );
      final terjual = TerjualKatalog.instance.muat();
      final ratingsByMusician = <String, List<double>>{};
      try {
        final reviews = await client
            .from('ulasan_pesanan')
            .select('pemusik_id, rating')
            .inFilter('pemusik_id', musicianIds);
        for (final review in reviews) {
          final rating = (review['rating'] as num?)?.toDouble();
          final musicianId = review['pemusik_id']?.toString();
          if (rating == null ||
              musicianId == null ||
              rating < 1 ||
              rating > 5) {
            continue;
          }
          ratingsByMusician.putIfAbsent(musicianId, () => []).add(rating);
        }
      } catch (e) {
        debugPrint('LOAD RATINGS PEMUSIK ERROR: $e');
      }

      final rentang = await hargaProduk;
      final jumlahTerjual = await terjual;

      for (final musician in musicians) {
        final ratings = ratingsByMusician[musician['id']?.toString()] ?? [];
        musician['rating_count'] = ratings.length;
        musician['rating_average'] = ratings.isEmpty
            ? 0.0
            : ratings.reduce((a, b) => a + b) / ratings.length;
        final harga = rentang[musician['id']?.toString()];
        musician['harga_min'] = harga?.$1;
        musician['harga_max'] = harga?.$2;
        _pasangTerjual(musician, jumlahTerjual);
      }
    }

    return musicians;
  }

  // ============================================================
  // PEMUSIK UNGGULAN
  // ============================================================

  static Future<List<Map<String, dynamic>>> getPemusikUnggulan() async {
    return await getPemusik(unggulan: true);
  }

  // ============================================================
  // KOMUNITAS PEMUSIK
  // ============================================================

  static Future<List<Map<String, dynamic>>> getKomunitas({
    String? search,
    bool? unggulan,
    String? wilayah,
  }) async {
    Future<PostgrestList> jalankan(String? filterWilayah) async {
      Future<PostgrestList> queryDengan(bool sertakanFoto) {
        var query = client
            .from('komunitas_pemusik')
            .select(sertakanFoto ? '*, pemusik_foto(foto_url, urutan)' : '*')
            .eq('is_published', true);

        if (filterWilayah != null) query = query.or(filterWilayah);

        if (unggulan != null) {
          query = query.eq('is_unggulan', unggulan);
        }

        final keyword = _kataKunciAman(search);
        if (keyword.isNotEmpty) {
          query = query.or(
            'nama_komunitas.ilike.%$keyword%,'
            'deskripsi.ilike.%$keyword%,'
            'ketua_komunitas.ilike.%$keyword%',
          );
        }

        return query
            .order('is_unggulan', ascending: false)
            .order('nama_komunitas', ascending: true);
      }

      try {
        return await queryDengan(true);
      } catch (e) {
        debugPrint('[Komunitas] Fallback select tanpa relasi pemusik_foto: $e');
        return await queryDengan(false);
      }
    }

    try {
      return List<Map<String, dynamic>>.from(
        await _denganWilayah(
          wilayah: wilayah,
          kolomAlamat: const ['alamat'],
          jalankan: jalankan,
        ),
      );
    } catch (e) {
      debugPrint('Supabase Komunitas Error: $e');
      rethrow;
    }
  }

  // ============================================================
  // KOMUNITAS UNGGULAN
  // ============================================================

  static Future<List<Map<String, dynamic>>> getKomunitasUnggulan() async {
    return await getKomunitas(unggulan: true);
  }

  // ============================================================
  // SEARCH SEMUA
  // ============================================================

  static Future<Map<String, List<Map<String, dynamic>>>> searchAll(
    String query,
  ) async {
    // Dibersihkan di sini juga: kata kunci yang hanya berisi simbol
    // (mis. "((") jangan sampai menjadi pencarian tanpa filter.
    final keyword = _kataKunciAman(query);

    if (keyword.isEmpty) {
      return {'pemusik': [], 'komunitas': [], 'sanggar': []};
    }

    // Ketiganya paralel: waktu tunggu = query terlama, bukan jumlahnya.
    final [pemusik, komunitas, sanggar] = await Future.wait([
      getPemusik(search: keyword),
      getKomunitas(search: keyword),
      getSanggar(search: keyword),
    ]);

    return {
      'pemusik': _sortByNameRelevance(pemusik, keyword, const [
        'nama_musisi',
        'nama_panggung',
      ]),
      'komunitas': _sortByNameRelevance(komunitas, keyword, const [
        'nama_komunitas',
      ]),
      'sanggar': _sortByNameRelevance(sanggar, keyword, const [
        'nama_sanggar',
        'nama_studio',
      ]),
    };
  }

  // ============================================================
  // SARAN PENCARIAN (live, saat mengetik di Beranda)
  // ============================================================
  //
  // Ringan untuk dipanggil setiap jeda ketik: hanya mencocokkan nama,
  // tiga jenis diambil paralel, dan hasilnya [batas] teratas per jenis.
  // Sedikit lebih banyak baris diambil lalu diurutkan dengan aturan
  // yang sama seperti searchAll, supaya nama yang DIAWALI kata kunci
  // tetap jadi saran teratas. Kunci hasil sama dengan searchAll.
  // ------------------------------------------------------------

  static Future<Map<String, List<Map<String, dynamic>>>> saranPencarian(
    String query, {
    int batas = 3,
  }) async {
    final keyword = _kataKunciAman(query);

    if (keyword.isEmpty) {
      return {'sanggar': [], 'pemusik': [], 'komunitas': []};
    }

    final pola = '%$keyword%';
    final ambil = batas * 4;

    final [sanggar, pemusik, komunitas] = await Future.wait([
      // Detail sanggar cukup id; pemusik & komunitas butuh baris lengkap
      // (DetailPemusikScreen menampilkan data yang dikirim).
      client
          .from('sanggar')
          // + kolom gambar untuk avatar (logo, lalu foto) dan lokasi
          // untuk subjudul hasil pencarian.
          .select(
            'id, nama_sanggar, nama_sanggar_en, logo_url, foto_url, '
            'foto_grup_url, alamat_sanggar, wilayah',
          )
          .ilike('nama_sanggar', pola)
          .inFilter('grade', ['A', 'B'])
          .order('nama_sanggar', ascending: true)
          .limit(ambil),
      hanyaPemusikPublik(
        client.from('pemusik').select('*, pemusik_foto(foto_url, urutan)'),
      )
          .or('nama_musisi.ilike.$pola,nama_panggung.ilike.$pola')
          .order('nama_musisi', ascending: true)
          .limit(ambil),
      client
          .from('komunitas_pemusik')
          .select()
          .ilike('nama_komunitas', pola)
          .order('nama_komunitas', ascending: true)
          .limit(ambil),
    ]);

    List<Map<String, dynamic>> teratas(
      List<Map<String, dynamic>> data,
      List<String> kolom,
    ) => _sortByNameRelevance(data, keyword, kolom).take(batas).toList();

    return {
      'sanggar': teratas(sanggar, const ['nama_sanggar']),
      'pemusik': teratas(pemusik, const ['nama_musisi', 'nama_panggung']),
      'komunitas': teratas(komunitas, const ['nama_komunitas']),
    };
  }

  // ------------------------------------------------------------
  // URUTKAN HASIL PENCARIAN SUPAYA TERASA "ABJAD"
  // ------------------------------------------------------------
  //
  // Nama yang DIAWALI kata kunci muncul lebih dulu (mis. cari "a"
  // -> "Ayodya Pala" tampil di atas), lalu nama yang cuma
  // MENGANDUNG kata kunci di bagian lain, dan paling akhir yang
  // cocok lewat kolom lain (deskripsi, dsb). Tiap kelompok
  // diurutkan alfabetis.
  // ------------------------------------------------------------

  static List<Map<String, dynamic>> _sortByNameRelevance(
    List<Map<String, dynamic>> items,
    String keyword,
    List<String> nameFields,
  ) {
    final lowerKeyword = keyword.toLowerCase();

    String bestName(Map<String, dynamic> item) {
      for (final field in nameFields) {
        final value = item[field]?.toString();
        if (value != null && value.trim().isNotEmpty) return value;
      }
      return '';
    }

    int rank(String name) {
      final lowerName = name.toLowerCase();
      if (lowerName.startsWith(lowerKeyword)) return 0;
      if (lowerName.contains(lowerKeyword)) return 1;
      return 2;
    }

    final sorted = List<Map<String, dynamic>>.from(items);
    sorted.sort((a, b) {
      final nameA = bestName(a);
      final nameB = bestName(b);
      final rankCompare = rank(nameA).compareTo(rank(nameB));
      if (rankCompare != 0) return rankCompare;
      return nameA.toLowerCase().compareTo(nameB.toLowerCase());
    });
    return sorted;
  }

  // ============================================================
  // JUMLAH DATA (GLOBAL - untuk dashboard admin)
  // ============================================================

  static Future<int> countPemusik() async {
    final response = await client.from('pemusik').select('id');

    return response.length;
  }

  static Future<int> countKomunitas() async {
    final response = await client.from('komunitas_pemusik').select('id');

    return response.length;
  }

  static Future<int> countSanggar() async {
    final response = await client.from('sanggar').select('id');

    return response.length;
  }

  // ============================================================
  // BOOKING SANGGAR
  // ============================================================

  static Future<List<Map<String, dynamic>>> getBookingSanggar({
    String? status,
  }) async {
    var query = client.from('booking_sanggar').select();

    if (status != null && status.trim().isNotEmpty) {
      query = query.eq('status', status.trim());
    }

    final response = await query.order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(response);
  }

  // ============================================================
  // BOOKING MILIK USER YANG SEDANG LOGIN
  // ============================================================
  //
  // Dipakai di halaman profil (My Account) untuk menampilkan
  // jumlah booking milik user itu sendiri, bukan jumlah semua
  // booking di seluruh aplikasi.
  // ============================================================

  static Future<List<Map<String, dynamic>>> getBookingUser({
    String? status,
  }) async {
    final user = currentUser;

    if (user == null) {
      return [];
    }

    var query = client.from('booking_sanggar').select().eq('user_id', user.id);

    if (status != null && status.trim().isNotEmpty) {
      query = query.eq('status', status.trim());
    }

    final response = await query.order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(response);
  }

  static Future<int> countBookingUser() async {
    final user = currentUser;

    if (user == null) {
      return 0;
    }

    try {
      final response = await client
          .from('booking_sanggar')
          .select('id')
          .eq('user_id', user.id);

      return response.length;
    } catch (e) {
      debugPrint('COUNT BOOKING USER ERROR: $e');
      return 0;
    }
  }

  static Future<int> countOrderUser() async {
    final user = currentUser;

    if (user == null) return 0;

    try {
      final response = await client
          .from('pesanan_group')
          .select('id')
          .eq('user_id', user.id);
      return response.length;
    } catch (e) {
      debugPrint('COUNT ORDER USER ERROR: $e');
      return 0;
    }
  }
}
