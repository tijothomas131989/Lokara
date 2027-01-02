import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lokara/core/licences.dart';

void main() {
  test('the licence page names every part with its text', () async {
    final file = await rootBundle.loadString('assets/licences/engine.txt');
    final entries = engineLicences(file).toList();
    final names = entries.expand((e) => e.packages).toSet();
    final promised = file
        .substring('Parts: '.length, file.indexOf('\n'))
        .split('; ')
        .toSet();
    expect(names, promised);
    expect(names.any((n) => n.startsWith('Filament ')), isTrue);
    expect(entries.every((e) => e.paragraphs.isNotEmpty), isTrue);
  });
}
