/// The screen's four colours and their 2-bit codes.
enum InkColor {
  black(0, 0xFF000000),
  white(1, 0xFFFFFFFF),
  yellow(2, 0xFFFFFF00),
  red(3, 0xFFFF0000)
  ;

  final int code;
  final int argb;

  const InkColor(this.code, this.argb);
}
