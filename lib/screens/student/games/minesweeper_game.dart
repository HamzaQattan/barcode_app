import 'dart:math';

enum MineDifficulty {
  easy('سهل', 6, 5),
  medium('متوسط', 8, 10),
  hard('صعب', 10, 18);

  const MineDifficulty(this.label, this.side, this.mineCount);

  final String label;
  final int side;
  final int mineCount;

  int get cellCount => side * side;
}

enum MineGameStatus { ready, playing, won, lost }

class MinesweeperGame {
  MinesweeperGame(this.difficulty, {Random? random})
    : _random = random ?? Random(),
      _counts = List.filled(difficulty.cellCount, 0);

  final MineDifficulty difficulty;
  final Random _random;
  final List<int> _counts;
  final _mines = <int>{};
  final _flags = <int>{};
  final _opened = <int>{};

  MineGameStatus _status = MineGameStatus.ready;
  MineGameStatus get status => _status;
  int? _detonated;
  int? get detonated => _detonated;

  int get remainingFlags => difficulty.mineCount - _flags.length;
  bool get isFinished =>
      status == MineGameStatus.won || status == MineGameStatus.lost;

  bool isOpen(int index) => _opened.contains(index);
  bool isFlagged(int index) => _flags.contains(index);
  bool isMine(int index) => _mines.contains(index);
  int neighboringMines(int index) => _counts[index];

  void toggleFlag(int index) {
    if (isFinished || isOpen(index)) return;
    if (isFlagged(index)) {
      _flags.remove(index);
    } else if (remainingFlags > 0) {
      _flags.add(index);
    }
  }

  void reveal(int index) {
    if (isFinished || isFlagged(index)) return;
    if (status == MineGameStatus.ready) {
      _placeMines(index);
      _status = MineGameStatus.playing;
    }

    final frontier = <int>[];
    if (isOpen(index)) {
      final neighbors = _neighbors(index).toList();
      final count = neighboringMines(index);
      if (count == 0 || neighbors.where(isFlagged).length != count) return;
      frontier.addAll(neighbors);
    } else {
      frontier.add(index);
    }

    while (frontier.isNotEmpty) {
      final cell = frontier.removeLast();
      if (isFlagged(cell) || isOpen(cell)) continue;
      if (isMine(cell)) {
        _detonated = cell;
        _status = MineGameStatus.lost;
        return;
      }
      _opened.add(cell);
      if (neighboringMines(cell) == 0) frontier.addAll(_neighbors(cell));
    }

    if (_opened.length == difficulty.cellCount - difficulty.mineCount) {
      _status = MineGameStatus.won;
    }
  }

  void _placeMines(int firstCell) {
    final safe = {firstCell, ..._neighbors(firstCell)};
    final candidates = [
      for (var index = 0; index < difficulty.cellCount; index++)
        if (!safe.contains(index)) index,
    ]..shuffle(_random);
    _mines.addAll(candidates.take(difficulty.mineCount));
    for (final mine in _mines) {
      for (final neighbor in _neighbors(mine)) {
        _counts[neighbor]++;
      }
    }
  }

  Iterable<int> _neighbors(int index) sync* {
    final side = difficulty.side;
    final row = index ~/ side;
    final column = index % side;
    for (var y = max(0, row - 1); y <= min(side - 1, row + 1); y++) {
      for (var x = max(0, column - 1); x <= min(side - 1, column + 1); x++) {
        final neighbor = y * side + x;
        if (neighbor != index) yield neighbor;
      }
    }
  }
}
