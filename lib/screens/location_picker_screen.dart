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
  static const _orange = Color(0xFFFF7A00);
  static const _background = Color(0xFFFFFAF4);

  final MapController _mapController = MapController();
  final Geocoding _geocoding = Geocoding(locale: const Locale('id', 'ID'));
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  LatLng _position = const LatLng(-6.200000, 106.816666);
  bool _loading = false;
  bool _searching = false;

  @override
  void initState() {
    super.initState();

    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      _position = LatLng(widget.initialLatitude!, widget.initialLongitude!);
    }

    _searchController.text = widget.initialAddress ?? '';
    _addressController.text = widget.initialAddress ?? '';

    if (widget.initialLatitude == null || widget.initialLongitude == null) {
      _useCurrentLocation(showMessage: false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<bool> _ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Layanan lokasi/GPS sedang mati.')),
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
              'Izin lokasi ditolak. Kamu tetap bisa memilih titik di peta.',
            ),
          ),
        );
      }
      return false;
    }

    return true;
  }

  Future<void> _useCurrentLocation({bool showMessage = true}) async {
    if (_loading) return;

    setState(() => _loading = true);

    try {
      final allowed = await _ensurePermission();
      if (!allowed) return;

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      final point = LatLng(position.latitude, position.longitude);

      if (!mounted) return;

      setState(() {
        _position = point;
      });

      _mapController.move(point, 17);
      await _reverseGeocode(point);

      if (showMessage && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lokasi saat ini berhasil digunakan.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal mengambil lokasi: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reverseGeocode(LatLng point) async {
    try {
      final places = await _geocoding.placemarkFromCoordinates(
        point.latitude,
        point.longitude,
      );

      if (!mounted || places.isEmpty) return;

      final p = places.first;
      final parts = <String>[
        if ((p.name ?? '').trim().isNotEmpty) p.name!.trim(),
        if ((p.street ?? '').trim().isNotEmpty) p.street!.trim(),
        if ((p.subLocality ?? '').trim().isNotEmpty) p.subLocality!.trim(),
        if ((p.locality ?? '').trim().isNotEmpty) p.locality!.trim(),
        if ((p.subAdministrativeArea ?? '').trim().isNotEmpty)
          p.subAdministrativeArea!.trim(),
        if ((p.administrativeArea ?? '').trim().isNotEmpty)
          p.administrativeArea!.trim(),
      ];

      if (parts.isNotEmpty) {
        _addressController.text = parts.toSet().join(', ');
      }
    } catch (_) {
      // Reverse geocoding boleh gagal; pengguna masih dapat mengisi alamat manual.
    }
  }

  Future<void> _searchAddress() async {
    final query = _searchController.text.trim();
    if (query.isEmpty || _searching) return;

    setState(() => _searching = true);

    try {
      final locations = await _geocoding.locationFromAddress(query);

      if (locations.isEmpty) {
        throw Exception('Lokasi tidak ditemukan.');
      }

      final location = locations.first;
      final point = LatLng(location.latitude, location.longitude);

      if (!mounted) return;

      setState(() {
        _position = point;
        _addressController.text = query;
      });

      _mapController.move(point, 17);
      await _reverseGeocode(point);

      // Kalau reverse geocoding menghasilkan alamat yang lebih lengkap,
      // pengguna tetap dapat mengeditnya.
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Lokasi tidak ditemukan: $e')));
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _onMapTap(TapPosition _, LatLng point) async {
    setState(() => _position = point);
    await _reverseGeocode(point);
  }

  void _save() {
    final address = _addressController.text.trim();

    if (address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Isi nama gedung/alamat lokasi terlebih dahulu.'),
        ),
      );
      return;
    }

    Navigator.pop(
      context,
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
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _searching ? null : _searchAddress,
                  icon: _searching
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search),
                ),
              ],
            ),
          ),
          Expanded(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _position,
                initialZoom: 15,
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
                      width: 48,
                      height: 48,
                      child: const Icon(
                        Icons.location_on,
                        size: 46,
                        color: _orange,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Nama gedung / alamat acara',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _addressController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText:
                          'Contoh: Gedung Kesenian Jakarta, Jl. Gedung Kesenian No. 1',
                      filled: true,
                      fillColor: _background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _loading ? null : _useCurrentLocation,
                          icon: const Icon(Icons.my_location_rounded),
                          label: Text(
                            _loading ? 'Mengambil...' : 'Lokasi Saya',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _save,
                          style: FilledButton.styleFrom(
                            backgroundColor: _orange,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.check_rounded),
                          label: const Text('Simpan Lokasi'),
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
