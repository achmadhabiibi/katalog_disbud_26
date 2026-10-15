import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../admin/admin_dashboard_screen.dart';
import '../pengelola/dashboard_sanggar_screen.dart';
import '../services/auth_service.dart';
import '../services/pengajuan_sanggar_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_ui.dart';
import '../widgets/ornamen_budaya.dart';
import '../l10n/localized_text.dart';
import '../utils/pesan_galat.dart';

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  final authService = AuthService();

  // Sama seperti LoginScreen: status memuat dan tampil/sembunyi sandi
  // hanya didengarkan tombol Masuk & isian sandi (ValueListenableBuilder),
  // jadi tidak membangun ulang logo, ornamen, dan teks di sekitarnya.
  final ValueNotifier<bool> _memuat = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _sandiTersembunyi = ValueNotifier<bool>(true);

  Future<void> loginAdmin() async {
    // Tombol nonaktif saat memuat, tapi "Selesai" di keyboard tidak.
    if (_memuat.value) return;

    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      showMessage(
        tr(
          'Email dan kata sandi wajib diisi',
          'Email and password are required',
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();

    _memuat.value = true;

    try {
      await authService.login(email: email, password: password);

      // Portal ini untuk admin Dinas dan pengelola sanggar mitra;
      // akun pelanggan biasa ditolak.
      if (await authService.isAdmin()) {
        debugPrint('[PortalPengelola] Admin -> /admin');
        if (!mounted) return;
        _masukKe('/admin', const AdminDashboardScreen());
        return;
      }

      final cek = await authService.cekPengelolaSanggar();

      if (cek.sanggar == null) {
        debugPrint('[PortalPengelola] Ditolak: ${cek.alasan}');
        // Akun klaim sanggar yang belum disetujui: jelaskan statusnya.
        final klaim = await PengajuanSanggarService.terakhirSaya();
        await authService.logout();
        if (!mounted) return;
        final alasanTolak = klaim?['alasan_penolakan']?.toString().trim();
        showMessage(switch (StatusPengajuan.dari(klaim?['status'])) {
          _ when klaim == null =>
            kDebugMode
                ? tr(
                    'Akun ini tidak memiliki akses pengelola. ${cek.alasan}',
                    'This account does not have manager access. ${cek.alasan}',
                  )
                : tr(
                    'Akun ini tidak memiliki akses pengelola.',
                    'This account does not have manager access.',
                  ),
          StatusPengajuan.pending => tr(
            'Klaim sanggar Anda masih menunggu verifikasi Admin Pusat. '
                'Anda bisa masuk ke Dashboard Sanggar setelah disetujui.',
            'Your studio claim is still awaiting Central Admin verification. You can sign in to the Studio Dashboard once it is approved.',
          ),
          StatusPengajuan.rejected => tr(
            'Klaim sanggar Anda ditolak'
                '${alasanTolak == null || alasanTolak.isEmpty ? '' : ': $alasanTolak'}. '
                'Ajukan ulang dari Profil > Klaim Sanggar.',
            'Your studio claim was rejected${alasanTolak == null || alasanTolak.isEmpty ? '' : ': $alasanTolak'}. Resubmit from Profile > Claim Studio.',
          ),
          // Disetujui tetapi peran belum terbaca: coba masuk lagi.
          StatusPengajuan.approved => tr(
            'Klaim sanggar Anda sudah disetujui. Silakan coba masuk lagi.',
            'Your studio claim has been approved. Please try signing in again.',
          ),
        });
        return;
      }

      debugPrint(
        '[PortalPengelola] Pengelola ${cek.sanggar!['nama_sanggar']} '
        '-> /sanggar',
      );
      if (!mounted) return;
      _masukKe('/sanggar', const DashboardSanggarScreen());
    } catch (e, st) {
      debugPrint('[PortalPengelola] Error: $e\n$st');
      if (!mounted) return;
      showMessage(
        pesanGagalAuth(
          e,
          umum: kDebugMode
              ? tr(
                  'Gagal masuk: ${pesanGalatUmum(e)}',
                  'Sign-in failed: ${pesanGalatUmum(e)}',
                )
              : tr(
                  'Gagal masuk. Silakan coba beberapa saat lagi.',
                  'Sign-in failed. Please try again in a moment.',
                ),
        ),
      );
    } finally {
      if (mounted) _memuat.value = false;
    }
  }

  /// Ganti seluruh tumpukan dengan dashboard lewat fade 150 ms: lebih
  /// sedikit frame transisi daripada geser 300 ms, dan dashboard baru
  /// membangun datanya setelah transisi selesai (lihat _tungguTransisiMasuk).
  void _masukKe(String nama, Widget dashboard) {
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        settings: RouteSettings(name: nama),
        transitionDuration: const Duration(milliseconds: 150),
        reverseTransitionDuration: const Duration(milliseconds: 150),
        pageBuilder: (_, _, _) => dashboard,
        transitionsBuilder: (_, animasi, _, child) =>
            FadeTransition(opacity: animasi, child: child),
      ),
      (r) => false,
    );
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        backgroundColor: AppColors.danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    _memuat.dispose();
    _sandiTersembunyi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Saat keyboard naik, body hanya di-layout ulang (layar ini tidak
    // di-build ulang). Tiap kelompok punya RepaintBoundary sendiri, jadi
    // per frame animasi keyboard layer-nya cukup digeser, bukan dilukis
    // ulang (logo, ornamen, bayangan tombol, pita bawah).
    return Scaffold(
      backgroundColor: AppColors.cream,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: tr('Kembali', 'Back'),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: AppColors.ink,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      extendBodyBehindAppBar: true,
      body: DecoratedBox(
        decoration: latarMasuk,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _lapisan(_buildKepala()),
                          const SizedBox(height: 40),
                          _lapisan(_buildIsian()),
                          const SizedBox(height: 32),
                          _lapisan(_buildTombol()),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const RepaintBoundary(child: PitaGigiBalang(opasitas: 0.22)),
            ],
          ),
        ),
      ),
    );
  }

  /// Satu kelompok tampilan di layer sendiri (RepaintBoundary).
  Widget _lapisan(List<Widget> isi) => RepaintBoundary(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: isi,
    ),
  );

  // ── Kepala: logo melayang tanpa kotak ──
  List<Widget> _buildKepala() => [
    Center(
      // Aset 981 px: decode seukuran tampilan (150 dp).
      child: Image.asset(
        'assets/images/logo.png',
        width: 150,
        cacheWidth: (150 * MediaQuery.devicePixelRatioOf(context)).ceil(),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const SizedBox(
          height: 60,
          child: Icon(
            Icons.account_balance_rounded,
            size: 40,
            color: AppColors.orangeDeep,
          ),
        ),
      ),
    ),
    const SizedBox(height: 26),
    const Center(child: GarisOrnamen(lebar: 112)),
    const SizedBox(height: 22),
    Text(
      tr('PORTAL PENGELOLA', 'MANAGER PORTAL'),
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 3,
        color: AppColors.orangeDeep,
      ),
    ),
    const SizedBox(height: 10),
    Text(
      tr('Masuk ke Panel', 'Sign In to Panel'),
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        color: AppColors.ink,
        letterSpacing: -0.5,
      ),
    ),
    const SizedBox(height: 8),
    Text(
      tr(
        'Khusus admin Dinas dan pengelola sanggar mitra '
            'untuk mengelola katalog, jadwal, dan pesanan.',
        'For Culture Office admins and partner studio managers to manage the catalog, schedules and orders.',
      ),
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 13.5,
        height: 1.55,
        color: AppColors.inkSoft,
      ),
    ),
  ];

  // ── Formulir: langsung di atas latar ──
  // Mengetik tidak memanggil setState: TextField mengelola teksnya lewat
  // controller, tanpa listener di layar ini.
  List<Widget> _buildIsian() => [
    const LabelIsian('Email'),
    TextField(
      controller: emailController,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.email],
      style: gayaIsian,
      decoration: dekorasiIsian(hint: 'nama@email.com'),
    ),
    const SizedBox(height: 20),
    LabelIsian(tr('Kata Sandi', 'Password')),
    // Tampil/sembunyikan sandi: hanya isian ini yang dibangun ulang.
    ValueListenableBuilder<bool>(
      valueListenable: _sandiTersembunyi,
      builder: (_, tersembunyi, _) => TextField(
        controller: passwordController,
        obscureText: tersembunyi,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.password],
        onSubmitted: (_) => loginAdmin(),
        style: gayaIsian,
        decoration:
            dekorasiIsian(
              hint: tr('Masukkan kata sandi', 'Enter password'),
            ).copyWith(
              suffixIcon: IconButton(
                tooltip: tersembunyi
                    ? tr('Perlihatkan kata sandi', 'Show password')
                    : tr('Sembunyikan kata sandi', 'Hide password'),
                onPressed: () => _sandiTersembunyi.value = !tersembunyi,
                icon: Icon(
                  tersembunyi
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.muted,
                  size: 20,
                ),
              ),
            ),
      ),
    ),
  ];

  // ── Tombol (layer sendiri: bayangan tombol tidak dilukis ulang saat
  //    isian berubah fokus/teks) ──
  List<Widget> _buildTombol() => [
    ValueListenableBuilder<bool>(
      valueListenable: _memuat,
      builder: (_, memuat, _) => TombolGradasi(
        label: tr('Masuk', 'Sign In'),
        memuat: memuat,
        onTap: loginAdmin,
      ),
    ),
    const SizedBox(height: 18),
    Center(
      child: TextButton(
        onPressed: () => Navigator.pop(context),
        style: TextButton.styleFrom(foregroundColor: AppColors.orangeDeep),
        child: Text(
          tr('Kembali ke halaman masuk pengguna', 'Back to user sign-in'),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    ),
  ];
}
