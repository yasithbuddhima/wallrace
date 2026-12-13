import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'board.dart';
import 'engine.dart';
import 'game.dart';
import 'game_theme.dart';
import 'replays.dart';

class ReplayLibrary extends StatefulWidget {
  const ReplayLibrary({super.key, required this.store});
  final ReplayStore store;

  @override
  State<ReplayLibrary> createState() => _ReplayLibraryState();
}

class _ReplayLibraryState extends State<ReplayLibrary> {
  late Future<List<MatchReplay>> results = widget.store.load();

  Future<void> delete(MatchReplay replay) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this replay?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      results = widget.store.remove(replay).then((_) => widget.store.load());
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Replays')),
        body: FutureBuilder<List<MatchReplay>>(
          future: results,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () =>
                      setState(() => results = widget.store.load()),
                  child: const Text('Could not load replays. Retry'),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final replays = snapshot.data!;
            if (replays.isEmpty) {
              return const Center(
                  child: Text('Save a replay after a match to see it here.'));
            }
            return ListView.builder(
              itemCount: replays.length,
              itemBuilder: (context, index) {
                final replay = replays[index];
                final date = MaterialLocalizations.of(context)
                    .formatShortDate(replay.savedAt);
                return ListTile(
                  title: Text(replay.label),
                  subtitle: Text(date +
                      ' · ' +
                      replay.actions.length.toString() +
                      ' moves'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => ReplayViewer(replay: replay)),
                  ),
                  trailing: IconButton(
                    tooltip: 'Delete replay',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => delete(replay),
                  ),
                );
              },
            );
          },
        ),
      );
}

class ReplayViewer extends StatefulWidget {
  const ReplayViewer({super.key, required this.replay});
  final MatchReplay replay;

  @override
  State<ReplayViewer> createState() => _ReplayViewerState();
}

class _ReplayViewerState extends State<ReplayViewer> {
  late final frames = widget.replay.frames();
  late final grades = compute(_gradeReplay, widget.replay);
  int index = 0;

  String get positionLabel {
    if (index == 0) return 'Starting position';
    if (index > widget.replay.actions.length) {
      return names[widget.replay.timedOutPlayer!] + ' ran out of time.';
    }
    return 'Move ' +
        index.toString() +
        ' · ' +
        actionLabel(widget.replay.actions[index - 1]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.replay.label + ' replay')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Board(
                      game: frames[index],
                      tool: ActionKind.move,
                      preview: null,
                      enabled: false,
                      move: (_) {},
                      selectAnchor: (row, col) {},
                    ),
                    const SizedBox(height: 12),
                    Text(positionLabel, textAlign: TextAlign.center),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Previous move',
                          onPressed:
                              index == 0 ? null : () => setState(() => index--),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: Slider(
                            value: index.toDouble(),
                            max: (frames.length - 1).toDouble(),
                            divisions: frames.length - 1,
                            label: index.toString(),
                            onChanged: (value) =>
                                setState(() => index = value.round()),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next move',
                          onPressed: index == frames.length - 1
                              ? null
                              : () => setState(() => index++),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    if (index > 0 && index <= widget.replay.actions.length)
                      FutureBuilder<List<MoveGrade>>(
                        future: grades,
                        builder: (context, snapshot) {
                          if (snapshot.hasError)
                            return const Text('Move grades are unavailable.');
                          if (!snapshot.hasData)
                            return const Text('Analyzing moves…');
                          final grade = snapshot.data![index - 1];
                          return Text(
                            names[grade.player] +
                                ' · ' +
                                grade.accuracy.toStringAsFixed(0) +
                                '% accuracy\nEngine suggestion · ' +
                                actionLabel(grade.suggested),
                          );
                        },
                      ),
                    if (index == frames.length - 1)
                      Text(names[frames.last.winner!] + ' wins',
                          textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

List<MoveGrade> _gradeReplay(MatchReplay replay) =>
    analyzeMatch(replay.centerRush, replay.actions);
