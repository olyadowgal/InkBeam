import 'package:flutter/material.dart';

/// Four squares in the inks of the display on a dark tile. The same in both themes.
class AppLogo extends StatelessWidget {
  const AppLogo({this.size = 34, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: const CustomPaint(painter: LogoPainter()),
  );
}

/// Draws the logo on a square canvas. Also used to render the launcher icons, so it needs no context.
class LogoPainter extends CustomPainter {
  const LogoPainter({this.rounded = true});

  /// Off for icons that the platform masks itself.
  final bool rounded;

  static const _grid = 40.0;
  static const _squareSize = Size.square(11);
  static const _squares = [
    (Offset(8, 8), Color(0xFFFFFFFF)),
    (Offset(21, 8), Color(0xFFF2C200)),
    (Offset(8, 21), Color(0xFFD32F2F)),
    (Offset(21, 21), Color(0xFF777777)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / _grid);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & const Size.square(_grid), Radius.circular(rounded ? 9 : 0)),
      Paint()..color = const Color(0xFF1B1B1B),
    );
    for (final (position, color) in _squares) {
      canvas.drawRect(position & _squareSize, Paint()..color = color);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoPainter oldDelegate) => oldDelegate.rounded != rounded;
}
