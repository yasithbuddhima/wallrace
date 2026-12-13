import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'game.dart';
import 'game_theme.dart';

class Board extends StatelessWidget {
  const Board({
    super.key,
    required this.game,
    required this.tool,
    required this.preview,
    required this.enabled,
    this.keyboardCursor,
    required this.move,
    required this.selectAnchor,
  });

  final Game game;
  final ActionKind tool;
  final GameAction? preview;
  final bool enabled;
  final int? keyboardCursor;
  final ValueChanged<int> move;
  final void Function(int, int) selectAnchor;

  @override
  Widget build(BuildContext context) {
    final moves = enabled && tool == ActionKind.move
        ? game.destinations(game.turn)
        : <int>{};
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F10),
        border: Border.all(color: const Color(0xFF344241)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final unit = constraints.maxWidth / size;
            final gap = math.max(2.0, unit * .06);
            return Stack(
              children: [
                for (var cell = 0; cell < size * size; cell++)
                  tile(cell, unit, gap, moves.contains(cell)),
                for (final wall in game.walls) wallLine(wall, unit, accent),
                if (preview case final wall?)
                  wallLine(
                    wall,
                    unit,
                    game.errorFor(wall) == null
                        ? jade
                        : Colors.deepOrangeAccent,
                  ),
                if (enabled && tool != ActionKind.move)
                  for (var row = 0; row < size - 1; row++)
                    for (var col = 0; col < size - 1; col++)
                      anchor(row, col, unit),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget tile(int cell, double unit, double gap, bool reachable) {
    final row = cell ~/ size;
    final col = cell % size;
    final tileName = String.fromCharCode(65 + col) + (row + 1).toString();
    final player = game.positions.indexOf(cell);
    final focused = tool == ActionKind.move && keyboardCursor == cell;
    final isCenter = game.centerRush && cell == center;
    final tint = isCenter
        ? accent.withAlpha(47)
        : game.centerRush
            ? const Color(0xFF23312F)
            : row == 0
                ? blue.withAlpha(54)
                : row == size - 1
                    ? jade.withAlpha(53)
                    : const Color(0xFF23312F);
    return Positioned(
      left: col * unit + gap / 2,
      top: row * unit + gap / 2,
      width: unit - gap,
      height: unit - gap,
      child: Semantics(
        container: true,
        label: player >= 0 ? names[player] + ' on ' + tileName : tileName,
        button: reachable,
        selected: focused ? true : null,
        child: Material(
          color: reachable ? const Color(0xFF39504A) : tint,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(unit * .13),
            side: focused
                ? const BorderSide(color: accent, width: 2)
                : BorderSide.none,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(unit * .13),
            onTap: reachable ? () => move(cell) : null,
            child: Center(
              child: player >= 0
                  ? Container(
                      width: unit * .64,
                      height: unit * .64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-.4, -.5),
                          colors: [
                            Colors.white,
                            colors[player],
                            colors[player].withAlpha(150),
                          ],
                          stops: const [0, .55, 1],
                        ),
                        border: Border.all(color: colors[player]),
                        boxShadow: [
                          BoxShadow(
                            color: colors[player].withAlpha(85),
                            blurRadius: unit * .23,
                          ),
                        ],
                      ),
                    )
                  : reachable
                      ? Icon(Icons.circle, size: unit * .23, color: jade)
                      : isCenter
                          ? Icon(Icons.adjust, size: unit * .45, color: accent)
                          : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget wallLine(GameAction wall, double unit, Color color) {
    final h = wall.kind == ActionKind.horizontal;
    final thickness = math.max(4.0, unit * .12);
    final length = 2 * unit - 4;
    return Positioned(
      left: h ? wall.col * unit + 2 : (wall.col + 1) * unit - thickness / 2,
      top: h ? (wall.row + 1) * unit - thickness / 2 : wall.row * unit + 2,
      width: h ? length : thickness,
      height: h ? thickness : length,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(thickness),
            boxShadow: [BoxShadow(color: color.withAlpha(65), blurRadius: 5)],
          ),
        ),
      ),
    );
  }

  Widget anchor(int row, int col, double unit) => Positioned(
        left: (col + .5) * unit,
        top: (row + .5) * unit,
        width: unit,
        height: unit,
        child: Semantics(
          label: 'Wall at row ' +
              (row + 1).toString() +
              ', column ' +
              (col + 1).toString(),
          button: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(unit),
              onTap: () => selectAnchor(row, col),
              child: Center(
                child: keyboardCursor == row * size + col
                    ? Icon(Icons.adjust, color: accent, size: unit * .49)
                    : Icon(Icons.add, color: muted, size: unit * .30),
              ),
            ),
          ),
        ),
      );
}
