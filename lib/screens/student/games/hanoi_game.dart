import 'dart:collection';

class HanoiGame {
  HanoiGame(this.diskCount) {
    RangeError.checkValueInInterval(diskCount, minDisks, maxDisks);
    _pegs[start].addAll(List.generate(diskCount, (index) => diskCount - index));
  }

  static const minDisks = 3;
  static const maxDisks = 8;
  static const pegCount = 3;
  static const start = 0;
  static const target = pegCount - 1;

  final int diskCount;
  final _pegs = List.generate(pegCount, (_) => <int>[]);
  int _moves = 0;

  int get moves => _moves;
  int get minimumMoves => (1 << diskCount) - 1;
  bool get isWon => _pegs[target].length == diskCount;

  List<int> disksOn(int peg) => UnmodifiableListView(_pegs[peg]);

  bool move(int from, int to) {
    if (isWon || from == to) return false;
    final source = _pegs[from];
    final destination = _pegs[to];
    if (source.isEmpty) return false;
    if (destination.isNotEmpty && source.last > destination.last) return false;

    destination.add(source.removeLast());
    _moves++;
    return true;
  }
}
