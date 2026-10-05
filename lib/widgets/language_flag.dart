import 'package:flutter/material.dart';

class LanguageFlag extends StatelessWidget {
  final String languageCode;
  final double width;
  final double height;

  const LanguageFlag({
    super.key,
    required this.languageCode,
    this.width = 28,
    this.height = 19,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(painter: _FlagPainter(languageCode == 'en')),
      ),
    );
  }
}

class _FlagPainter extends CustomPainter {
  final bool english;

  const _FlagPainter(this.english);

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint()..style = PaintingStyle.fill;

    if (!english) {
      paint.color = const Color(0xFFE53935);
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height / 2), paint);
      paint.color = Colors.white;
      canvas.drawRect(
        Rect.fromLTWH(0, size.height / 2, size.width, size.height / 2),
        paint,
      );
    } else {
      paint.color = const Color(0xFF1A237E);
      canvas.drawRect(bounds, paint);

      paint.color = Colors.white;
      paint.strokeWidth = size.height * 0.38;
      paint.strokeCap = StrokeCap.square;
      canvas.drawLine(
        const Offset(0, 0),
        Offset(size.width, size.height),
        paint,
      );
      canvas.drawLine(Offset(size.width, 0), Offset(0, size.height), paint);

      paint.color = const Color(0xFFE53935);
      paint.strokeWidth = size.height * 0.18;
      canvas.drawLine(
        const Offset(0, 0),
        Offset(size.width, size.height),
        paint,
      );
      canvas.drawLine(Offset(size.width, 0), Offset(0, size.height), paint);

      paint.color = Colors.white;
      paint.strokeWidth = size.height * 0.42;
      canvas.drawLine(
        Offset(size.width / 2, 0),
        Offset(size.width / 2, size.height),
        paint,
      );
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        paint,
      );
      paint.color = const Color(0xFFE53935);
      paint.strokeWidth = size.height * 0.2;
      canvas.drawLine(
        Offset(size.width / 2, 0),
        Offset(size.width / 2, size.height),
        paint,
      );
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FlagPainter oldDelegate) {
    return oldDelegate.english != english;
  }
}
