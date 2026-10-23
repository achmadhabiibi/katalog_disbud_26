import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../l10n/localized_text.dart';
import '../widgets/rute_ringan.dart';
import '../utils/pesan_galat.dart';

class PickedLocation {
  final String address;
  final double latitude;
  final double longitude;

  const PickedLocation({
    required this.address,
    required this.latitude,
    required this.longitude,
  });
}

class LocationPickerScreen extends StatefulWidget {
  final String? initialAddress;
  final double? initialLatitude;
  final double? initialLongitude;

  const LocationPickerScreen({
    super.key,
    this.initialAddress,
    this.initialLatitude,
    this.initialLongitude,
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen>
    with SingleTickerProviderStateMixin {
  // ── Luxury Theme Palette ──
  static const Color _accent = Color(0xFFFF7A00);
  static const Color _accentDark = Color(0xFFE06500);
  static const Color _surface = Colors.white;
  static const Color _textDark = Color(0xFF1E2022);
  static const Color _textMuted = Color(0xFF8E959E);
  static const LatLng _defaultCenter = LatLng(-6.200000, 106.816666);

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final MapController _mapController = MapController();
  final FocusNode _searchFocus = FocusNode();

  late LatLng _position;
  bool _mapReady = false;
  bool _loading = false;
  bool _searching = false;
  // Status geser peta: hanya pin yang mendengarkan (ValueListenableBuilder),
  // jadi awal/akhir geser tidak membangun ulang seluruh layar & peta.
  final ValueNotifier<bool> _sedangGeser = ValueNotifier<bool>(false);
  bool get _isPanning => _sedangGeser.value;
  // Status reverse-geocoding: hanya indikator kecil di kartu alamat yang
  // mendengarkan; hasilnya langsung ke controller (TextField membangun
  // ulang dirinya sendiri). Tidak ada setState seluruh layar per geser.
  final ValueNotifier<bool> _memuatAlamat = ValueNotifier<bool>(false);

  List<Map<String, dynamic>> _searchResults = [];
  bool _showResults = false;

  /// Posisi GPS terakhir pengguna (tanpa meminta izin baru): pusat bias
  /// pencarian. null = belum diketahui, bias memakai titik peta.
  LatLng? _gps;

  /// Titik acuan "dekat saya" untuk pencarian.
  LatLng get _titikBias => _gps ?? _position;

  DateTime? _lastNominatimRequest;
  Timer? _autocompleteTimer;
  Timer? _geocodeDebounce;

  // Peta baru dipasang sesudah transisi masuk tuntas: menyiapkan
  // FlutterMap dan memuat tile di tengah animasi geser membuat frame
  // transisi tersendat. Selama itu tampil latar polos (satu ColoredBox).
  bool _petaDipasang = false;
  bool _menungguTransisi = false;

  @override
  void initState() {
    super.initState();

    final lat = widget.initialLatitude;
    final lng = widget.initialLongitude;

    if (lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180) {
      _position = LatLng(lat, lng);
      // Peta tetap di titik tersimpan; GPS hanya untuk bias pencarian.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _initLocationQuietly(pindahkanPeta: false);
      });
    } else {
      _position = _defaultCenter;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _initLocationQuietly();
      });
    }

    final initialAddress = widget.initialAddress?.trim() ?? '';
    _searchController.text = initialAddress;
    _addressController.text = initialAddress;

    _searchFocus.addListener(() {
      if (_searchFocus.hasFocus) {
        setState(() => _showResults = true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_menungguTransisi) return;
    _menungguTransisi = true;
    tungguTransisiMasuk(context).then((_) {
      if (mounted) setState(() => _petaDipasang = true);
    });
  }

  /// Posisi terakhir yang diketahui, hanya bila izin lokasi sudah ada
  /// (tidak memunculkan dialog izin). [pindahkanPeta] false: hanya
  /// mengisi [_gps] untuk bias pencarian.
  Future<void> _initLocationQuietly({bool pindahkanPeta = true}) async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return;
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.always ||
          perm == LocationPermission.whileInUse) {
        final pos = await Geolocator.getLastKnownPosition();
        if (pos != null && mounted) {
          final pt = LatLng(pos.latitude, pos.longitude);
          _gps = pt;
          if (!pindahkanPeta) return;
          _position = pt;
          if (_mapReady) {
            _mapController.move(pt, 16);
          }
          _scheduleReverseGeocode(pt);
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _autocompleteTimer?.cancel();
    _geocodeDebounce?.cancel();
    _searchController.dispose();
    _addressController.dispose();
    _searchFocus.dispose();
    _sedangGeser.dispose();
    _memuatAlamat.dispose();
    super.dispose();
  }

  // ── Smart Indonesian Query Decomposition ──

  String _extractRtRw(String query) {
    final match = RegExp(
      r'\b(rt\s*\.?\s*\d+(\s*/\s*rw\s*\.?\s*\d+)?|rw\s*\.?\s*\d+|no\s*\.?\s*\d+)\b',
      caseSensitive: false,
    ).firstMatch(query);
    return match?.group(0)?.toUpperCase().trim() ?? '';
  }

  /// [longgar]: ikut buang kata POI umum (warkop, toko, ...). Hanya untuk
  /// cari penuh sebagai upaya terakhir: tanpa kata itu "warkop kresek"
  /// menjadi "kresek" dan yang muncul wilayah luas (Kresek, Kab.
  /// Tangerang), bukan tempatnya.
  List<String> _generateQueryVariations(
    String rawQuery, {
    bool longgar = false,
  }) {
    final query = rawQuery.trim();
    if (query.isEmpty) return [];

    final variations = <String>[];
    void add(String q) {
      final clean = q.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (clean.length >= 2 && !variations.contains(clean)) {
        variations.add(clean);
      }
    }

    add(query);

    // 1. Strip RT / RW / No / Blok
    final strippedRtRw = query
        .replaceAll(RegExp(r'\brt\s*\.?\s*\d+\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\brw\s*\.?\s*\d+\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\bno\s*\.?\s*\d+\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\bblok\s*\.?\s*\w+\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (strippedRtRw.isNotEmpty) add(strippedRtRw);

    // 2. Expand common Indonesian address abbreviations
    final expanded = strippedRtRw
        .replaceAll(RegExp(r'\b(jl|jln)\.?\b', caseSensitive: false), 'jalan')
        .replaceAll(RegExp(r'\bkp\.?\b', caseSensitive: false), 'kampung')
        .replaceAll(RegExp(r'\bgg\.?\b', caseSensitive: false), 'gang')
        .replaceAll(RegExp(r'\bkomp\.?\b', caseSensitive: false), 'komplek')
        .replaceAll(RegExp(r'\bkel\.?\b', caseSensitive: false), 'kelurahan')
        .replaceAll(RegExp(r'\bkec\.?\b', caseSensitive: false), 'kecamatan')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (expanded.isNotEmpty) add(expanded);

    // 3. Remove road & place type prefixes
    final withoutJalan = expanded
        .replaceAll(
          RegExp(r'^(jalan|gang|lorong)\s+', caseSensitive: false),
          '',
        )
        .trim();
    if (withoutJalan.isNotEmpty) add(withoutJalan);

    final withoutKampung = withoutJalan
        .replaceAll(
          RegExp(
            r'^(kampung|desa|kelurahan|kecamatan)\s+',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (withoutKampung.isNotEmpty) add(withoutKampung);

    if (!longgar) return variations;

    // 4. Strip generic POI words (warkop, warung kopi, cafe, dll.)
    final withoutPoi = strippedRtRw
        .replaceAll(
          RegExp(
            r'\b(warkop|warung kopi|warung|cafe|kafe|kopi|kedai|toko|masjid|mushola|musholla|gedung|hotel)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (withoutPoi.isNotEmpty) {
      add(withoutPoi);
      add('jalan $withoutPoi');
    }

    return variations;
  }

  // ── Address formatting ──

  String _formatAddress(Map<String, dynamic>? address) {
    if (address == null) return '';

    final parts = <String>[];
    void add(dynamic value) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty && !parts.contains(text)) {
        parts.add(text);
      }
    }

    final houseNumber = address['house_number']?.toString().trim() ?? '';
    final road =
        (address['road'] ??
                address['pedestrian'] ??
                address['footway'] ??
                address['street'] ??
                address['path'])
            ?.toString()
            .trim() ??
        '';

    if (houseNumber.isNotEmpty && road.isNotEmpty) {
      add('$road No. $houseNumber');
    } else if (road.isNotEmpty) {
      add(road);
    }

    // Dari yang paling rinci: lingkungan, kelurahan / desa, kecamatan,
    // kota / kabupaten, provinsi. Negara tidak ditulis (selalu Indonesia).
    add(address['neighbourhood'] ?? address['residential']);
    add(address['quarter']);
    add(address['village'] ?? address['hamlet']);
    add(address['suburb']);
    add(address['town']);
    add(address['city_district'] ?? address['district']);
    add(address['city'] ?? address['municipality']);
    add(address['county']);
    add(address['state']);
    add(address['postcode']);

    return parts.join(', ');
  }

  // ── Debounced Reverse Geocode (Lightweight & Smooth) ──

  void _scheduleReverseGeocode(LatLng point) {
    _geocodeDebounce?.cancel();
    _geocodeDebounce = Timer(const Duration(milliseconds: 400), () {
      _reverseGeocode(point);
    });
  }

  Future<void> _respectNominatimRateLimit() async {
    final last = _lastNominatimRequest;
    if (last != null) {
      final elapsed = DateTime.now().difference(last);
      if (elapsed.inMilliseconds < 1000) {
        await Future<void>.delayed(
          Duration(milliseconds: 1000 - elapsed.inMilliseconds),
        );
      }
    }
    _lastNominatimRequest = DateTime.now();
  }

  Future<String?> _reverseGeocode(LatLng point) async {
    if (!mounted) return null;
    _memuatAlamat.value = true;

    final languageCode = mounted
        ? Localizations.localeOf(context).languageCode
        : 'id';
    try {
      await _respectNominatimRateLimit();
      final uri =
          Uri.https('nominatim.openstreetmap.org', '/reverse', <String, String>{
            'format': 'jsonv2',
            'lat': point.latitude.toString(),
            'lon': point.longitude.toString(),
            'zoom': '18',
            'addressdetails': '1',
            'accept-language': languageCode,
          });

      final response = await http
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'KatalogDisbud/1.0 (Flutter app)',
            },
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) return null;

      final address = _formatAddress(
        data['address'] is Map<String, dynamic>
            ? data['address'] as Map<String, dynamic>
            : null,
      );

      final displayName = data['display_name']?.toString().trim() ?? '';
      final result = address.isNotEmpty ? address : displayName;

      if (result.isNotEmpty && mounted) {
        _addressController.text = result;
      }

      return result.isEmpty ? null : result;
    } catch (_) {
      return null;
    } finally {
      if (mounted) _memuatAlamat.value = false;
    }
  }

  // ── Photon Search (Fast & Lightweight) ──

  Map<String, dynamic>? _photonToResult(Map<String, dynamic> feature) {
    final geometry = feature['geometry'];
    final properties = feature['properties'];
    if (geometry is! Map<String, dynamic> ||
        properties is! Map<String, dynamic>) {
      return null;
    }

    final coordinates = geometry['coordinates'];
    if (coordinates is! List || coordinates.length < 2) return null;

    final lng = (coordinates[0] as num?)?.toDouble();
    final lat = (coordinates[1] as num?)?.toDouble();
    if (lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      return null;
    }

    String value(String key) => properties[key]?.toString().trim() ?? '';

    // Pengaman kedua selain bbox: hanya hasil di Indonesia.
    final kodeNegara = value('countrycode').toUpperCase();
    if (kodeNegara.isNotEmpty && kodeNegara != 'ID') return null;

    var name = value('name');
    final street = value('street');
    final housenumber = value('housenumber');
    final locality = value('locality');
    final neighbourhood = value('neighbourhood');
    final village = value('village');
    final district = value('district');
    final suburb = value('suburb');
    final city = value('city');
    final county = value('county');
    final state = value('state');

    if (name.isEmpty) {
      if (housenumber.isNotEmpty && street.isNotEmpty) {
        name = '$street No. $housenumber';
      } else if (street.isNotEmpty) {
        name = street;
      } else if (village.isNotEmpty) {
        name = village;
      } else if (locality.isNotEmpty) {
        name = locality;
      } else if (district.isNotEmpty) {
        name = district;
      } else if (city.isNotEmpty) {
        name = city;
      }
    }

    final addressParts = <String>[];
    void add(String val) {
      if (val.isNotEmpty && !addressParts.contains(val)) {
        addressParts.add(val);
      }
    }

    // Dari yang paling rinci: jalan, kelurahan / lingkungan, kecamatan,
    // kota / kabupaten, provinsi. Nama negara tidak perlu (selalu
    // Indonesia).
    if (housenumber.isNotEmpty && street.isNotEmpty) {
      add('$street No. $housenumber');
    } else {
      add(street);
    }
    add(locality);
    add(neighbourhood);
    add(village);
    add(district);
    add(suburb);
    add(city);
    add(county);
    add(state);
    addressParts.remove(name);

    final address = addressParts.join(', ');

    return <String, dynamic>{
      'source': 'photon',
      'tingkat': _tingkatPhoton(value('type'), value('osm_key')),
      'name': name,
      'display_name': address.isNotEmpty ? address : name,
      'formatted_address': address,
      'lat': lat.toString(),
      'lon': lng.toString(),
    };
  }

  /// Kerincian hasil: 3 tempat / bangunan / alamat rumah, 2 jalan,
  /// 1 kelurahan / kecamatan, 0 kota / kabupaten / provinsi.
  static int _tingkatPhoton(String type, String osmKey) {
    const kunciTempat = {
      'amenity',
      'shop',
      'tourism',
      'leisure',
      'office',
      'craft',
      'building',
      'healthcare',
      'historic',
      'man_made',
      'public_transport',
      'railway',
      'aeroway',
    };
    if (type == 'house' || kunciTempat.contains(osmKey)) return 3;
    if (type == 'street') return 2;
    if (type == 'locality' || type == 'district') return 1;
    return 0;
  }

  /// Batas Indonesia (minLon, minLat, maxLon, maxLat) untuk Photon.
  static const _bboxIndonesia = '94.7,-11.2,141.1,6.3';

  Future<List<Map<String, dynamic>>> _searchPhoton(String query) async {
    final languageCode = Localizations.localeOf(context).languageCode;
    final queryParams = <String, String>{
      'q': query,
      'limit': '20',
      // Photon publik hanya mengenal default/en/de/fr/it; 'id' membuat
      // permintaan gagal (lalu jatuh ke Nominatim dengan hasil kasar).
      // 'default' = nama lokal (bahasa Indonesia).
      'lang': languageCode == 'en' ? 'en' : 'default',
      // Setara components=country:id: hanya hasil di Indonesia.
      'bbox': _bboxIndonesia,
    };

    final bias = _titikBias;
    if (bias.latitude.isFinite && bias.longitude.isFinite) {
      // Bias ke sekitar pengguna; radius 50 km ditegakkan lagi saat
      // pemeringkatan (_rankResults).
      queryParams['lat'] = bias.latitude.toString();
      queryParams['lon'] = bias.longitude.toString();
      queryParams['zoom'] = '12';
      queryParams['location_bias_scale'] = '0.1';
    }

    final uri = Uri.https('photon.komoot.io', '/api/', queryParams);

    try {
      final response = await http
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'KatalogDisbud/1.0 (Flutter app)',
            },
          )
          .timeout(const Duration(seconds: 4));

      if (response.statusCode != 200) return <Map<String, dynamic>>[];

      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) return <Map<String, dynamic>>[];

      final features = data['features'];
      if (features is! List) return <Map<String, dynamic>>[];

      final results = <Map<String, dynamic>>[];
      for (final feature in features.whereType<Map<String, dynamic>>()) {
        final mapped = _photonToResult(feature);
        if (mapped != null) results.add(mapped);
      }
      return results;
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  // ── Nominatim Search (Fallback Only) ──

  Future<List<Map<String, dynamic>>> _searchNominatim(String query) async {
    final languageCode = mounted
        ? Localizations.localeOf(context).languageCode
        : 'id';
    await _respectNominatimRateLimit();

    final queryParams = <String, String>{
      'q': query,
      'format': 'jsonv2',
      'limit': '10',
      'countrycodes': 'id',
      'addressdetails': '1',
      'accept-language': languageCode,
    };

    // Bias (bukan batas) ke kotak ±0,45° (~50 km) di sekitar pengguna.
    final bias = _titikBias;
    if (bias.latitude.isFinite && bias.longitude.isFinite) {
      const d = 0.45;
      queryParams['viewbox'] = [
        bias.longitude - d,
        bias.latitude + d,
        bias.longitude + d,
        bias.latitude - d,
      ].map((v) => v.toStringAsFixed(5)).join(',');
      queryParams['bounded'] = '0';
    }

    final uri = Uri.https(
      'nominatim.openstreetmap.org',
      '/search',
      queryParams,
    );

    try {
      final response = await http
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'KatalogDisbud/1.0 (Flutter app)',
            },
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) return <Map<String, dynamic>>[];

      final data = jsonDecode(response.body);
      if (data is! List) return <Map<String, dynamic>>[];

      final results = <Map<String, dynamic>>[];
      for (final item in data.whereType<Map<String, dynamic>>()) {
        final lat = double.tryParse(item['lat']?.toString() ?? '');
        final lng = double.tryParse(item['lon']?.toString() ?? '');
        if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) {
          continue;
        }

        final copy = <String, dynamic>{...item};
        final address = copy['address'] is Map<String, dynamic>
            ? copy['address'] as Map<String, dynamic>
            : null;

        String name = copy['name']?.toString().trim() ?? '';
        if (name.isEmpty) {
          name = (copy['display_name']?.toString() ?? '')
              .split(',')
              .first
              .trim();
        }

        copy['name'] = name;
        // Alamat tanpa nama tempatnya sendiri (sudah jadi judul).
        copy['formatted_address'] = _formatAddress(
          address,
        ).split(', ').where((bagian) => bagian != name).join(', ');
        if (copy['formatted_address'].toString().trim().isEmpty) {
          copy['formatted_address'] = copy['display_name']?.toString() ?? '';
        }
        copy['source'] = 'nominatim';
        // place_rank: 30 tempat / rumah, 26-27 jalan, 17-25 kelurahan /
        // kecamatan, di bawahnya kota / kabupaten / provinsi.
        final rank = int.tryParse(copy['place_rank']?.toString() ?? '') ?? 0;
        copy['tingkat'] = rank >= 28
            ? 3
            : rank >= 26
            ? 2
            : rank >= 17
            ? 1
            : 0;
        results.add(copy);
      }
      return results;
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  // ── Result Merge & Proximity Scoring ──

  static const _jarak = Distance();

  String _resultKey(Map<String, dynamic> result) {
    final name = (result['name']?.toString() ?? '').trim().toLowerCase();
    final lat = double.tryParse(result['lat']?.toString() ?? '') ?? 0;
    final lng = double.tryParse(result['lon']?.toString() ?? '') ?? 0;
    return '$name|${lat.toStringAsFixed(3)}|${lng.toStringAsFixed(3)}';
  }

  List<Map<String, dynamic>> _rankResults(
    List<Map<String, dynamic>> results,
    String query,
  ) {
    final bias = _titikBias;
    final q = query.trim().toLowerCase();
    final words = q
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.length >= 2)
        .toList();

    int score(Map<String, dynamic> r) {
      final name = (r['name']?.toString() ?? '').toLowerCase().trim();
      final all = <String>[
        name,
        r['display_name']?.toString() ?? '',
        r['formatted_address']?.toString() ?? '',
      ].join(' ').toLowerCase();

      var s = 0;
      if (name == q) {
        s += 200;
      } else if (name.startsWith(q)) {
        s += 120;
      } else if (name.contains(q)) {
        s += 70;
      } else if (all.contains(q)) {
        s += 40;
      }
      var kataHilang = 0;
      for (final w in words) {
        if (name.contains(w)) {
          s += 25;
        } else if (all.contains(w)) {
          s += 10;
        } else {
          kataHilang++;
        }
      }

      // Tempat / alamat spesifik di atas wilayah luas. Wilayah luas yang
      // tidak memuat semua kata yang diketik (mis. "Kresek, Kab.
      // Tangerang" untuk "warkop kresek") turun jauh.
      final tingkat = r['tingkat'] as int? ?? 1;
      s += const [-30, 0, 20, 40][tingkat.clamp(0, 3)];
      if (tingkat <= 1 && kataHilang > 0) s -= 60;

      // Hasil dari kueri yang dilonggarkan (kata POI dibuang).
      if (r['_longgar'] == true) s -= 40;

      // Kedekatan dengan pengguna: radius 50 km diutamakan.
      final lat = double.tryParse(r['lat']?.toString() ?? '');
      final lng = double.tryParse(r['lon']?.toString() ?? '');
      if (lat != null && lng != null) {
        final km = _jarak.as(LengthUnit.Kilometer, bias, LatLng(lat, lng));
        if (km <= 5) {
          s += 70;
        } else if (km <= 20) {
          s += 50;
        } else if (km <= 50) {
          s += 30;
        } else if (km > 150) {
          s -= 30;
        }
      }

      return s;
    }

    final sorted = [...results];
    sorted.sort((a, b) => score(b).compareTo(score(a)));
    return sorted;
  }

  // ── Autocomplete (Ultra Fast & Debounced) ──

  void _scheduleAutocomplete(String value) {
    _autocompleteTimer?.cancel();
    final query = value.trim();

    if (query.length < 2) {
      if (mounted) {
        setState(() {
          _searchResults = [];
          _showResults = true;
        });
      }
      return;
    }

    _autocompleteTimer = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted || query != _searchController.text.trim()) return;

      try {
        final variations = _generateQueryVariations(query);
        final allResults = <Map<String, dynamic>>[];

        for (final v in variations.take(2)) {
          final photon = await _searchPhoton(v);
          allResults.addAll(photon);
          if (allResults.length >= 5) break;
        }

        // Only fallback to Nominatim if Photon yielded nothing
        if (allResults.isEmpty && variations.isNotEmpty) {
          final nom = await _searchNominatim(variations.last);
          allResults.addAll(nom);
        }

        if (!mounted || query != _searchController.text.trim()) return;

        final deDuped = <Map<String, dynamic>>[];
        final seen = <String>{};
        for (final r in allResults) {
          if (seen.add(_resultKey(r))) deDuped.add(r);
        }

        final ranked = _rankResults(deDuped, query).take(8).toList();
        setState(() {
          _searchResults = ranked;
          _showResults = true;
        });
      } catch (_) {}
    });
  }

  // ── Full Search ──

  Future<void> _searchAddress() async {
    final query = _searchController.text.trim();
    if (query.length < 2 || _searching) return;

    _searchFocus.unfocus();
    setState(() => _searching = true);

    try {
      // Kueri ketat dulu; kueri tanpa kata POI hanya bila hasilnya kurang,
      // dan hasilnya diberi peringkat lebih rendah.
      final ketat = _generateQueryVariations(query);
      final variations = _generateQueryVariations(query, longgar: true);
      final allResults = <Map<String, dynamic>>[];

      for (final v in variations) {
        final longgar = !ketat.contains(v);
        final photon = await _searchPhoton(v);
        allResults.addAll([
          for (final r in photon) longgar ? {...r, '_longgar': true} : r,
        ]);
        if (allResults.length >= 8) break;
      }

      if (allResults.length < 3 && ketat.isNotEmpty) {
        final nom = await _searchNominatim(
          ketat.length > 1 ? ketat[1] : ketat.first,
        );
        allResults.addAll(nom);
      }

      final deDuped = <Map<String, dynamic>>[];
      final seen = <String>{};
      for (final r in allResults) {
        if (seen.add(_resultKey(r))) deDuped.add(r);
      }

      final results = _rankResults(deDuped, query).take(15).toList();

      if (!mounted) return;
      setState(() {
        _searchResults = results;
        _showResults = true;
      });

      if (results.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                context,
                'Lokasi tidak ditemukan. Gunakan tombol "Lokasi Saya" atau geser peta langsung.',
                'Location not found. Try "My Location" or pan the map directly.',
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t(context, 'Pencarian gagal', 'Search failed')),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  // ── Select Search Result ──

  void _selectResult(Map<String, dynamic> result) {
    HapticFeedback.lightImpact();
    final lat = double.tryParse(result['lat']?.toString() ?? '');
    final lng = double.tryParse(result['lon']?.toString() ?? '');
    if (lat == null || lng == null) return;

    final point = LatLng(lat, lng);
    var address =
        result['formatted_address']?.toString().trim().isNotEmpty == true
        ? result['formatted_address'].toString().trim()
        : _formatAddress(
            result['address'] is Map<String, dynamic>
                ? result['address'] as Map<String, dynamic>
                : null,
          );
    final displayName = result['display_name']?.toString().trim() ?? '';
    final name = result['name']?.toString().trim() ?? '';

    final rtRw = _extractRtRw(_searchController.text);
    if (rtRw.isNotEmpty &&
        !address.toUpperCase().contains(rtRw.toUpperCase())) {
      if (name.isNotEmpty && address.startsWith(name)) {
        address =
            '$name, $rtRw, ${address.substring(name.length).replaceFirst(RegExp(r'^,\s*'), '')}';
      } else {
        address = '$rtRw, $address';
      }
    }

    setState(() {
      _position = point;
      _searchController.text = name.isNotEmpty ? name : _searchController.text;
      _addressController.text = address.isNotEmpty ? address : displayName;
      _searchResults = [];
      _showResults = false;
    });

    if (_mapReady) {
      _mapController.move(point, 17);
    }
  }

  // ── GPS My Location ──

  Future<bool> _requestLocationPermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                t(
                  context,
                  'GPS perangkat belum aktif. Aktifkan GPS kamu.',
                  'Device GPS is disabled. Please turn on GPS.',
                ),
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return false;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                t(
                  context,
                  'Izin lokasi belum diberikan. Izinkan akses lokasi di pengaturan.',
                  'Location permission denied. Please allow location access.',
                ),
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return false;
      }

      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _useCurrentLocation() async {
    if (_loading) return;
    HapticFeedback.mediumImpact();

    _searchFocus.unfocus();
    setState(() {
      _loading = true;
      _showResults = false;
    });

    try {
      final allowed = await _requestLocationPermission();
      if (!allowed) return;

      Position? current;
      try {
        current = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
      } catch (_) {
        current = await Geolocator.getLastKnownPosition();
      }

      if (current == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                t(
                  context,
                  'Gagal mendeteksi lokasi GPS.',
                  'Failed to detect GPS location.',
                ),
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      if (!mounted) return;

      final point = LatLng(current.latitude, current.longitude);
      _gps = point;

      // Tanpa setState: _position tidak ditampilkan langsung, dan
      // TextField alamat membangun ulang sendiri dari controller-nya.
      _position = point;
      _addressController.text = t(
        context,
        'Mendeteksi alamat...',
        'Detecting address...',
      );

      if (_mapReady) {
        _mapController.move(point, 17);
      }

      _scheduleReverseGeocode(point);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Error GPS: ${pesanGalatUmum(e)}',
                'GPS error: ${pesanGalatUmum(e)}',
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Save Location ──

  void _save() {
    HapticFeedback.mediumImpact();
    final address = _addressController.text.trim();

    if (address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              context,
              'Tunggu hingga alamat terdeteksi atau pilih titik di peta.',
              'Wait until address is detected or pick a point on the map.',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!_position.latitude.isFinite || !_position.longitude.isFinite) return;

    Navigator.of(context).pop(
      PickedLocation(
        address: address,
        latitude: _position.latitude,
        longitude: _position.longitude,
      ),
    );
  }

  // ── Peta (dibangun SEKALI) ──
  //
  // Disimpan sebagai satu instans widget: setiap setState di layar ini
  // (hasil geocoding, hasil cari, loading) mengembalikan instans yang
  // sama sehingga Flutter melewati rebuild FlutterMap & TileLayer.
  // RepaintBoundary: geser peta (tile bergerak tiap frame) tidak ikut
  // melukis ulang pin, kartu alamat, dan bilah cari yang berbayang.
  late final Widget _peta = RepaintBoundary(
    child: FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _position,
        initialZoom: 16,
        minZoom: 4,
        maxZoom: 19,
        // Disable rotation: saves heavy projection math on mobile GPU
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onMapReady: () {
          _mapReady = true;
          _mapController.move(_position, 16);
        },
        // Fixed Center Pin sync: updates smoothly when user pans map.
        // Status geser lewat notifier (hanya pin yang membangun ulang).
        onPositionChanged: (camera, hasGesture) {
          if (hasGesture) {
            if (!_sedangGeser.value) {
              _sedangGeser.value = true;
              if (_showResults) setState(() => _showResults = false);
            }
            _position = camera.center;
            _scheduleReverseGeocode(camera.center);
          } else if (_sedangGeser.value) {
            _sedangGeser.value = false;
            _position = camera.center;
            _scheduleReverseGeocode(camera.center);
          }
        },
        onTap: (tapPosition, point) {
          if (_showResults) {
            setState(() => _showResults = false);
            _searchFocus.unfocus();
          }
          _position = point;
          if (_mapReady) {
            _mapController.move(point, _mapController.camera.zoom);
          }
          _scheduleReverseGeocode(point);
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.disbud.katalog_disbud',
          panBuffer: 1, // Only load immediate surrounding tiles
          keepBuffer: 2, // Minimal memory footprint
          maxZoom: 19,
        ),
      ],
    ),
  );

  // ── Pin tengah (mendengarkan _sedangGeser) ──

  Widget _buildPin() {
    return Center(
      child: Padding(
        // Offset by half pin height so pin tip points exactly to map center
        padding: const EdgeInsets.only(bottom: 38),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Floating helper pill when panning
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: _isPanning ? 1.0 : 0.0,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _textDark.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x24000000),
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  t(
                    context,
                    'Lepas untuk memilih titik',
                    'Release to select point',
                  ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),

            // Animated Luxury Pin Head
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(0, _isPanning ? -10 : 0, 0),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Custom Luxury Sculpted Pin
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [_accent, _accentDark],
                      ),
                      border: Border.all(color: Colors.white, width: 3.5),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x3D000000),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.place,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),

            // Pin needle stem
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: 3,
              height: _isPanning ? 18 : 8,
              decoration: BoxDecoration(
                color: _accentDark,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Realistic Pin Ground Shadow
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: _isPanning ? 14 : 8,
              height: _isPanning ? 5 : 4,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: _isPanning ? 0.18 : 0.35),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Build UI ──

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // ── 1. Lightweight Full-Screen Map (Zero-Lag Center Pin Architecture) ──
          // Instans widget yang sama setiap build: setState di layar ini
          // (geocoding, hasil cari, loading) tidak membangun ulang peta.
          // `_peta` late final: FlutterMap baru dibuat saat pertama
          // dipasang di sini, sesudah transisi masuk selesai.
          Positioned.fill(
            child: _petaDipasang
                ? _peta
                : const ColoredBox(color: Color(0xFFF2EFE9)),
          ),

          // ── 2. Fixed Luxury Center Pin (Google Maps / Uber Aesthetic) ──
          // The pin is anchored in the center: smooth 60fps pan without MarkerLayer lag!
          // Hanya pin yang mendengarkan status geser; layer-nya sendiri.
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: ValueListenableBuilder<bool>(
                  valueListenable: _sedangGeser,
                  builder: (context, _, _) => _buildPin(),
                ),
              ),
            ),
          ),

          // ── 3. Back Button (Luxury Floating Circle) ──
          Positioned(
            top: topPad + 12,
            left: 14,
            child: Material(
              color: _surface,
              borderRadius: BorderRadius.circular(24),
              elevation: 2,
              shadowColor: const Color(0x1F000000),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).pop();
                },
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: const Color(0x0F000000),
                      width: 0.8,
                    ),
                  ),
                  child: const Icon(
                    Icons.arrow_back,
                    size: 21,
                    color: _textDark,
                  ),
                ),
              ),
            ),
          ),

          // ── 4. Floating Luxury Search Bar (Google Maps Style) ──
          Positioned(
            top: topPad + 12,
            left: 68,
            right: 14,
            child: Material(
              color: _surface,
              borderRadius: BorderRadius.circular(28),
              elevation: 3,
              shadowColor: const Color(0x24000000),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: const Color(0x0F000000),
                    width: 0.8,
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  focusNode: _searchFocus,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _searchAddress(),
                  onChanged: _scheduleAutocomplete,
                  style: const TextStyle(
                    fontSize: 14.5,
                    color: _textDark,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: InputDecoration(
                    hintText: t(
                      context,
                      'Cari jalan, tempat, atau warkop...',
                      'Search street, place, or cafe...',
                    ),
                    hintStyle: const TextStyle(
                      color: Color(0xFF9E9E9E),
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                    ),
                    prefixIcon: const Padding(
                      padding: EdgeInsets.only(left: 14, right: 8),
                      child: Icon(
                        Icons.search_rounded,
                        color: _accent,
                        size: 22,
                      ),
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 46,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 19,
                              color: Color(0xFF757575),
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _searchResults = [];
                                _showResults = false;
                              });
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 13,
                      horizontal: 4,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // ── 5. Search Results Dropdown (Clean, Fast & Minimalist) ──
          if (_showResults)
            Positioned(
              top: topPad + 66,
              left: 14,
              right: 14,
              child: Material(
                color: _surface,
                borderRadius: BorderRadius.circular(20),
                elevation: 6,
                shadowColor: const Color(0x2E000000),
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.42,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0x0D000000),
                      width: 0.8,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      shrinkWrap: true,
                      children: [
                        // Quick Action: "Gunakan Lokasi Saya Saat Ini"
                        InkWell(
                          onTap: _useCurrentLocation,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: _accent.withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: _loading
                                      ? const Padding(
                                          padding: EdgeInsets.all(9),
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: _accent,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.my_location_rounded,
                                          size: 19,
                                          color: _accent,
                                        ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t(
                                          context,
                                          'Gunakan Lokasi Saya Saat Ini',
                                          'Use My Current Location',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: _textDark,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        t(
                                          context,
                                          'Deteksi otomatis melalui GPS perangkat',
                                          'Auto-detect via device GPS',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: _textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        if (_searchResults.isNotEmpty)
                          const Divider(height: 1, indent: 16, endIndent: 16),

                        // Search Results List
                        ..._searchResults.map((r) {
                          final name = r['name']?.toString().trim() ?? '';
                          final displayName =
                              r['display_name']?.toString().trim() ?? '';
                          final address =
                              r['formatted_address']
                                      ?.toString()
                                      .trim()
                                      .isNotEmpty ==
                                  true
                              ? r['formatted_address'].toString().trim()
                              : _formatAddress(
                                  r['address'] is Map<String, dynamic>
                                      ? r['address'] as Map<String, dynamic>
                                      : null,
                                );

                          final title = name.isNotEmpty
                              ? name
                              : displayName.split(',').first.trim();
                          final subtitle = address.isNotEmpty
                              ? address
                              : displayName
                                    .replaceFirst(title, '')
                                    .replaceFirst(RegExp(r'^,\s*'), '');

                          return InkWell(
                            onTap: () => _selectResult(r),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    // Tempat, jalan, atau wilayah.
                                    switch (r['tingkat']) {
                                      3 => Icons.storefront_outlined,
                                      2 => Icons.signpost_outlined,
                                      _ => Icons.map_outlined,
                                    },
                                    size: 21,
                                    color: const Color(0xFF9E9E9E),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: _textDark,
                                          ),
                                        ),
                                        if (subtitle.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            subtitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: _textMuted,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // ── 6. Floating Search Progress Banner ──
          if (_searching)
            Positioned(
              top: topPad + 66,
              left: 14,
              right: 14,
              child: Material(
                color: _surface,
                borderRadius: BorderRadius.circular(16),
                elevation: 4,
                shadowColor: const Color(0x1F000000),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        tr('Mencari lokasi...', 'Searching location...'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: _textDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // ── 7. Floating GPS "Lokasi Saya" Pill Button ──
          Positioned(
            right: 14,
            bottom: 228 + bottomPad,
            child: Material(
              color: _surface,
              borderRadius: BorderRadius.circular(24),
              elevation: 3,
              shadowColor: const Color(0x26000000),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: _loading ? null : _useCurrentLocation,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: const Color(0x0A000000),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _accent,
                              ),
                            )
                          : const Icon(
                              Icons.my_location_rounded,
                              size: 18,
                              color: _accent,
                            ),
                      const SizedBox(width: 8),
                      Text(
                        _loading
                            ? t(context, 'Mencari...', 'Locating...')
                            : t(context, 'Lokasi Saya', 'My Location'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _textDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ── 8. Bottom Sheet: Luxury Confirmation Card ──
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              decoration: const BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x1F000000),
                    blurRadius: 18,
                    offset: Offset(0, -3),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Elegant Center Handle
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE2E4E8),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),

                      // Header: Title & GPS Action
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: _accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                t(
                                  context,
                                  'Titik Lokasi Acara',
                                  'Event Location Pin',
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _textDark,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                          // Hanya slot kecil ini yang berganti saat alamat
                          // sedang dicari; spinner di layer sendiri.
                          ValueListenableBuilder<bool>(
                            valueListenable: _memuatAlamat,
                            builder: (context, memuat, _) => memuat
                                ? const RepaintBoundary(
                                    child: SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.8,
                                        color: _accent,
                                      ),
                                    ),
                                  )
                                : InkWell(
                                    onTap: _loading
                                        ? null
                                        : _useCurrentLocation,
                                    borderRadius: BorderRadius.circular(6),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        t(
                                          context,
                                          'GPS Lokasi Saya',
                                          'GPS My Location',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: _accent,
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Address Display & Edit Box
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F8FA),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFEAEBED),
                            width: 0.8,
                          ),
                        ),
                        child: TextField(
                          controller: _addressController,
                          maxLines: 2,
                          minLines: 1,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: _textDark,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            hintText: t(
                              context,
                              'Geser peta untuk menentukan titik lokasi...',
                              'Pan map to pinpoint location...',
                            ),
                            hintStyle: const TextStyle(
                              color: Color(0xFFB0B5BD),
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Hasil pencarian bisa meleset beberapa meter: pin
                      // disesuaikan langsung di peta.
                      Row(
                        children: [
                          const Icon(
                            Icons.pan_tool_alt_outlined,
                            size: 14,
                            color: _textMuted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              t(
                                context,
                                'Geser peta atau ketuk titik di peta untuk '
                                    'menepatkan pin ke rumah / patokan.',
                                'Pan or tap the map to place the pin exactly '
                                    'on the house / landmark.',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Luxury Gradient CTA Button: "Pilih Lokasi Ini"
                      Container(
                        width: double.infinity,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [_accent, _accentDark],
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x38FF7A00),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: _save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            t(
                              context,
                              'Pilih Lokasi Ini',
                              'Pick This Location',
                            ),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
