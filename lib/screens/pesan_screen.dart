import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/supabase_service.dart';
import 'detail_pemusik_screen.dart';
import 'detail_sanggar_screen.dart';

class PesanScreen extends StatefulWidget {
  const PesanScreen({super.key});

  @override
  State<PesanScreen> createState() => _PesanScreenState();
}

class _PesanScreenState extends State<PesanScreen> {
  int selectedTab = 0;
  String search = '';

  Future<List<Map<String, dynamic>>> _loadItems() {
    return selectedTab == 0
        ? SupabaseService.getSanggar(search: search)
        : SupabaseService.getPemusik(search: search);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        title: const Text('Pesan'),
        backgroundColor: const Color(0xFFFFFAF4),
        elevation: 0,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Sanggar')),
                ButtonSegment(value: 1, label: Text('Pemusik')),
              ],
              selected: {selectedTab},
              onSelectionChanged: (values) => setState(() {
                selectedTab = values.first;
                search = '';
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (value) => setState(() => search = value.trim()),
              decoration: InputDecoration(
                hintText: 'Cari sanggar atau pemusik...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _loadItems(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.orange),
                  );
                }
                if (snapshot.hasError) {
                  return const Center(child: Text('Gagal memuat daftar.'));
                }
                final items = snapshot.data ?? [];
                if (items.isEmpty) {
                  return const Center(
                    child: Text('Belum ada pilihan yang ditemukan.'),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final name = selectedTab == 0
                        ? item['nama_sanggar']?.toString() ?? 'Sanggar'
                        : item['nama_musisi']?.toString() ??
                              item['nama_panggung']?.toString() ??
                              'Pemusik';
                    return ListTile(
                      tileColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: CircleAvatar(
                        backgroundImage:
                            (item['foto_url']?.toString().isNotEmpty ?? false)
                            // Avatar 40 dp: cache disk + decode kecil.
                            ? ResizeImage(
                                CachedNetworkImageProvider(
                                  item['foto_url'].toString(),
                                ),
                                width:
                                    (40 *
                                            MediaQuery.devicePixelRatioOf(
                                              context,
                                            ))
                                        .ceil(),
                              )
                            : null,
                        child: item['foto_url']?.toString().isNotEmpty ?? false
                            ? null
                            : Icon(
                                selectedTab == 0
                                    ? Icons.theater_comedy
                                    : Icons.music_note,
                              ),
                      ),
                      title: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: const Text('Buka detail dan kirim pesan'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => selectedTab == 0
                                ? DetailSanggarScreen(
                                    sanggarId: item['id'].toString(),
                                  )
                                : DetailPemusikScreen(data: item),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
