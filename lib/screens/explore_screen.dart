import 'package:flutter/material.dart';
import '../auth/auth_guard.dart';

import 'sanggar_screen.dart';
import 'pemusik_screen.dart';
import 'booking_saya_screen.dart';
import '../l10n/localized_text.dart';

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
        title: Text(
          tr('Jelajahi Seni', 'Explore Arts'),
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Temukan pelaku seni Jakarta', 'Discover Jakarta artists'),
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF242424),
                ),
              ),

              const SizedBox(height: 8),

              Text(
                tr(
                  'Jelajahi sanggar, pemusik, komunitas, '
                      'dan berbagai kekayaan seni budaya Jakarta.',
                  'Explore studios, musicians, communities and the rich arts and culture of Jakarta.',
                ),
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.black54,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 25),

              // SANGGAR
              _ExploreCard(
                icon: Icons.theater_comedy_outlined,
                title: tr('Sanggar Seni', 'Art Studios'),
                description: tr(
                  'Temukan sanggar seni dan budaya yang ada di Jakarta.',
                  'Find arts and culture studios in Jakarta.',
                ),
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
                title: tr('Pemusik', 'Musicians'),
                description: tr(
                  'Kenali pemusik solo dan komunitas musik Jakarta.',
                  'Meet solo musicians and music communities in Jakarta.',
                ),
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
                title: tr('Komunitas', 'Communities'),
                description: tr(
                  'Temukan komunitas seni dan budaya Jakarta.',
                  'Find arts and culture communities in Jakarta.',
                ),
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
                title: tr('Event', 'Events'),
                description: tr(
                  'Lihat kegiatan dan event seni budaya Jakarta.',
                  'See arts and culture activities and events in Jakarta.',
                ),
                iconBackground: const Color(0xFFFFF0D7),
                iconColor: const Color(0xFFFF9800),
                onTap: () async {
                  if (!await pastikanLogin(
                    context,
                    alasan: tr(
                      'Masuk untuk melihat booking kamu.',
                      'Sign in to see your bookings.',
                    ),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      color: Color(0xFFFFA726),
                      size: 28,
                    ),

                    const SizedBox(height: 12),

                    Text(
                      tr(
                        'Temukan cerita seni Jakarta',
                        'Discover Jakarta art stories',
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      tr(
                        'Kenali karya, pelaku seni, dan sanggar '
                            'yang menjaga budaya Jakarta tetap hidup.',
                        'Get to know the works, artists and studios that keep Jakarta culture alive.',
                      ),
                      style: const TextStyle(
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
