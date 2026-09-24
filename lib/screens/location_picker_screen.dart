import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../l10n/localized_text.dart';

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

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  static const Color _orange = Color(0xFFFF7A00);
  static const Color _background = Color(0xFFFFFAF4);
  static const LatLng _defaultCenter = LatLng(-6.200000, 106.816666);

  DateTime? _lastNominatimRequest;
  Timer? _autocompleteTimer;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final MapController _mapController = MapController();

  late LatLng _position;
  bool _mapReady = false;

  bool _loading = false;
  bool _searching = false;
  List<Map<String, dynamic>> _searchResults = [];
  bool _showSearchResults = false;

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
    } else {
      _position = _defaultCenter;
    }

    final initialAddress = widget.initialAddress?.trim() ?? '';
    _searchController.text = initialAddress;
    _addressController.text = initialAddress;
  }

  @override
  void dispose() {
    _autocompleteTimer?.cancel();
    _searchController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  String _formatAddress(Map<String, dynamic>? address) {
    if (address == null) return '';

    final parts = <String>[];

    void add(dynamic value) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty && !parts.contains(text)) {
        parts.add(text);
      }
    }

    add(address['house_number']);
    add(address['road']);
    add(address['neighbourhood']);
    add(address['village']);
    add(address['suburb']);
    add(address['town']);
    add(address['city_district']);
    add(address['city']);
    add(address['municipality']);
    add(address['county']);
    add(address['state']);
    add(address['postcode']);
    add(address['country']);

    return parts.join(', ');
  }

  Future<void> _respectNominatimRateLimit() async {
    final last = _lastNominatimRequest;
    if (last != null) {
      final elapsed = DateTime.now().difference(last);
      if (elapsed.inMilliseconds < 1100) {
        await Future<void>.delayed(
          Duration(milliseconds: 1100 - elapsed.inMilliseconds),
        );
      }
    }
    _lastNominatimRequest = DateTime.now();
  }

  Future<String?> _reverseGeocode(LatLng point) async {
    try {
      await _respectNominatimRateLimit();
      final uri =
          Uri.https('nominatim.openstreetmap.org', '/reverse', <String, String>{
            'format': 'jsonv2',
            'lat': point.latitude.toString(),
            'lon': point.longitude.toString(),
            'zoom': '18',
            'addressdetails': '1',
            'accept-language': Localizations.localeOf(context).languageCode,
          });

      final response = await http.get(
        uri,
        headers: const {
          'Accept': 'application/json',
          'User-Agent': 'KatalogDisbud/1.0 (Flutter app)',
        },
      );

      if (response.statusCode != 200) {
        debugPrint('Nominatim reverse status: ${response.statusCode}');
        return null;
      }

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
    } catch (e) {
      debugPrint('Nominatim reverse error: $e');
      return null;
    }
  }

  void _moveMapTo(LatLng point, {double zoom = 17}) {
    if (!_mapReady) return;
    _mapController.move(point, zoom);
  }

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

    final name = value('name');
    final street = value('street');
    final district = value('district');
    final city = value('city');
    final state = value('state');
    final country = value('country');

    final addressParts = <String>[];
    void add(String value) {
      if (value.isNotEmpty && !addressParts.contains(value)) {
        addressParts.add(value);
      }
    }

    // Deliberately do not force a street number into the UI.
    add(street);
    add(district);
    add(city);
    add(state);
    add(country);

    final address = addressParts.join(', ');
    final osmId = properties['osm_id']?.toString() ?? '';

    return <String, dynamic>{
      'source': 'photon',
      'place_id': osmId.isNotEmpty ? 'photon:$osmId' : '',
      'name': name,
      'display_name': address.isNotEmpty ? address : name,
      'formatted_address': address,
      'lat': lat.toString(),
      'lon': lng.toString(),
    };
  }

  Future<List<Map<String, dynamic>>> _searchPhoton(String query) async {
    final languageCode = Localizations.localeOf(context).languageCode;
    final uri = Uri.https('photon.komoot.io', '/api/', <String, String>{
      'q': query,
      'limit': '50',
      'lang': languageCode,
    });

    final response = await http
        .get(
          uri,
          headers: const {
            'Accept': 'application/json',
            'User-Agent': 'KatalogDisbud/1.0 (Flutter web app)',
          },
        )
        .timeout(const Duration(seconds: 6));

    if (response.statusCode != 200) {
      debugPrint('Photon status: ${response.statusCode}');
      return <Map<String, dynamic>>[];
    }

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
  }

  // MESIN PENCARIAN RINGAN:
  // 1) Photon = pencarian nama tempat/jalan (termasuk autocomplete).
  // 2) Nominatim = geocoding/reverse geocoding sebagai fallback dan alamat.
  // Tidak memakai Overpass di setiap pencarian karena request area besar
  // membuat aplikasi terasa berat dan mudah timeout.

  String _resultKey(Map<String, dynamic> result) {
    final name = (result['name']?.toString() ?? '').trim().toLowerCase();
    final lat = double.tryParse(result['lat']?.toString() ?? '') ?? 0;
    final lng = double.tryParse(result['lon']?.toString() ?? '') ?? 0;
    return '$name|${lat.toStringAsFixed(4)}|${lng.toStringAsFixed(4)}';
  }

  List<Map<String, dynamic>> _mergeSearchResults(
    List<Map<String, dynamic>> first,
    List<Map<String, dynamic>> second,
  ) {
    final merged = <Map<String, dynamic>>[];
    final seen = <String>{};

    for (final result in [...first, ...second]) {
      if (seen.add(_resultKey(result))) merged.add(result);
    }
    return merged;
  }

  Future<List<Map<String, dynamic>>> _searchNominatim(String query) async {
    await _respectNominatimRateLimit();

    final uri =
        Uri.https('nominatim.openstreetmap.org', '/search', <String, String>{
          'q': query,
          'format': 'jsonv2',
          'limit': '10',
          'addressdetails': '1',
          'namedetails': '1',
          'accept-language': Localizations.localeOf(context).languageCode,
        });

    final response = await http
        .get(
          uri,
          headers: const {
            'Accept': 'application/json',
            'User-Agent': 'KatalogDisbud/1.0 (Flutter web app)',
          },
        )
        .timeout(const Duration(seconds: 8));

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
      final address = copy['address'];
      copy['name'] = copy['name']?.toString().trim().isNotEmpty == true
          ? copy['name'].toString().trim()
          : (address is Map<String, dynamic>
                ? (address['amenity'] ??
                          address['shop'] ??
                          address['building'] ??
                          address['road'] ??
                          '')
                      .toString()
                      .trim()
                : '');
      copy['formatted_address'] = _formatAddress(
        address is Map<String, dynamic> ? address : null,
      );
      if (copy['formatted_address'].toString().trim().isEmpty) {
        copy['formatted_address'] = copy['display_name']?.toString() ?? '';
      }
      copy['source'] = 'nominatim';
      results.add(copy);
    }
    return results;
  }

  String _normalizedText(Map<String, dynamic> result) {
    return <String>[
      result['name']?.toString() ?? '',
      result['display_name']?.toString() ?? '',
      result['formatted_address']?.toString() ?? '',
    ].join(' ').toLowerCase();
  }

  List<Map<String, dynamic>> _sortSearchResults(
    List<Map<String, dynamic>> results,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    final words = q
        .split(RegExp(r'[^a-z0-9]+'))
        .where((word) => word.length >= 2)
        .toList();

    int score(Map<String, dynamic> result) {
      final text = _normalizedText(result);
      var score = 0;
      if (text == q) score += 100;
      if (text.startsWith(q)) score += 60;
      if (text.contains(q)) score += 35;
      for (final word in words) {
        if (text.contains(word)) score += 10;
      }
      return score;
    }

    final sorted = [...results];
    sorted.sort((a, b) => score(b).compareTo(score(a)));
    return sorted;
  }

  Future<List<Map<String, dynamic>>> _searchAutocomplete(String query) async {
    // HANYA SATU request untuk autocomplete. Ini sengaja supaya ringan.
    try {
      return await _searchPhoton(query);
    } catch (e) {
      debugPrint('Photon autocomplete failed: $e');
      return <Map<String, dynamic>>[];
    }
  }

  void _scheduleAutocomplete(String value) {
    _autocompleteTimer?.cancel();
    final query = value.trim();

    if (query.length < 3) {
      if (mounted) {
        setState(() {
          _searchResults = [];
          _showSearchResults = false;
        });
      }
      return;
    }

    _autocompleteTimer = Timer(const Duration(milliseconds: 650), () async {
      if (!mounted || query != _searchController.text.trim()) return;

      final results = await _searchAutocomplete(query);
      if (!mounted || query != _searchController.text.trim()) return;

      final ranked = _sortSearchResults(results, query).take(8).toList();
      setState(() {
        _searchResults = ranked;
        _showSearchResults = ranked.isNotEmpty;
      });
    });
  }

  Future<void> _searchAddress() async {
    final query = _searchController.text.trim();
    if (query.length < 2 || _searching) return;

    FocusScope.of(context).unfocus();
    setState(() => _searching = true);

    try {
      // Dua mesin saja:
      // Photon untuk POI/jalan + Nominatim sebagai geocoding fallback.
      final photonFuture = _searchPhoton(query);
      final photonResults = await photonFuture;

      // Jangan selalu menunggu Nominatim kalau Photon sudah menemukan hasil.
      // Nominatim hanya dipakai sebagai fallback/enrichment saat diperlukan.
      List<Map<String, dynamic>> nominatimResults = [];
      if (photonResults.isEmpty) {
        nominatimResults = await _searchNominatim(query);
      }

      final merged = _mergeSearchResults(photonResults, nominatimResults);
      final results = _sortSearchResults(merged, query).take(20).toList();

      if (!mounted) return;
      setState(() {
        _searchResults = results;
        _showSearchResults = true;
      });

      if (results.isNotEmpty) {
        // Tidak otomatis memilih hasil pertama. User tetap memilih hasilnya.
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(context, 'Lokasi tidak ditemukan.', 'Location not found.'),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(context, 'Pencarian lokasi gagal.', 'Location search failed.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _selectSearchResult(Map<String, dynamic> result) {
    final lat = double.tryParse(result['lat']?.toString() ?? '');
    final lng = double.tryParse(result['lon']?.toString() ?? '');
    if (lat == null || lng == null) return;

    final point = LatLng(lat, lng);
    final address =
        result['formatted_address']?.toString().trim().isNotEmpty == true
        ? result['formatted_address'].toString().trim()
        : _formatAddress(
            result['address'] is Map<String, dynamic>
                ? result['address'] as Map<String, dynamic>
                : null,
          );
    final displayName = result['display_name']?.toString().trim() ?? '';

    setState(() {
      _position = point;
      _searchController.text =
          result['name']?.toString().trim().isNotEmpty == true
          ? result['name'].toString().trim()
          : _searchController.text;
      _addressController.text = address.isNotEmpty ? address : displayName;
      _searchResults = [];
      _showSearchResults = false;
    });

    _moveMapTo(point, zoom: 17);
  }

  Future<void> _onMapTap(TapPosition tapPosition, LatLng point) async {
    if (!point.latitude.isFinite || !point.longitude.isFinite) return;

    setState(() {
      _position = point;
      _addressController.text =
          'Lokasi dipilih: ${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
    });
    _moveMapTo(point);

    await _reverseGeocode(point);
  }

  Future<bool> _requestLocationPermission() async {
    try {
      // Browser Chrome berjalan di secure context pada localhost/HTTPS.
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Lokasi perangkat tidak tersedia. Pilih titik langsung di peta.',
              ),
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
            const SnackBar(
              content: Text(
                'Izin lokasi ditolak. Kamu tetap bisa memilih titik langsung di peta.',
              ),
            ),
          );
        }
        return false;
      }

      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lokasi perangkat tidak tersedia: $e')),
        );
      }
      return false;
    }
  }

  Future<void> _useCurrentLocation() async {
    if (_loading) return;

    setState(() {
      _loading = true;
    });

    try {
      final allowed = await _requestLocationPermission();
      if (!allowed) return;

      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (!mounted) return;

      final point = LatLng(current.latitude, current.longitude);

      setState(() {
        _position = point;
        _addressController.text =
            'Mencari alamat lokasi saya...\n${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
      });
      _moveMapTo(point, zoom: 17);

      final address = await _reverseGeocode(point);
      if (mounted && (address == null || address.trim().isEmpty)) {
        _addressController.text =
            'Lokasi saya\n${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengambil lokasi perangkat: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _save() {
    final address = _addressController.text.trim();

    if (address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih titik di peta terlebih dahulu.')),
      );
      return;
    }

    if (!_position.latitude.isFinite || !_position.longitude.isFinite) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Koordinat lokasi belum valid.')),
      );
      return;
    }

    Navigator.of(context).pop(
      PickedLocation(
        address: address,
        latitude: _position.latitude,
        longitude: _position.longitude,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          t(context, 'Pilih Lokasi', 'Choose Location'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _searchAddress(),
              onChanged: (value) {
                _scheduleAutocomplete(value);
              },
              decoration: InputDecoration(
                hintText: t(
                  context,
                  'Cari gedung, jalan, atau tempat...',
                  'Search for a building, street, or place...',
                ),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        tooltip: t(context, 'Cari', 'Search'),
                        icon: const Icon(Icons.search),
                        onPressed: _searchAddress,
                      ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFE2E2E2)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFE2E2E2)),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          if (_showSearchResults)
            Expanded(
              child: _searchResults.isEmpty && _searching
                  ? const Center(child: CircularProgressIndicator())
                  : _searchResults.isEmpty
                  ? Center(
                      child: Text(
                        t(
                          context,
                          'Tidak ada hasil lokasi',
                          'No locations found',
                        ),
                        style: const TextStyle(color: Color(0xFF777777)),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: _searchResults.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final result = _searchResults[index];
                        final name = result['name']?.toString().trim() ?? '';
                        final displayName =
                            result['display_name']?.toString().trim() ?? '';
                        final address =
                            result['formatted_address']
                                    ?.toString()
                                    .trim()
                                    .isNotEmpty ==
                                true
                            ? result['formatted_address'].toString().trim()
                            : _formatAddress(
                                result['address'] is Map<String, dynamic>
                                    ? result['address'] as Map<String, dynamic>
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

                        final source = result['source']?.toString() ?? '';

                        return InkWell(
                          onTap: () => _selectSearchResult(result),
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 16,
                              horizontal: 4,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.location_on_outlined,
                                    size: 28,
                                    color: Color(0xFF666666),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: Color(0xFF777777),
                                          height: 1.35,
                                        ),
                                      ),
                                      if (source.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          source == 'photon'
                                              ? 'OpenStreetMap / Photon'
                                              : source == 'overpass'
                                              ? 'OpenStreetMap / Photon + Nominatim'
                                              : 'OpenStreetMap',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF999999),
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
                      },
                    ),
            )
          else
            Expanded(
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _position,
                  initialZoom: 15,
                  minZoom: 3,
                  maxZoom: 19,
                  onTap: _onMapTap,
                  onMapReady: () {
                    _mapReady = true;
                    _mapController.move(_position, 15);
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.disbud.katalog_disbud',
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _position,
                        width: 56,
                        height: 56,
                        child: const Icon(
                          Icons.location_pin,
                          size: 48,
                          color: _orange,
                          shadows: [
                            Shadow(
                              color: Colors.black26,
                              blurRadius: 5,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (!_showSearchResults)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE7E0D8))),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t(
                        context,
                        'Alamat lokasi acara',
                        'Event location address',
                      ),
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _addressController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: t(
                          context,
                          'Pilih titik di peta.',
                          'Select a point on the map.',
                        ),
                        filled: true,
                        fillColor: _background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFFE2E2E2),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _loading ? null : _useCurrentLocation,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _orange,
                              side: const BorderSide(color: _orange),
                              minimumSize: const Size(0, 48),
                            ),
                            child: Text(
                              _loading
                                  ? t(
                                      context,
                                      'Mengambil...',
                                      'Getting location...',
                                    )
                                  : t(context, 'Lokasi Saya', 'My Location'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _save,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _orange,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 48),
                              elevation: 0,
                            ),
                            child: Text(
                              t(context, 'Simpan Lokasi', 'Save Location'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (kIsWeb) ...[
                      const SizedBox(height: 8),
                      Text(
                        t(
                          context,
                          'Dibuka di Chrome: pilih titik langsung di peta atau gunakan pencarian alamat.',
                          'Opened in Chrome: select a point on the map or search for an address.',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF888078),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
