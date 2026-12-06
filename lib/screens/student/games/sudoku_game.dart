import 'dart:collection';
import 'dart:math';

enum SudokuDifficulty {
  easy('سهل'),
  medium('متوسط'),
  hard('صعب');

  const SudokuDifficulty(this.label);

  final String label;
}

enum SudokuEntry { unchanged, mistake, correct }

class SudokuGame {
  factory SudokuGame(SudokuDifficulty difficulty, {Random? random}) {
    final rng = random ?? Random();
    final puzzles = _puzzles[difficulty]!;
    final puzzle = puzzles[rng.nextInt(puzzles.length)];
    final rows = _shuffledAxes(rng);
    final columns = _shuffledAxes(rng);
    final transpose = rng.nextBool();
    final shuffledDigits = List.generate(side, (index) => index + 1)
      ..shuffle(rng);
    final digits = [0, ...shuffledDigits];

    List<int> transform(String numbers) => List.generate(cellCount, (index) {
      final row = rows[index ~/ side];
      final column = columns[index % side];
      final original = transpose ? column * side + row : row * side + column;
      return digits[numbers.codeUnitAt(original) - 48];
    });

    return SudokuGame._(
      difficulty,
      transform(puzzle.givens),
      transform(puzzle.solution),
    );
  }

  SudokuGame._(this.difficulty, this._givens, this._solution)
    : _values = List.of(_givens);

  static const boxSide = 3;
  static const side = boxSide * boxSide;
  static const cellCount = side * side;

  final SudokuDifficulty difficulty;
  final List<int> _givens;
  final List<int> _solution;
  final List<int> _values;
  final _notes = List<Set<int>>.filled(cellCount, const {});
  final _history = <({int index, int value, List<Set<int>> notes})>[];

  int get emptyCells => _values.where((value) => value == 0).length;
  bool get isWon => !_values.contains(0);
  bool get canUndo => _history.isNotEmpty && !isWon;

  bool isGiven(int index) => _givens[index] != 0;
  int valueAt(int index) => _values[index];
  Set<int> notesAt(int index) => UnmodifiableSetView(_notes[index]);

  SudokuEntry enter(int index, int digit) {
    RangeError.checkValueInInterval(digit, 1, side);
    if (isGiven(index) || isWon || valueAt(index) == digit) {
      return SudokuEntry.unchanged;
    }
    if (_solution[index] != digit) return SudokuEntry.mistake;

    _remember(index);
    _values[index] = digit;
    _notes[index] = const {};
    for (var peer = 0; peer < cellCount; peer++) {
      if (sharesUnit(index, peer) && _notes[peer].contains(digit)) {
        _notes[peer] = {..._notes[peer]}..remove(digit);
      }
    }
    return SudokuEntry.correct;
  }

  void toggleNote(int index, int digit) {
    RangeError.checkValueInInterval(digit, 1, side);
    if (valueAt(index) != 0) return;
    _remember(index);
    final notes = {..._notes[index]};
    if (!notes.remove(digit)) notes.add(digit);
    _notes[index] = notes;
  }

  void erase(int index) {
    if (isGiven(index) || isWon) return;
    if (_values[index] == 0 && _notes[index].isEmpty) return;
    _remember(index);
    _values[index] = 0;
    _notes[index] = const {};
  }

  int? undo() {
    if (!canUndo) return null;
    final edit = _history.removeLast();
    _values[edit.index] = edit.value;
    _notes.setAll(0, edit.notes);
    return edit.index;
  }

  void _remember(int index) {
    // Sets are replaced on edit, so previous versions stay intact for undo.
    _history.add((index: index, value: _values[index], notes: List.of(_notes)));
  }

  static bool sharesUnit(int first, int second) {
    final firstRow = first ~/ side;
    final secondRow = second ~/ side;
    final firstColumn = first % side;
    final secondColumn = second % side;
    return firstRow == secondRow ||
        firstColumn == secondColumn ||
        (firstRow ~/ boxSide == secondRow ~/ boxSide &&
            firstColumn ~/ boxSide == secondColumn ~/ boxSide);
  }

  static List<int> _shuffledAxes(Random random) => [
    for (final band in [0, 1, 2]..shuffle(random))
      for (final offset in [0, 1, 2]..shuffle(random)) band * boxSide + offset,
  ];
}

// Original puzzles with one solution each. Row, column and digit permutations
// preserve that property. Difficulty is based on the solving steps required.
const _puzzles = <SudokuDifficulty, List<({String givens, String solution})>>{
  SudokuDifficulty.easy: [
    (
      givens: '000104800201605497005700030008400900620000004549080003002009046704861209916542308',
      solution: '367194825281635497495728631178453962623917584549286713852379146734861259916542378',
    ),
    (
      givens: '104076000062000074900000306050320090021069705008507012070012583010003240240705960',
      solution: '134276859562938174987154326756321498421869735398547612679412583815693247243785961',
    ),
    (
      givens: '000843070300000001700010040071026800520080030600070004835709410064238709097401360',
      solution: '912843576346597281758612943471326895529184637683975124835769412164238759297451368',
    ),
  ],
  SudokuDifficulty.medium: [
    (
      givens: '000090000030200016096030275070000000900050002004708050647089301000600597019020640',
      solution: '752196834438275916196834275875912463961453782324768159647589321283641597519327648',
    ),
    (
      givens: '042030908030790040608000003080500030200000000009804720800040507900007014050601302',
      solution: '742136958531798246698425173184572639275963481369814725813249567926357814457681392',
    ),
    (
      givens: '100290006000107098004000001200765000356000000040321050063800900500000080498500200',
      solution: '185294736632157498974638521219765843356489172847321659763842915521976384498513267',
    ),
  ],
  SudokuDifficulty.hard: [
    (
      givens: '004005200230400007057083600090000026700068001000300040009030000000000009860971002',
      solution: '614795283238416597957283614395147826742568931186329745529634178471852369863971452',
    ),
    (
      givens: '130050900500900004000004030900010000003709080001000203000300000018002070320400856',
      solution: '134257968587936124296184735952813647643729581871645293765398412418562379329471856',
    ),
    (
      givens: '134000000000020108000093040000000200020784300060500000000800060040006803806007052',
      solution: '134678529697425138285193647473961285521784396968532471352819764749256813816347952',
    ),
  ],
};
