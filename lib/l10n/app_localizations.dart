import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    final result = Localizations.of<AppLocalizations>(
      context,
      AppLocalizations,
    );

    assert(result != null, 'No AppLocalizations found in context');

    return result!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  String translate(String key, {Map<String, String>? args}) {
    final lang =
        _localizedValues[locale.languageCode] ?? _localizedValues['id']!;

    var value = lang[key] ?? key;

    if (args != null) {
      args.forEach((key, valueArg) {
        value = value.replaceAll('{$key}', valueArg);
      });
    }

    return value;
  }

  static const Map<String, Map<String, String>> _localizedValues = {
    // ============================================================
    // INDONESIA
    // ============================================================
    'id': {
      'appTitle': 'Katalog Disbud',

      'homeEtalase': 'ETALASE SENI',

      'homeAndBudaya': '& BUDAYA JAKARTA',

      'heroSubtitle': 'Temukan cerita,\nkarya & pelaku seni.',

      'heroDesc':
          'Jelajahi sanggar, pemusik, komunitas dan kegiatan budaya Jakarta.',

      'exploreNow': 'Jelajahi Sekarang',

      'searchHintHome': 'Cari sanggar, pemusik, event...',

      'searchHintSanggar': 'Cari sanggar berdasarkan nama...',

      'searchHintPemusik': 'Cari pemusik berdasarkan nama...',

      'sanggarTitle': 'Sanggar Seni',

      'pemusikTitle': 'Pemusik',

      'resultsFor': 'Hasil untuk "{query}"',

      'sanggarLabel': 'Sanggar',

      'pemusikLabel': 'Pemusik',

      'homeLabel': 'Beranda',

      'profileLabel': 'Profil',

      'noResultsSanggar': 'Tidak ada sanggar yang ditemukan.',

      'noResultsPemusik': 'Tidak ada pemusik yang ditemukan.',

      'noDataSanggar': 'Belum ada data sanggar',

      'noDataPemusik': 'Belum ada data pemusik',

      'searchFail': 'Gagal mengambil hasil pencarian',

      'searchButton': 'Cari',

      'searchSeeAll': 'Lihat semua hasil untuk "{query}"',

      'searchNoSuggestions': 'Tidak ada saran untuk "{query}"',

      'searchSuggestFail': 'Saran tidak dapat dimuat',

      'failedLoadPemusik': 'Gagal mengambil data pemusik',

      'searchNoQuery': 'Silakan ketik kata kunci pencarian',

      'searchQuickFind': 'Cari cepat',

      'gradeLabel': 'Grade',

      // Baris info kartu katalog: "★ 4.7 | 12 terjual • Jakarta Selatan".
      'cardReviews': '{n} ulasan',
      'cardNoReviews': 'Belum ada ulasan',
      'cardSold': '{n} terjual',

      'community': 'Komunitas',

      'solo': 'Solo',

      'language_indonesia': 'Bahasa Indonesia',

      'language_english': 'Bahasa Inggris',

      'exploreTitle': 'Jelajahi',

      'exploreSubtitle': 'Temukan berbagai seni dan budaya Jakarta',

      'featuredStudiosTitle': 'Sanggar Unggulan',

      'featuredStudiosSubtitle': 'Kenali sanggar seni di Jakarta',

      'seeAll': 'Lihat semua',

      'studioTypeDance': 'Sanggar Tari',

      'searchResultsTitle': 'Hasil Pencarian',

      'eventLabel': 'Event',

      'notLoggedIn': 'Belum login',

      'loginUser': 'Login Pengguna',

      'loginAdmin': 'Login Admin',

      'alreadyLoggedIn': 'Kamu sudah login.',

      'logout': 'Keluar',

      'tabSolo': 'Pemusik Solo',

      'tabCommunity': 'Komunitas',

      // HOME
      'homeExploreTitle': 'Jelajahi',

      'homeExploreSubtitle': 'Temukan berbagai seni dan budaya Jakarta',

      'homeHeaderSubtitle': 'Temukan seni dan budaya Jakarta',

      'homeSearchPlaceholder': 'Cari sanggar, pemusik, atau komunitas...',

      'selectedMusicians': 'Pemusik Pilihan',

      'selectedMusiciansSubtitle': 'Kenali pemusik dan seniman musik Jakarta',

      'categoryStudio': 'Sanggar',

      'categoryMusician': 'Pemusik',

      'categoryCommunity': 'Komunitas',

      'categoryEvent': 'Event',

      'categoryBooking': 'Booking',

      'categoryPesan': 'Pesan',

      'bannerLabel': 'ETALASE BUDAYA',

      'bannerStudioTitle': 'Kenali Seni Jakarta',

      'bannerStudioSubtitle': 'Temukan sanggar seni terbaik di sekitarmu',

      'bannerMusicianTitle': 'Temukan Para Pemusik',

      'bannerMusicianSubtitle': 'Kenali pemusik dan seniman musik Jakarta',

      'bannerCultureTitle': 'Jelajahi Budaya',

      'bannerCultureSubtitle': 'Satu aplikasi untuk mengenal budaya Jakarta',

      'failedLoadStudio': 'Gagal memuat sanggar',

      'emptyStudio': 'Belum ada data sanggar',

      'failedLoadMusician': 'Gagal memuat pemusik',

      'emptyMusician': 'Belum ada data pemusik',

      // KOMUNITAS (HOME)
      'communityTitle': 'Komunitas Musik',

      'communitySubtitle': 'Komunitas musik dan seni budaya Jakarta',

      'failedLoadCommunity': 'Gagal memuat komunitas',

      'emptyCommunity': 'Belum ada komunitas unggulan',

      'communityLeader': 'Ketua: {name}',

      'communityFoundedYear': 'Berdiri {year}',

      'communityMembersCount': '{count} anggota',

      'noResultsCommunity': 'Tidak ada komunitas.',

      // DEFAULT / FALLBACK NAMES
      'defaultStudioName': 'Sanggar',

      'defaultMusicianName': 'Pemusik',

      'defaultCommunityName': 'Komunitas',
      'featured': 'Unggulan',
      'members': 'anggota',
      'cartTitle': 'Keranjang Saya',
      'cartSummaryLabel': 'Belanja kamu',
      'cartEmpty': 'Keranjang kamu masih kosong',
      'cartEmptyHint': 'Pilih paket tarian dari sanggar favoritmu',
      'items': 'item',
      'packageLabel': 'Paket',
      'danceLabel': 'Tarian',
      'quantityLabel': 'Qty',
      'subtotalLabel': 'Subtotal',
      'totalLabel': 'Total',
      'checkout': 'Checkout',
      'manageDancePackages': 'Kelola Paket Tarian',
      'managePackagesHint': 'Atur harga paket 1/2/3 tarian per sanggar',
      'managePackagesProgress':
          '{complete} dari {total} sanggar sudah lengkap mengatur paket',
      'statusComplete': 'Lengkap',
      'statusNotSet': 'Belum diatur',
      'activePackages': 'paket aktif',
      'studioDetailTitle': 'Detail Sanggar',
      'checkScheduleRent': 'Cek Jadwal & Sewa',
      'orderDancePackage': 'Pesan Paket Tarian',
      'aboutStudioTitle': 'Tentang Sanggar',
      'studioAddressTitle': 'Alamat Sanggar',
      'studioServicesTitle': 'Layanan Sanggar',
      'featuredDancesTitle': 'Tari Unggulan',
      'achievementsTitle': 'Prestasi & Penghargaan',
      'galleryTitle': 'Galeri',
      'contactTitle': 'Kontak',
      'noDescription': 'Tidak ada deskripsi.',
      'noServices': 'Belum ada layanan.',
      'noFeaturedDances': 'Belum ada data tari unggulan.',
      'noAchievements': 'Belum ada data prestasi.',
      'achievement': 'Prestasi',
      'biography': 'Biografi',
      'address': 'Alamat',
      'whatsappContact': 'Kontak WhatsApp',
      'musicGenre': 'Genre Musik',
      'musicalInstruments': 'Alat Musik',
      'services': 'Layanan',
      'chooseMusicalInstrument':
          'Pilih alat musik yang ingin dimainkan oleh pemusik ini.',

      // PROFILE
      'profileTitle': 'Akun Saya',

      'customer': 'Pelanggan',

      'noEmail': 'Belum ada email',

      'orders': 'Pesanan',

      'bookings': 'Booking',

      'favorites': 'Favorit',

      'myActivity': 'Aktivitas Saya',

      'myBookings': 'Booking Saya',

      'myBookingsSubtitle': 'Lihat dan pantau pemesanan sanggar',

      'orderHistory': 'Riwayat Pesanan',

      'orderHistorySubtitle': 'Lihat semua riwayat transaksi',

      'favoriteStudios': 'Sanggar Favorit',

      'favoriteStudiosSubtitle': 'Sanggar yang kamu simpan',

      'favoriteMusicians': 'Pemusik Favorit',

      'favoriteMusiciansSubtitle': 'Pemusik solo & komunitas yang kamu simpan',

      'favoriteMusiciansTitle': 'Pemusik Favorit',

      'settings': 'Pengaturan',

      'editProfile': 'Edit Profil',

      'editProfileSubtitle': 'Ubah nama dan informasi akun',

      'notifications': 'Notifikasi',

      'notificationsSubtitle': 'Atur pemberitahuan aplikasi',

      'language': 'Bahasa',

      'languageSubtitle': 'Pilih bahasa aplikasi',

      'logoutAccount': 'Keluar dari Akun',

      'logoutConfirmTitle': 'Keluar dari akun?',

      'logoutConfirmMessage': 'Kamu harus login kembali untuk mengakses akun.',

      'cancel': 'Batal',

      'logoutFailed': 'Gagal keluar dari akun.',

      // LANGUAGE
      'languageTitle': 'Pilih Bahasa',

      'languageIndonesian': 'Bahasa Indonesia',

      'languageEnglish': 'English',

      'languageChanged': 'Bahasa berhasil diubah.',

      // EDIT PROFILE
      'editProfileTitle': 'Edit Profil',

      'name': 'Nama',

      'nameHint': 'Masukkan nama',

      'save': 'Simpan',

      'profileUpdated': 'Profil berhasil diperbarui.',

      'profileUpdateFailed': 'Gagal memperbarui profil.',

      'nameRequired': 'Nama tidak boleh kosong.',

      // NOTIFICATION
      'notificationTitle': 'Notifikasi',

      'notificationBooking': 'Notifikasi Booking',

      'notificationBookingSubtitle':
          'Terima pemberitahuan mengenai booking kamu',

      'notificationPromo': 'Promosi & Informasi',

      'notificationPromoSubtitle': 'Dapatkan informasi dan promosi terbaru',

      'notificationEmpty': 'Belum ada notifikasi.',

      // BOOKING
      'bookingTitle': 'Booking Saya',

      'bookingLoginRequired': 'Silakan login terlebih dahulu.',

      'bookingLoadFailed': 'Gagal memuat booking.',

      'bookingEmpty': 'Belum ada booking',

      'bookingEmptySubtitle':
          'Booking sanggar yang kamu lakukan akan tampil di sini.',

      'bookingWaiting': 'Menunggu Konfirmasi',

      'bookingConfirmed': 'Dikonfirmasi',

      'bookingApproved': 'Disetujui',

      'bookingRejected': 'Ditolak',

      'bookingCancelled': 'Dibatalkan',

      'bookingCompleted': 'Selesai',

      'bookingDate': 'Tanggal',

      'bookingTime': 'Waktu',

      'bookingPackage': 'Paket',

      'bookingPrice': 'Harga',

      // ORDER
      'orderHistoryTitle': 'Riwayat Pesanan',

      'orderEmpty': 'Belum ada pesanan',

      'orderEmptySubtitle': 'Riwayat transaksi kamu akan tampil di sini.',

      // FAVORITE
      'favoriteTitle': 'Sanggar Favorit',

      'favoriteEmpty': 'Belum ada sanggar favorit',

      'favoriteEmptySubtitle':
          'Simpan sanggar favoritmu agar mudah ditemukan kembali.',
    },

    // ============================================================
    // ENGLISH
    // ============================================================
    'en': {
      'appTitle': 'Katalog Disbud',

      'homeEtalase': 'ART SHOWCASE',

      'homeAndBudaya': '& CULTURE JAKARTA',

      'heroSubtitle': 'Discover stories,\nworks & artists.',

      'heroDesc':
          'Explore studios, musicians, communities and cultural activities in Jakarta.',

      'exploreNow': 'Explore Now',

      'searchHintHome': 'Search studios, musicians, events...',

      'searchHintSanggar': 'Search studios by name...',

      'searchHintPemusik': 'Search musicians by name...',

      'sanggarTitle': 'Art Studios',

      'pemusikTitle': 'Musicians',

      'resultsFor': 'Results for "{query}"',

      'sanggarLabel': 'Studios',

      'pemusikLabel': 'Musicians',

      'homeLabel': 'Home',

      'profileLabel': 'Profile',

      'noResultsSanggar': 'No studios found.',

      'noResultsPemusik': 'No musicians found.',

      'noDataSanggar': 'No studio data yet',

      'noDataPemusik': 'No musician data yet',

      'searchFail': 'Failed to fetch search results',

      'searchButton': 'Search',

      'searchSeeAll': 'See all results for "{query}"',

      'searchNoSuggestions': 'No suggestions for "{query}"',

      'searchSuggestFail': 'Suggestions could not be loaded',

      'failedLoadPemusik': 'Failed to load musicians',

      'searchNoQuery': 'Please enter a search keyword',

      'searchQuickFind': 'Quick search',

      'gradeLabel': 'Grade',

      'cardReviews': '{n} reviews',
      'cardNoReviews': 'No reviews yet',
      'cardSold': '{n} sold',

      'community': 'Community',

      'solo': 'Solo',

      'language_indonesia': 'Indonesian',

      'language_english': 'English',

      'exploreTitle': 'Explore',

      'exploreSubtitle': 'Discover various arts and culture',

      'featuredStudiosTitle': 'Featured Studios',

      'featuredStudiosSubtitle': 'Discover art studios in Jakarta',

      'seeAll': 'See all',

      'studioTypeDance': 'Dance Studio',

      'searchResultsTitle': 'Search Results',

      'eventLabel': 'Event',

      'notLoggedIn': 'Not logged in',

      'loginUser': 'User Login',

      'loginAdmin': 'Admin Login',

      'alreadyLoggedIn': 'You are logged in.',

      'logout': 'Logout',

      'tabSolo': 'Solo Musicians',

      'tabCommunity': 'Community',

      // HOME
      'homeExploreTitle': 'Explore',

      'homeExploreSubtitle': 'Discover various arts and culture in Jakarta',

      'homeHeaderSubtitle': 'Discover arts and culture in Jakarta',

      'homeSearchPlaceholder': 'Search studios, musicians, or communities...',

      'selectedMusicians': 'Featured Musicians',

      'selectedMusiciansSubtitle':
          'Meet musicians and music artists in Jakarta',

      'categoryStudio': 'Studios',

      'categoryMusician': 'Musicians',

      'categoryCommunity': 'Community',

      'categoryEvent': 'Events',

      'categoryBooking': 'Booking',

      'categoryPesan': 'Message',

      'bannerLabel': 'CULTURE SHOWCASE',

      'bannerStudioTitle': 'Discover Jakarta Arts',

      'bannerStudioSubtitle': 'Find the best art studios around you',

      'bannerMusicianTitle': 'Discover Musicians',

      'bannerMusicianSubtitle': 'Meet musicians and music artists in Jakarta',

      'bannerCultureTitle': 'Explore Culture',

      'bannerCultureSubtitle': 'One app to discover Jakarta culture',

      'failedLoadStudio': 'Failed to load studios',

      'emptyStudio': 'No studio data yet',

      'failedLoadMusician': 'Failed to load musicians',

      'emptyMusician': 'No musician data yet',

      // COMMUNITY (HOME)
      'communityTitle': 'Music Community',

      'communitySubtitle': 'Music and arts communities in Jakarta',

      'failedLoadCommunity': 'Failed to load communities',

      'emptyCommunity': 'No featured communities yet',

      'communityLeader': 'Led by {name}',

      'communityFoundedYear': 'Founded {year}',

      'communityMembersCount': '{count} members',

      'noResultsCommunity': 'No communities found.',

      // DEFAULT / FALLBACK NAMES
      'defaultStudioName': 'Studio',

      'defaultMusicianName': 'Musician',

      'defaultCommunityName': 'Community',
      'featured': 'Featured',
      'members': 'members',
      'cartTitle': 'My Cart',
      'cartSummaryLabel': 'Your shopping summary',
      'cartEmpty': 'Your cart is empty',
      'cartEmptyHint': 'Choose a dance package from your favorite studio',
      'items': 'items',
      'packageLabel': 'Package',
      'danceLabel': 'Dance',
      'quantityLabel': 'Qty',
      'subtotalLabel': 'Subtotal',
      'totalLabel': 'Total',
      'checkout': 'Checkout',
      'manageDancePackages': 'Manage Dance Packages',
      'managePackagesHint': 'Set prices for 1/2/3-dance packages per studio',
      'managePackagesProgress':
          '{complete} of {total} studios have complete packages',
      'statusComplete': 'Complete',
      'statusNotSet': 'Not set',
      'activePackages': 'active packages',
      'studioDetailTitle': 'Studio Details',
      'checkScheduleRent': 'Check Schedule & Rental',
      'orderDancePackage': 'Order Dance Package',
      'aboutStudioTitle': 'About the Studio',
      'studioAddressTitle': 'Studio Address',
      'studioServicesTitle': 'Studio Services',
      'featuredDancesTitle': 'Featured Dances',
      'achievementsTitle': 'Achievements & Awards',
      'galleryTitle': 'Gallery',
      'contactTitle': 'Contact',
      'noDescription': 'No description available.',
      'noServices': 'No services available.',
      'noFeaturedDances': 'No featured dances yet.',
      'noAchievements': 'No achievements yet.',
      'achievement': 'Achievement',
      'biography': 'Biography',
      'address': 'Address',
      'whatsappContact': 'WhatsApp Contact',
      'musicGenre': 'Music Genre',
      'musicalInstruments': 'Musical Instruments',
      'services': 'Services',
      'chooseMusicalInstrument':
          'Choose the musical instrument this musician performs.',

      // PROFILE
      'profileTitle': 'My Account',

      'customer': 'Customer',

      'noEmail': 'No email available',

      'orders': 'Orders',

      'bookings': 'Bookings',

      'favorites': 'Favorites',

      'myActivity': 'My Activity',

      'myBookings': 'My Bookings',

      'myBookingsSubtitle': 'View and track your studio bookings',

      'orderHistory': 'Order History',

      'orderHistorySubtitle': 'View all transaction history',

      'favoriteStudios': 'Favorite Studios',

      'favoriteStudiosSubtitle': 'Studios you have saved',

      'favoriteMusicians': 'Favorite Musicians',

      'favoriteMusiciansSubtitle': 'Solo musicians & communities you saved',

      'favoriteMusiciansTitle': 'Favorite Musicians',

      'settings': 'Settings',

      'editProfile': 'Edit Profile',

      'editProfileSubtitle': 'Change your name and account information',

      'notifications': 'Notifications',

      'notificationsSubtitle': 'Manage app notifications',

      'language': 'Language',

      'languageSubtitle': 'Choose your app language',

      'logoutAccount': 'Log Out',

      'logoutConfirmTitle': 'Log out of account?',

      'logoutConfirmMessage':
          'You will need to log in again to access your account.',

      'cancel': 'Cancel',

      'logoutFailed': 'Failed to log out.',

      // LANGUAGE
      'languageTitle': 'Choose Language',

      'languageIndonesian': 'Indonesian',

      'languageEnglish': 'English',

      'languageChanged': 'Language changed successfully.',

      // EDIT PROFILE
      'editProfileTitle': 'Edit Profile',

      'name': 'Name',

      'nameHint': 'Enter your name',

      'save': 'Save',

      'profileUpdated': 'Profile updated successfully.',

      'profileUpdateFailed': 'Failed to update profile.',

      'nameRequired': 'Name cannot be empty.',

      // NOTIFICATION
      'notificationTitle': 'Notifications',

      'notificationBooking': 'Booking Notifications',

      'notificationBookingSubtitle':
          'Receive notifications about your bookings',

      'notificationPromo': 'Promotions & Information',

      'notificationPromoSubtitle': 'Get the latest information and promotions',

      'notificationEmpty': 'No notifications yet.',

      // BOOKING
      'bookingTitle': 'My Bookings',

      'bookingLoginRequired': 'Please log in first.',

      'bookingLoadFailed': 'Failed to load bookings.',

      'bookingEmpty': 'No bookings yet',

      'bookingEmptySubtitle': 'Your studio bookings will appear here.',

      'bookingWaiting': 'Pending Confirmation',

      'bookingConfirmed': 'Confirmed',

      'bookingApproved': 'Approved',

      'bookingRejected': 'Rejected',

      'bookingCancelled': 'Cancelled',

      'bookingCompleted': 'Completed',

      'bookingDate': 'Date',

      'bookingTime': 'Time',

      'bookingPackage': 'Package',

      'bookingPrice': 'Price',

      // ORDER
      'orderHistoryTitle': 'Order History',

      'orderEmpty': 'No orders yet',

      'orderEmptySubtitle': 'Your transaction history will appear here.',

      // FAVORITE
      'favoriteTitle': 'Favorite Studios',

      'favoriteEmpty': 'No favorite studios yet',

      'favoriteEmptySubtitle':
          'Save your favorite studios so you can easily find them again.',
    },
  };
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return ['id', 'en'].contains(locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(AppLocalizations(locale));
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) {
    return false;
  }
}
