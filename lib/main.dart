import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'engine.dart';
import 'game.dart';
import 'lan_host.dart';
import 'lan_invite.dart';
import 'puzzles.dart';

const background = Color(0xFF101617);
const panel = Color(0xFF192223);
const muted = Color(0xFFADBCB7);
const accent = Color(0xFFE4F49A);
const jade = Color(0xFF91E8C2);
const blue = Color(0xFF9FB9FF);
const colors = [jade, blue, Color(0xFFFFBB8F), Color(0xFFF3A4D0)];
const names = ['Jade', 'Blue', 'Amber', 'Rose'];
void main() => runApp(const Wallrace());

class Wallrace extends StatelessWidget {
  const Wallrace({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Wallrace',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: accent,
            brightness: Brightness.dark,
          ).copyWith(primary: accent, surface: panel),
          scaffoldBackgroundColor: background,
          useMaterial3: true,
        ),
        home: const MatchPage(),
      );
}

enum Mode {
  duel('Local duel', Icons.people_outline),
  bot('Offline bot', Icons.memory),
  puzzle('Puzzles', Icons.extension_outlined),
  centerRush('Center Rush', Icons.center_focus_strong),
  multiplayer('Multiplayer', Icons.wifi);

  const Mode(this.label, this.icon);
  final String label;
  final IconData icon;
}

class MatchPage extends StatefulWidget {
  const MatchPage({super.key, this.connectToPeer = connectLanSocket});

  final WebSocketChannel Function(Uri) connectToPeer;

  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  Mode mode = Mode.duel;
  Game game = Game();
  final history = <GameAction>[];
  ActionKind tool = ActionKind.move;
  GameAction? preview;
  String? message;
  int bot = 0;
  int botSeat = 1;
  int? disconnectedPlayer;
  int puzzleIndex = 0;
  int puzzleMoves = 0;
  bool showPuzzleHint = false;
  int generation = 0;
  bool thinking = false;
  bool analyzing = false;
  bool awaitingPeer = false;
  bool rematchRequested = false;
  bool opponentRematch = false;
  int? seat;
  List<LanInvite> roomInvites = const [];
  String? networkStatus;
  WebSocketChannel? channel;
  LanHost? lanHost;
  Timer? connectDeadline;
  bool localBlitz = false;
  bool hostBlitz = false;
  bool timedMatch = false;
  int? timedOutPlayer;
  Timer? clockTicker;
  Timer? clockEnd;
  Stopwatch? clockWatch;
  Duration clockLimit = Duration.zero;
  final invite = TextEditingController();

  bool get canTakeOver =>
      mode == Mode.multiplayer &&
      disconnectedPlayer != null &&
      game.winner == null;

  bool get inLanLobby =>
      mode == Mode.multiplayer &&
      seat == null &&
      game.winner == null &&
      !canTakeOver;

  bool get versusBot => mode == Mode.bot || mode == Mode.puzzle;
  Puzzle get puzzle => puzzles[puzzleIndex];
  bool get puzzleSolved => mode == Mode.puzzle && game.winner == 0;
  bool get puzzleFailed =>
      mode == Mode.puzzle &&
      (game.winner == 1 ||
          (game.winner == null && puzzleMoves >= puzzle.moves));

  bool get canPlay =>
      game.winner == null &&
      !puzzleFailed &&
      !thinking &&
      !awaitingPeer &&
      (mode != Mode.multiplayer || seat == game.turn) &&
      (!versusBot || game.turn != botSeat);

  @override
  void dispose() {
    generation++;
    stopClock();
    closeConnection();
    invite.dispose();
    super.dispose();
  }

  void start(Mode next) {
    generation++;
    closeConnection();
    setState(() {
      mode = next;
      resetRound();
      networkStatus = null;
      roomInvites = const [];
    });
    if (timedMatch) startClock(blitzTurnLimit, local: true);
  }

  void resetRound({int? player}) {
    game = mode == Mode.puzzle
        ? puzzle.newGame()
        : Game(centerRush: mode == Mode.centerRush);
    stopClock();
    timedMatch = localBlitz && (mode == Mode.duel || mode == Mode.bot);
    timedOutPlayer = null;
    puzzleMoves = 0;
    showPuzzleHint = false;
    history.clear();
    botSeat = 1;
    disconnectedPlayer = null;
    tool = ActionKind.move;
    preview = null;
    message = null;
    thinking = false;
    analyzing = false;
    awaitingPeer = false;
    rematchRequested = false;
    opponentRematch = false;
    seat = player;
  }

  void requestRematch() {
    if (channel == null ||
        seat == null ||
        rematchRequested ||
        game.winner == null) return;
    setState(() => rematchRequested = true);
    channel?.sink.add(jsonEncode(['rematch']));
  }

  void accept(GameAction action) {
    final player = game.turn;
    final error = game.play(action);
    setState(() {
      awaitingPeer = false;
      message = error;
      if (error == null) {
        history.add(action);
        if (mode == Mode.puzzle && player == 0) puzzleMoves++;
        tool = ActionKind.move;
        preview = null;
        stopClock();
        if (timedMatch && mode != Mode.multiplayer && game.winner == null) {
          startClock(blitzTurnLimit, local: true);
        }
      }
    });
  }

  Future<void> submit(GameAction action) async {
    if (!canPlay) return;
    if (clockEnd != null && clockSeconds == 0) {
      timeoutTurn(game.turn);
      return;
    }
    final error = game.errorFor(action);
    if (error != null) {
      setState(() => message = error);
      return;
    }
    if (mode == Mode.multiplayer) {
      setState(() => awaitingPeer = true);
      channel?.sink.add(jsonEncode(encodeAction(action)));
      return;
    }
    accept(action);
    await playBotTurn();
  }

  Future<void> playBotTurn() async {
    if (!versusBot ||
        game.turn != botSeat ||
        game.winner != null ||
        puzzleFailed ||
        thinking) return;
    final current = generation;
    final snapshot = game.copy();
    final opponent = mode == Mode.puzzle ? puzzleBot : bot;
    setState(() => thinking = true);
    try {
      final reply = await compute(_botTurn, (snapshot, opponent));
      if (!mounted || current != generation || game.winner != null) return;
      accept(reply);
    } catch (_) {
      if (!mounted || current != generation || game.winner != null) return;
      // Keep the match playable if background computation fails.
      accept(game.legalActions().first);
    } finally {
      if (mounted && current == generation) setState(() => thinking = false);
    }
  }

  int get clockSeconds {
    final elapsed = clockWatch?.elapsedMilliseconds ?? 0;
    return (math.max(0, clockLimit.inMilliseconds - elapsed) + 999) ~/ 1000;
  }

  void startClock(Duration limit, {required bool local}) {
    stopClock();
    clockLimit = limit;
    clockWatch = Stopwatch()..start();
    var lastSeconds = clockSeconds;
    clockTicker = Timer.periodic(const Duration(milliseconds: 150), (_) {
      final seconds = clockSeconds;
      if (lastSeconds != seconds && mounted) {
        lastSeconds = seconds;
        setState(() {});
      }
    });
    if (local) {
      final player = game.turn;
      clockEnd = Timer(limit, () => timeoutTurn(player));
    }
  }

  void stopClock() {
    clockTicker?.cancel();
    clockTicker = null;
    clockEnd?.cancel();
    clockEnd = null;
    clockWatch?.stop();
    clockWatch = null;
  }

  void timeoutTurn(int player) {
    if (!mounted || !game.forfeitTurn(player)) return;
    setState(() {
      stopClock();
      timedOutPlayer = player;
      thinking = false;
      awaitingPeer = false;
      preview = null;
      message = names[player] + ' ran out of time.';
    });
  }

  void setLocalBlitz(bool enabled) {
    setState(() {
      localBlitz = enabled;
      timedMatch = enabled;
      if (enabled) {
        startClock(blitzTurnLimit, local: true);
      } else {
        stopClock();
      }
    });
  }

  void closeConnection() {
    connectDeadline?.cancel();
    connectDeadline = null;
    final socket = channel;
    final host = lanHost;
    channel = null;
    lanHost = null;
    socket?.sink.close().ignore();
    host?.close().ignore();
  }

  Future<void> hostGame() async {
    start(Mode.multiplayer);
    final current = generation;
    setState(() => networkStatus = 'Opening a Wi-Fi game…');
    try {
      final host = await openLanHost();
      if (!mounted || generation != current) {
        await host.close();
        return;
      }
      lanHost = host;
      await connect(
        Uri(
          scheme: 'ws',
          host: '127.0.0.1',
          port: host.port,
          path: '/ws',
          queryParameters: {'mode': 'create', if (hostBlitz) 'blitz': '1'},
        ),
        current,
      );
    } catch (_) {
      disconnected(current,
          'Could not host. Connect to Wi-Fi or turn on a phone hotspot.');
    }
  }

  Future<void> joinGame() async {
    final code = LanInvite.tryParse(invite.text);
    if (code == null) {
      setState(() => message = 'Enter the full invite code from the host.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    start(Mode.multiplayer);
    final current = generation;
    setState(() => networkStatus = 'Connecting…');
    await connect(code.endpoint, current);
  }

  Future<void> connect(Uri address, int current) async {
    const connectError =
        'Could not connect. Check that both devices are on the same Wi-Fi or hotspot.';
    try {
      final socket = widget.connectToPeer(address);
      channel = socket;
      connectDeadline = Timer(const Duration(seconds: 8), () {
        if (identical(channel, socket)) disconnected(current, connectError);
      });
      socket.stream.listen(
        (data) {
          if (!mounted || generation != current || !identical(channel, socket))
            return;
          try {
            final packet = jsonDecode(data as String) as List;
            switch (packet.first) {
              case 'waiting':
                final host = lanHost;
                if (host == null)
                  throw const FormatException('Unexpected waiting packet');
                final code = packet[1] as String;
                connectDeadline?.cancel();
                setState(() {
                  roomInvites = [
                    for (final address in host.addresses)
                      LanInvite(address, host.port, code),
                  ];
                  networkStatus = 'Waiting for your friend…';
                });
              case 'ready':
                final player = packet[1] as int;
                if (player != 0 && player != 1)
                  throw const FormatException('Invalid player');
                connectDeadline?.cancel();
                setState(() {
                  seat = player;
                  roomInvites = const [];
                  networkStatus = null;
                  message = null;
                });
              case 'rematch-vote':
                if (packet[1] != seat) setState(() => opponentRematch = true);
              case 'rematch':
                final player = packet[1] as int;
                if (seat == null || player != 1 - seat!) {
                  throw const FormatException('Invalid rematch seat');
                }
                setState(() => resetRound(player: player));
              case 'clock':
                final milliseconds = packet[1] as int;
                if (milliseconds <= 0 ||
                    milliseconds > blitzTurnLimit.inMilliseconds) {
                  throw const FormatException('Invalid blitz clock');
                }
                setState(() {
                  timedMatch = true;
                  startClock(Duration(milliseconds: milliseconds),
                      local: false);
                });
              case 'timeout':
                timeoutTurn(packet[1] as int);
              case 'action':
                accept(decodeAction(packet[1]));
              case 'error':
                final reason = packet[1] as String;
                if (seat == null) {
                  disconnected(current, reason);
                } else {
                  setState(() {
                    awaitingPeer = false;
                    rematchRequested = false;
                    message = reason;
                  });
                }
              case 'left':
                disconnected(current, packet[1] as String);
            }
          } catch (_) {
            disconnected(current, 'The host sent an invalid message.');
          }
        },
        onError: (Object error) {
          if (identical(channel, socket)) disconnected(current, connectError);
        },
        onDone: () {
          if (identical(channel, socket))
            disconnected(current, 'Connection closed.');
        },
      );
      await socket.ready;
    } catch (_) {
      if (generation == current && networkStatus != null) {
        disconnected(current, connectError);
      }
    }
  }

  void disconnected(int current, String reason) {
    if (!mounted || generation != current) return;
    closeConnection();
    setState(() {
      if (game.winner == null) disconnectedPlayer ??= seat;
      stopClock();
      seat = null;
      preview = null;
      tool = ActionKind.move;
      roomInvites = const [];
      awaitingPeer = false;
      rematchRequested = false;
      opponentRematch = false;
      networkStatus = null;
      if (game.winner == null) message = reason;
    });
  }

  void finishAgainstBot() {
    if (!canTakeOver) return;
    final player = disconnectedPlayer!;
    setState(() {
      mode = Mode.bot;
      botSeat = 1 - player;
      seat = player;
      disconnectedPlayer = null;
      message = null;
    });
    if (timedMatch) startClock(blitzTurnLimit, local: true);
    unawaited(playBotTurn());
  }

  Future<void> copyInvite(LanInvite code) async {
    final current = generation;
    await Clipboard.setData(ClipboardData(text: code.toString()));
    if (!mounted || current != generation) return;
    setState(() => message = 'Invite code copied.');
  }

  Future<void> showAnalysis() async {
    setState(() => analyzing = true);
    final current = generation;
    final round = game;
    try {
      final grades = await compute(_analyze, (
        game.centerRush,
        List<GameAction>.of(history),
      ));
      if (!mounted || current != generation || !identical(game, round)) return;
      await showDialog<void>(
        context: context,
        builder: (context) =>
            AnalysisDialog(grades: grades, players: game.positions.length),
      );
    } catch (_) {
      if (mounted && current == generation && identical(game, round)) {
        setState(() => message = 'Analysis could not finish. Try again.');
      }
    } finally {
      if (mounted && current == generation && identical(game, round))
        setState(() => analyzing = false);
    }
  }

  void selectAnchor(int row, int col) {
    final selection = (kind: tool, row: row, col: col);
    setState(() {
      preview = selection;
      message = game.errorFor(selection);
    });
  }

  String get headline {
    if (puzzleSolved) return 'Puzzle solved';
    if (puzzleFailed) return 'Try this puzzle again';
    if (mode == Mode.puzzle) return puzzle.title;
    if (game.winner case final player?) return names[player] + ' wins';
    if (networkStatus != null && seat == null) return networkStatus!;
    if (canTakeOver) return 'Wi-Fi match disconnected';
    if (mode == Mode.multiplayer && seat == null) return 'Play over Wi-Fi';
    if (thinking) return botName(bot) + ' is thinking';
    return names[game.turn] + ' to play';
  }

  String get instruction {
    if (message != null) return message!;
    if (puzzleSolved)
      return 'Jade reached the goal in ' +
          puzzleMoves.toString() +
          (puzzleMoves == 1 ? ' move.' : ' moves.');
    if (puzzleFailed)
      return 'Reset the starting position to try a different move.';
    if (mode == Mode.puzzle && !thinking && tool == ActionKind.move) {
      final remaining = puzzle.moves - puzzleMoves;
      return 'Get Jade to the goal in ' +
          remaining.toString() +
          (remaining == 1 ? ' move.' : ' moves.');
    }
    if (rematchRequested) return 'Waiting for your opponent to accept.';
    if (opponentRematch) return 'Your opponent wants a rematch.';
    if (game.winner != null) return 'Open analysis to review your decisions.';
    if (roomInvites.isNotEmpty)
      return 'Have your friend enter the invite code on the same network.';
    if (mode == Mode.multiplayer && seat == null) {
      return supportsLanHosting
          ? 'Connect both devices to the same Wi-Fi or phone hotspot.'
          : 'Join a Wi-Fi game hosted by the Android app.';
    }
    if (mode == Mode.multiplayer && seat != game.turn)
      return 'Waiting for your opponent.';
    if (thinking || awaitingPeer) return 'Waiting for the move.';
    if (tool != ActionKind.move)
      return 'Select a groove intersection, then place your wall.';
    return 'Move to a highlighted tile or place a wall.';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1030),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.grid_on, color: accent, size: 27),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Wallrace',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.5,
                                ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('How to play'),
                              content: const Text(
                                'Reach the opposite edge first. Each turn, move your orb or spend one wall. '
                                'Jump an adjacent opponent when the path is clear. When the jump is blocked, '
                                'you can move diagonally around them through an open edge. Walls block two '
                                'edges and must leave every player a route.\n\n'
                                'In Center Rush, four players start from different edges with five walls '
                                'each. The first player on the center tile wins. A player without a legal '
                                'action is skipped.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Done'),
                                ),
                              ],
                            ),
                          ),
                          icon: const Icon(Icons.help_outline, size: 18),
                          label: const Text('Rules'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final item in Mode.values)
                          ChoiceChip(
                            showCheckmark: false,
                            avatar: Icon(item.icon, size: 16),
                            label: Text(item.label),
                            selected: mode == item,
                            onSelected: (selected) {
                              if (selected) start(item);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final controls = controlPanel();
                        if (inLanLobby) {
                          return Align(
                            alignment: Alignment.topLeft,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 540),
                              child: controls,
                            ),
                          );
                        }
                        final board = Board(
                          game: game,
                          tool: tool,
                          preview: preview,
                          enabled: canPlay,
                          move: (cell) => submit(moveTo(cell)),
                          selectAnchor: selectAnchor,
                        );
                        if (constraints.maxWidth < 760) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              board,
                              const SizedBox(height: 16),
                              controls
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 6, child: board),
                            const SizedBox(width: 22),
                            Expanded(flex: 4, child: controls),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  String playerLabel(int player) {
    if (versusBot && player == botSeat) return names[player] + ' · Bot';
    return names[player] + (seat == player ? ' · You' : '');
  }

  Widget blitzToggle({
    required String label,
    required bool enabled,
    required ValueChanged<bool> onChanged,
  }) =>
      Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: const Text('30 seconds per turn'),
          value: enabled,
          onChanged: onChanged,
        ),
      );

  Widget multiplayerControls() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (networkStatus == null) ...[
            if (supportsLanHosting) ...[
              blitzToggle(
                label: 'Host a Blitz duel',
                enabled: hostBlitz,
                onChanged: (value) => setState(() => hostBlitz = value),
              ),
              FilledButton.icon(
                onPressed: hostGame,
                icon: const Icon(Icons.wifi, size: 18),
                label: const Text('Host game'),
              ),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: invite,
                    decoration: const InputDecoration(labelText: 'Invite code'),
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => joinGame(),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: joinGame, child: const Text('Join')),
              ],
            ),
          ] else ...[
            for (final code in roomInvites)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(child: SelectableText(code.toString())),
                    IconButton(
                      tooltip: 'Copy invite code',
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () => copyInvite(code),
                    ),
                  ],
                ),
              ),
            TextButton(
              onPressed: () => start(Mode.multiplayer),
              child: const Text('Cancel'),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => start(Mode.bot),
            icon: const Icon(Icons.memory, size: 18),
            label: const Text('Play a bot'),
          ),
        ],
      );

  void selectPuzzle(int index) {
    puzzleIndex = index;
    start(Mode.puzzle);
  }

  Widget puzzleControls() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<int>(
            initialValue: puzzleIndex,
            decoration: const InputDecoration(labelText: 'Puzzle'),
            isExpanded: true,
            items: [
              for (final (index, item) in puzzles.indexed)
                DropdownMenuItem(value: index, child: Text(item.title)),
            ],
            onChanged: (index) {
              if (index != null && index != puzzleIndex) selectPuzzle(index);
            },
          ),
          if (showPuzzleHint)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(puzzle.hint, style: const TextStyle(color: muted)),
            )
          else
            TextButton(
                onPressed: () => setState(() => showPuzzleHint = true),
                child: const Text('Show hint')),
        ],
      );

  Widget controlPanel() => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF344241)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              headline,
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 5),
            Text(
              instruction,
              style: TextStyle(
                color: message == null ? muted : Colors.orangeAccent,
              ),
            ),
            const SizedBox(height: 18),
            if (!inLanLobby)
              for (var i = 0; i < game.positions.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Icon(Icons.circle, size: 14, color: colors[i]),
                      const SizedBox(width: 9),
                      Expanded(child: Text(playerLabel(i))),
                      Text(
                        game.stock[i].toString() + ' walls',
                        style: const TextStyle(color: muted),
                      ),
                    ],
                  ),
                ),
            const Divider(),
            if (clockWatch != null)
              Text(
                names[game.turn] +
                    ' · 0:' +
                    clockSeconds.toString().padLeft(2, '0'),
                style: TextStyle(
                    color: clockSeconds <= 5 ? Colors.orangeAccent : accent),
              ),
            if ((mode == Mode.duel || (mode == Mode.bot && seat == null)) &&
                history.isEmpty &&
                game.winner == null)
              blitzToggle(
                label: 'Blitz duel',
                enabled: localBlitz,
                onChanged: setLocalBlitz,
              ),
            if (mode == Mode.puzzle) puzzleControls(),
            if (mode == Mode.bot)
              DropdownButtonFormField<int>(
                initialValue: bot,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'AI opponent'),
                items: [
                  for (var i = 0; i < botCount; i++)
                    DropdownMenuItem(value: i, child: Text(botName(i))),
                ],
                onChanged: (value) {
                  if (value == null || value == bot) return;
                  if (seat != null) {
                    setState(() => bot = value);
                  } else {
                    bot = value;
                    start(Mode.bot);
                  }
                },
              ),
            if (inLanLobby) multiplayerControls(),
            if (canTakeOver)
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                      onPressed: finishAgainstBot,
                      child: const Text('Finish against bot')),
                  TextButton(
                      onPressed: () => start(Mode.multiplayer),
                      child: const Text('New Wi-Fi game')),
                ],
              ),
            if (mode != Mode.multiplayer || seat != null) ...[
              const SizedBox(height: 10),
              SegmentedButton<ActionKind>(
                segments: const [
                  ButtonSegment(value: ActionKind.move, label: Text('Move')),
                  ButtonSegment(
                    value: ActionKind.horizontal,
                    label: Text('Wall H'),
                  ),
                  ButtonSegment(
                      value: ActionKind.vertical, label: Text('Wall V')),
                ],
                selected: {tool},
                showSelectedIcon: false,
                onSelectionChanged: !canPlay
                    ? null
                    : (value) {
                        setState(() {
                          tool = value.first;
                          preview = null;
                          message = null;
                        });
                      },
              ),
              if (preview != null) ...[
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: canPlay && game.errorFor(preview!) == null
                      ? () => submit(preview!)
                      : null,
                  child: const Text('Place wall'),
                ),
              ],
            ],
            if (mode != Mode.multiplayer ||
                seat != null ||
                game.winner != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => start(mode),
                    child: Text(switch (mode) {
                      Mode.multiplayer => 'Leave match',
                      Mode.puzzle => 'Retry puzzle',
                      _ => game.winner == null ? 'New match' : 'Rematch',
                    }),
                  ),
                  if (game.winner != null &&
                      mode == Mode.multiplayer &&
                      seat != null)
                    FilledButton(
                      onPressed: rematchRequested ? null : requestRematch,
                      child:
                          Text(opponentRematch ? 'Accept rematch' : 'Rematch'),
                    ),
                  if (puzzleSolved && puzzleIndex + 1 < puzzles.length)
                    FilledButton(
                      onPressed: () => selectPuzzle(puzzleIndex + 1),
                      child: const Text('Next puzzle'),
                    ),
                  if (game.winner != null && mode != Mode.puzzle)
                    FilledButton.tonal(
                      onPressed: analyzing ? null : showAnalysis,
                      child: Text(analyzing ? 'Analyzing…' : 'Analyze match'),
                    ),
                ],
              ),
            ],
          ],
        ),
      );
}

GameAction _botTurn((Game, int) request) =>
    chooseAction(request.$1, request.$2);

List<MoveGrade> _analyze((bool, List<GameAction>) request) =>
    analyzeMatch(request.$1, request.$2);

class Board extends StatelessWidget {
  const Board({
    super.key,
    required this.game,
    required this.tool,
    required this.preview,
    required this.enabled,
    required this.move,
    required this.selectAnchor,
  });

  final Game game;
  final ActionKind tool;
  final GameAction? preview;
  final bool enabled;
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
        label: player >= 0 ? names[player] + ' on ' + tileName : tileName,
        button: reachable,
        child: Material(
          color: reachable ? const Color(0xFF39504A) : tint,
          borderRadius: BorderRadius.circular(unit * .13),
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
                child: Icon(Icons.add, color: muted, size: unit * .30),
              ),
            ),
          ),
        ),
      );
}

class AnalysisDialog extends StatelessWidget {
  const AnalysisDialog({
    super.key,
    required this.grades,
    required this.players,
  });
  final List<MoveGrade> grades;
  final int players;

  String describe(GameAction action) {
    final cell =
        String.fromCharCode(65 + action.col) + (action.row + 1).toString();
    return switch (action.kind) {
      ActionKind.move => 'Move to ' + cell,
      ActionKind.horizontal => 'Horizontal wall at ' + cell,
      ActionKind.vertical => 'Vertical wall at ' + cell,
    };
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Match analysis'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Accuracy compares each decision with the engine’s highest-rated move.',
                ),
                const SizedBox(height: 14),
                for (var player = 0; player < players; player++)
                  summary(player),
                const Divider(),
                for (final (index, grade) in grades.indexed)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      (index + 1).toString() +
                          '. ' +
                          names[grade.player] +
                          ' · ' +
                          describe(grade.played),
                    ),
                    subtitle: grade.accuracy == 100
                        ? null
                        : Text('Engine: ' + describe(grade.suggested)),
                    trailing: Text(grade.accuracy.toStringAsFixed(0) + '%'),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      );

  Widget summary(int player) {
    final turns = grades.where((grade) => grade.player == player).toList();
    final average = turns.isEmpty
        ? '—'
        : (turns.fold(0.0, (sum, grade) => sum + grade.accuracy) / turns.length)
                .toStringAsFixed(0) +
            '%';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(Icons.circle, color: colors[player], size: 13),
          const SizedBox(width: 8),
          Expanded(child: Text(names[player])),
          Text(average),
        ],
      ),
    );
  }
}
