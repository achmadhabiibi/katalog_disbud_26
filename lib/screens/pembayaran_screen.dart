import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../l10n/localized_text.dart';

class PembayaranScreen extends StatefulWidget {
  final String snapUrl;

  const PembayaranScreen({super.key, required this.snapUrl});

  @override
  State<PembayaranScreen> createState() => _PembayaranScreenState();
}

class _PembayaranScreenState extends State<PembayaranScreen> {
  static const Color bg = Color(0xFFFFFAF4);
  static const Color orange = Color(0xFFF27A00);
  static const Color textDark = Color(0xFF2D2925);
  static const Color textGrey = Color(0xFF7C746D);

  WebViewController? controller;

  bool isLoading = true;
  bool hasError = false;
  String errorMessage = '';

  // ============================================================
  // WEBVIEW_FLUTTER HANYA RESMI DIDUKUNG DI ANDROID, iOS, & macOS.
  // Di Windows/Linux, WebViewWidget akan tampil KOSONG karena
  // memang tidak ada implementasi platform untuk itu.
  // ============================================================
  bool get _isWebViewSupported {
    if (kIsWeb) return true;

    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  @override
  void initState() {
    super.initState();

    if (widget.snapUrl.trim().isEmpty) {
      hasError = true;
      isLoading = false;
      errorMessage = tr(
        'Link pembayaran tidak ditemukan.',
        'Payment link not found.',
      );
      return;
    }

    if (!_isWebViewSupported) {
      // Platform tidak didukung (mis. Windows/Linux desktop).
      // Tidak perlu inisialisasi WebViewController sama sekali.
      isLoading = false;
      return;
    }

    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              isLoading = true;
              hasError = false;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() {
              isLoading = false;
            });
          },
          onWebResourceError: (error) {
            debugPrint('PEMBAYARAN WEBVIEW ERROR: ${error.description}');

            if (!mounted) return;

            setState(() {
              isLoading = false;
              hasError = true;
              errorMessage = tr(
                'Gagal memuat halaman pembayaran. Periksa koneksi internet Anda.',
                'Failed to load the payment page. Check your internet connection.',
              );
            });
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.snapUrl));
  }

  Future<void> _openInBrowser() async {
    final uri = Uri.tryParse(widget.snapUrl);

    if (uri == null) {
      return;
    }

    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Gagal membuka browser: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Gagal membuka link pembayaran.',
              'Failed to open the payment link.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,

      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          tr('Pembayaran', 'Payment'),
          style: const TextStyle(fontWeight: FontWeight.w800, color: textDark),
        ),
      ),

      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    // --------------------------------------------------------
    // URL KOSONG
    // --------------------------------------------------------
    if (hasError && controller == null && widget.snapUrl.trim().isEmpty) {
      return _errorState(
        icon: Icons.link_off_rounded,
        message: errorMessage,
        showOpenBrowser: false,
      );
    }

    // --------------------------------------------------------
    // PLATFORM TIDAK DIDUKUNG WEBVIEW (mis. Windows/Linux)
    // --------------------------------------------------------
    if (!_isWebViewSupported) {
      return _errorState(
        icon: Icons.desktop_windows_rounded,
        title: tr('Tidak Bisa Ditampilkan di Sini', 'Cannot Be Displayed Here'),
        message: tr(
          'Halaman pembayaran belum bisa ditampilkan langsung di aplikasi '
              'desktop ini. Silakan lanjutkan pembayaran melalui browser.',
          'The payment page cannot be displayed directly in this desktop app yet. Please continue the payment in your browser.',
        ),
        showOpenBrowser: true,
      );
    }

    // --------------------------------------------------------
    // GAGAL MEMUAT (mis. tidak ada internet)
    // --------------------------------------------------------
    if (hasError) {
      return _errorState(
        icon: Icons.wifi_off_rounded,
        message: errorMessage,
        showOpenBrowser: true,
        onRetry: () {
          setState(() {
            hasError = false;
            isLoading = true;
          });
          controller?.reload();
        },
      );
    }

    // --------------------------------------------------------
    // WEBVIEW NORMAL
    // --------------------------------------------------------
    return Stack(
      children: [
        if (controller != null) WebViewWidget(controller: controller!),

        if (isLoading)
          Container(
            color: bg,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: orange),
                  const SizedBox(height: 16),
                  Text(
                    tr(
                      'Memuat halaman pembayaran...',
                      'Loading payment page...',
                    ),
                    style: const TextStyle(color: textGrey, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _errorState({
    required IconData icon,
    required String message,
    String? title,
    bool showOpenBrowser = false,
    VoidCallback? onRetry,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: orange.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: orange, size: 38),
            ),

            const SizedBox(height: 20),

            Text(
              title ?? tr('Terjadi Kendala', 'Something Went Wrong'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: textDark,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: textGrey,
                fontSize: 13,
                height: 1.5,
              ),
            ),

            const SizedBox(height: 24),

            if (showOpenBrowser)
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  onPressed: _openInBrowser,
                  style: FilledButton.styleFrom(
                    backgroundColor: orange,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text(
                    tr('Buka di Browser', 'Open in Browser'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),

            if (onRetry != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  onPressed: onRetry,
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: orange.withValues(alpha: 0.4)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    tr('Coba Lagi', 'Try Again'),
                    style: const TextStyle(
                      color: orange,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
