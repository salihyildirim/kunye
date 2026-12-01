import 'dart:math';

final _rng = Random.secure();

// Karışmayan harf/rakamlar (l/1, o/0 yok): sesle okunması ve elle yazılması kolay.
const _alphabet = 'abcdefghijkmnpqrstuvwxyz23456789';

String newId([int length = 10]) => String.fromCharCodes(
      List.generate(length, (_) => _alphabet.codeUnitAt(_rng.nextInt(_alphabet.length))),
    );

List<int> randomBytes(int n) => List.generate(n, (_) => _rng.nextInt(256));
