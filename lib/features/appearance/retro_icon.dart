import 'package:material_ui/material_ui.dart';

enum RetroGlyph {
  chat([
    '.#######.',
    '##.....##',
    '#.......#',
    '#.#.#.#.#',
    '#.......#',
    '#########',
    '..##.....',
    '..#......',
    '.........',
  ]),
  calendar([
    '..#...#..',
    '.#######.',
    '#.#...#.#',
    '#########',
    '#.......#',
    '#.#.#.#.#',
    '#...#...#',
    '#.......#',
    '#########',
  ]),
  journal([
    '####.####',
    '#..###..#',
    '#...#...#',
    '#.#.#.#.#',
    '#...#...#',
    '#.#.#.#.#',
    '#...#...#',
    '####.####',
    '....#....',
  ]),
  flag([
    '.######..',
    '.#....##.',
    '.#.....##',
    '.#....##.',
    '.######..',
    '.#.......',
    '.#.......',
    '.#.......',
    '####.....',
  ]),
  timeline([
    '........#',
    '.......##',
    '......##.',
    '...#.##..',
    '..###....',
    '.##.#....',
    '##.......',
    '#........',
    '.........',
  ]),
  photo([
    '#########',
    '#.......#',
    '#.##....#',
    '#.##....#',
    '#....#..#',
    '#...###.#',
    '#.#..####',
    '####.####',
    '#########',
  ]),
  heart([
    '.##...##.',
    '####.####',
    '#########',
    '#########',
    '.#######.',
    '..#####..',
    '...###...',
    '....#....',
    '.........',
  ]),
  reaction([
    '.###..#..',
    '##...###.',
    '#.....#..',
    '#.#...#.#',
    '#.......#',
    '#.#####.#',
    '##.###.##',
    '.#######.',
    '.........',
  ]);

  const RetroGlyph(this.rows);
  final List<String> rows;
}

class RetroIcon extends StatelessWidget {
  const RetroIcon(this.glyph, {super.key, required this.color, this.size = 20});

  final RetroGlyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _RetroIconPainter(glyph, color),
  );
}

class _RetroIconPainter extends CustomPainter {
  const _RetroIconPainter(this.glyph, this.color);

  final RetroGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pixel = (size.shortestSide / glyph.rows.length).floorToDouble();
    if (pixel == 0) return;
    final inset = (size.shortestSide - pixel * glyph.rows.length) / 2;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    for (final (y, row) in glyph.rows.indexed) {
      for (var x = 0; x < row.length; x++) {
        if (row[x] == '#') {
          canvas.drawRect(
            Rect.fromLTWH(inset + x * pixel, inset + y * pixel, pixel, pixel),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_RetroIconPainter oldDelegate) =>
      glyph != oldDelegate.glyph || color != oldDelegate.color;
}
