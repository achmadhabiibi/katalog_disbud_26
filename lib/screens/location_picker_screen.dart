import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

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

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  late LatLng _position;

  bool _loading = false;
  bool _searching = false;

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

  Future<String?> _reverseGeocode(LatLng point) async {
    try {
      final uri =
          Uri.https('nominatim.openstreetmap.org', '/reverse', <String, String>{
            'format': 'jsonv2',
            'lat': point.latitude.toString(),
            'lon': point.longitude.toString(),
            'zoom': '18',
            'addressdetails': '1',
            'accept-language': 'id',
          });

      final response = await http.get(
        uri,
        headers: const {'Accept': 'application/json'},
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

  Future<void> _searchAddress() async {
    final query = _searchController.text.trim();
    if (query.isEmpty || _searching) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _searching = true;
    });

    try {
      final uri =
          Uri.https('nominatim.openstreetmap.org', '/search', <String, String>{
            'q': '$query, Indonesia',
            'format': 'jsonv2',
            'limit': '1',
            'addressdetails': '1',
            'countrycodes': 'id',
            'accept-language': 'id',
          });

      final response = await http.get(
        uri,
        headers: const {'Accept': 'application/json'},
      );

      if (response.statusCode != 200) {
        throw Exception('Layanan pencarian lokasi tidak tersedia.');
      }

      final data = jsonDecode(response.body);
      if (data is! List || data.isEmpty) {
        throw Exception('Alamat tidak ditemukan.');
      }

      final first = data.first;
      if (first is! Map<String, dynamic>) {
        throw Exception('Hasil lokasi tidak valid.');
      }

      final lat = double.tryParse(first['lat']?.toString() ?? '');
      final lng = double.tryParse(first['lon']?.toString() ?? '');

      if (lat == null ||
          lng == null ||
          !lat.isFinite ||
          !lng.isFinite ||
          lat < -90 ||
          lat > 90 ||
          lng < -180 ||
          lng > 180) {
        throw Exception('Koordinat lokasi tidak valid.');
      }

      final point = LatLng(lat, lng);
      final address = _formatAddress(
        first['address'] is Map<String, dynamic>
            ? first['address'] as Map<String, dynamic>
            : null,
      );
      final displayName = first['display_name']?.toString().trim() ?? '';

      if (!mounted) return;

      setState(() {
        _position = point;
        _addressController.text = address.isNotEmpty
            ? address
            : displayName.isNotEmpty
            ? displayName
            : query;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Lokasi tidak ditemukan: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _searching = false;
        });
      }
    }
  }

  Future<void> _onMapTap(TapPosition tapPosition, LatLng point) async {
    if (!point.latitude.isFinite || !point.longitude.isFinite) return;

    setState(() {
      _position = point;
      _addressController.text =
          'Lokasi dipilih: ${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
    });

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
            'Lokasi saya: ${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
      });

      await _reverseGeocode(point);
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
        title: const Text(
          'Pilih Lokasi',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _searchAddress(),
                    decoration: InputDecoration(
                      hintText: 'Cari gedung, jalan, atau tempat...',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E2E2)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E2E2)),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _searching ? null : _searchAddress,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _orange,
                      side: const BorderSide(color: _orange),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _searching
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Cari'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: FlutterMap(
              options: MapOptions(
                initialCenter: _position,
                initialZoom: 15,
                minZoom: 3,
                maxZoom: 19,
                onTap: _onMapTap,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.disbud.katalog_disbud',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _position,
                      width: 46,
                      height: 46,
                      child: const Icon(
                        Icons.location_on,
                        size: 44,
                        color: _orange,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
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
                  const Text(
                    'Alamat lokasi acara',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _addressController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: 'Pilih titik di peta.',
                      filled: true,
                      fillColor: _background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E2E2)),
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
                            _loading ? 'Mengambil...' : 'Lokasi Saya',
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
                          child: const Text('Simpan Lokasi'),
                        ),
                      ),
                    ],
                  ),
                  if (kIsWeb) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Dibuka di Chrome: pilih titik langsung di peta atau gunakan pencarian alamat.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF888078)),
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
