import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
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

  // Titik awal Jakarta apabila belum ada lokasi dari profil.
  static const LatLng _defaultCenter = LatLng(-6.200000, 106.816666);

  final MapController _mapController = MapController();

  // PENTING:
  // geocoding versi 5 menggunakan object Geocoding.
  final Geocoding _geocoding = Geocoding(locale: const Locale('id', 'ID'));

  final TextEditingController _searchController = TextEditingController();

  final TextEditingController _addressController = TextEditingController();

  LatLng _position = _defaultCenter;

  bool _loading = false;
  bool _searching = false;
  bool _mapReady = false;

  @override
  void initState() {
    super.initState();

    final lat = widget.initialLatitude;
    final lng = widget.initialLongitude;

    if (lat != null && lng != null && lat.isFinite && lng.isFinite) {
      _position = LatLng(lat, lng);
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

  // ============================================================
  // IZIN LOKASI
  // ============================================================

  Future<bool> _requestLocationPermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        if (!mounted) return false;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('GPS/lokasi perangkat sedang tidak aktif.'),
          ),
        );

        return false;
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return false;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Izin lokasi ditolak. Kamu tetap bisa memilih titik langsung di peta.',
            ),
          ),
        );

        return false;
      }

      return true;
    } catch (e) {
      if (!mounted) return false;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tidak dapat mengakses lokasi: $e')),
      );

      return false;
    }
  }

  // ============================================================
  // SET POSISI
  // ============================================================

  void _setPosition(LatLng point) {
    if (!mounted) return;

    if (!point.latitude.isFinite || !point.longitude.isFinite) {
      return;
    }

    setState(() {
      _position = point;
    });
  }

  // ============================================================
  // REVERSE GEOCODING
  // KOORDINAT -> ALAMAT
  // ============================================================

  Future<void> _reverseGeocode(LatLng point) async {
    try {
      final places = await _geocoding.placemarkFromCoordinates(
        point.latitude,
        point.longitude,
      );

      if (!mounted || places.isEmpty) {
        return;
      }

      final place = places.first;

      final parts = <String>[];

      void addPart(String? value) {
        final text = value?.trim() ?? '';

        if (text.isNotEmpty && !parts.contains(text)) {
          parts.add(text);
        }
      }

      addPart(place.name);
      addPart(place.street);
      addPart(place.subLocality);
      addPart(place.locality);
      addPart(place.subAdministrativeArea);
      addPart(place.administrativeArea);
      addPart(place.postalCode);
      addPart(place.country);

      if (parts.isNotEmpty) {
        _addressController.text = parts.join(', ');
      }
    } catch (e) {
      debugPrint('REVERSE GEOCODING ERROR: $e');

      // Tidak menggagalkan pemilihan lokasi.
      // User masih bisa menulis alamat manual.
    }
  }

  // ============================================================
  // GUNAKAN LOKASI PERANGKAT
  // ============================================================

  Future<void> _useCurrentLocation() async {
    if (_loading) return;

    setState(() {
      _loading = true;
    });

    try {
      final allowed = await _requestLocationPermission();

      if (!allowed) {
        return;
      }

      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (!mounted) return;

      final point = LatLng(current.latitude, current.longitude);

      _setPosition(point);

      if (_mapReady) {
        _mapController.move(point, 17);
      }

      await _reverseGeocode(point);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lokasi perangkat berhasil digunakan.')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengambil lokasi perangkat: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // ============================================================
  // CARI ALAMAT
  // ALAMAT -> KOORDINAT
  // ============================================================

  Future<void> _searchAddress() async {
    final query = _searchController.text.trim();

    if (query.isEmpty || _searching) {
      return;
    }

    setState(() {
      _searching = true;
    });

    try {
      // PENTING:
      // geocoding 5.0 menggunakan object _geocoding.
      final locations = await _geocoding.locationFromAddress(query);

      if (locations.isEmpty) {
        throw Exception('Alamat tidak ditemukan.');
      }

      final location = locations.first;

      final lat = location.latitude;
      final lng = location.longitude;

      if (!lat.isFinite || !lng.isFinite) {
        throw Exception('Koordinat lokasi tidak valid.');
      }

      final point = LatLng(lat, lng);

      if (!mounted) return;

      _setPosition(point);

      _addressController.text = query;

      if (_mapReady) {
        _mapController.move(point, 17);
      }

      await _reverseGeocode(point);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Lokasi tidak ditemukan: $e')));
    } finally {
      if (mounted) {
        setState(() {
          _searching = false;
        });
      }
    }
  }

  // ============================================================
  // TAP PETA
  // ============================================================

  Future<void> _onMapTap(TapPosition tapPosition, LatLng point) async {
    if (!point.latitude.isFinite || !point.longitude.isFinite) {
      return;
    }

    _setPosition(point);

    await _reverseGeocode(point);
  }

  // ============================================================
  // SIMPAN LOKASI
  // ============================================================

  void _save() {
    final address = _addressController.text.trim();

    if (address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pilih titik di peta atau isi alamat lokasi terlebih dahulu.',
          ),
        ),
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

  // ============================================================
  // UI
  // ============================================================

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
          // ======================================================
          // SEARCH
          // ======================================================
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

          // ======================================================
          // MAP
          // ======================================================
          Expanded(
            child: FlutterMap(
              mapController: _mapController,

              options: MapOptions(
                initialCenter: _position,

                initialZoom: 15,

                minZoom: 3,

                maxZoom: 19,

                onMapReady: () {
                  _mapReady = true;

                  // Pastikan posisi awal benar-benar
                  // dipasang setelah map siap.
                  _mapController.move(_position, 15);
                },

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

          // ======================================================
          // ALAMAT + BUTTON
          // ======================================================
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
                      hintText: 'Alamat akan muncul setelah memilih titik.',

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
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
