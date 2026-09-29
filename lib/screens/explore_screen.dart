import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';

import 'sanggar_screen.dart';
import 'pemusik_screen.dart';
import 'booking_saya_screen.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF9F3),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFF9F3),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        title: const Text(
          'Jelajahi Seni',
          style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Temukan pelaku seni Jakarta',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF242424),
                ),
              ),

              const SizedBox(height: 8),

              const Text(
                'Jelajahi sanggar, pemusik, komunitas, '
                'dan berbagai kekayaan seni budaya Jakarta.',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.black54,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 25),

              // SANGGAR
              _ExploreCard(
                icon: Icons.theater_comedy_outlined,
                title: 'Sanggar Seni',
                description:
                    'Temukan sanggar seni dan budaya yang ada di Jakarta.',
                iconBackground: const Color(0xFFFFEBD2),
                iconColor: const Color(0xFFFF9800),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SanggarScreen()),
                  );
                },
              ),

              const SizedBox(height: 14),

              // PEMUSIK
              _ExploreCard(
                icon: Icons.music_note_outlined,
                title: 'Pemusik',
                description: 'Kenali pemusik solo dan komunitas musik Jakarta.',
                iconBackground: const Color(0xFFFFE2EC),
                iconColor: const Color(0xFFD81B60),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PemusikScreen()),
                  );
                },
              ),

              const SizedBox(height: 14),

              // KOMUNITAS
              _ExploreCard(
                icon: Icons.groups_outlined,
                title: 'Komunitas',
                description: 'Temukan komunitas seni dan budaya Jakarta.',
                iconBackground: const Color(0xFFE8EBFA),
                iconColor: const Color(0xFF3949AB),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          const PemusikScreen(initialJenis: 'komunitas'),
                    ),
                  );
                },
              ),

              const SizedBox(height: 14),

              // EVENT
              _ExploreCard(
                icon: Icons.calendar_month_outlined,
                title: 'Event',
                description: 'Lihat kegiatan dan event seni budaya Jakarta.',
                iconBackground: const Color(0xFFFFF0D7),
                iconColor: const Color(0xFFFF9800),
                onTap: () async {
                  if (!await pastikanLogin(
                    context,
                    alasan: 'Masuk untuk melihat booking kamu.',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const BookingSayaScreen(),
                    ),
                  );
                },
              ),

              const SizedBox(height: 30),

              // INFO
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF101820),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      color: Color(0xFFFFA726),
                      size: 28,
                    ),

                    SizedBox(height: 12),

                    Text(
                      'Temukan cerita seni Jakarta',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    SizedBox(height: 8),

                    Text(
                      'Kenali karya, pelaku seni, dan sanggar '
                      'yang menjaga budaya Jakarta tetap hidup.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =====================================================
// CARD JELAJAHI
// =====================================================

class _ExploreCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final Color iconBackground;
  final Color iconColor;
  final VoidCallback onTap;

  const _ExploreCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.iconBackground,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(icon, color: iconColor, size: 27),
              ),

              const SizedBox(width: 16),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF242424),
                      ),
                    ),

                    const SizedBox(height: 5),

                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: Colors.black38,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
