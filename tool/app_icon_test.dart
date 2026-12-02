// Künye simgesi ve mağaza görselleri: turuncu zemin üstünde zincirli künye
// (kimlik plakası). Bütün boyutlar aşağıdaki tek çizimden üretilir:
//
//   flutter test tool/app_icon_test.dart
//
// Üretilenler: Android uyarlanabilir simge (ön yüz + Android 13 temalı simge
// için tek renk) ve eski tip simge; iOS AppIcon seti (App Store alfa kanalını
// reddettiği için alfasız); Play mağaza simgesi (512) ve tanıtım görseli
// (1024x500, alfasız). `flutter test` yalnız test/ klasörünü koşturur, bu
// dosya ancak açıkça çağrılınca çalışır.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Uygulamanın "İÇERİDE" turuncusu (lib/ui/theme.dart, Palette.inside).
const bg = Color(0xFFC2410C);
const res = 'android/app/src/main/res';
const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
const store = 'docs/store';

/// Android uyarlanabilir simge ızgarası: 108 birim; görünen alan 18..90,
/// her maskede kalan güvenli daire merkez (54, 54), yarıçap 33.
const grid = 108.0;
const tagCenter = Offset(54, 57.5);
const tagAngle = -12 * math.pi / 180;

/// Künye koordinatından (merkez 0,0; döndürülmemiş) ızgaraya.
Offset local(Offset p) {
  final c = math.cos(tagAngle), s = math.sin(tagAngle);
  return tagCenter + Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
}

/// Izgaradan künye koordinatına.
Offset unlocal(Offset p) {
  final c = math.cos(-tagAngle), s = math.sin(-tagAngle);
  final d = p - tagCenter;
  return Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
}

/// Künye ve zinciri, 108 birimlik ızgarada. [mono]: temalı simge için tek
/// renk siluet (yazı satırları ve delik oyulmuş).
void art(Canvas c, {bool mono = false}) {
  const holeAt = Offset(0, -14.5);
  final hole = local(holeAt);
  final white = Paint()..color = const Color(0xFFF8FAFC);

  final plate = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 34, height: 44), const Radius.circular(9));

  // Zincir: delikten yukarı iki kol, künyenin arkasından geçer. Künyenin
  // altında kalan ya da kenarından taşan boncuk çizilmez (delikte göz gibi,
  // kenarda çıkıntı gibi görünüyordu).
  final behind = plate.inflate(1.6);
  for (final (ctrl, end) in [
    (const Offset(38, 30), const Offset(31, 4)),
    (const Offset(66, 28), const Offset(76, 4)),
  ]) {
    for (final p in beads(hole, ctrl, end, gap: 3.6)) {
      if (!behind.contains(unlocal(p))) c.drawCircle(p, 1.3, white);
    }
  }

  c.save();
  c.translate(tagCenter.dx, tagCenter.dy);
  c.rotate(tagAngle);
  final holePath = Path()..addOval(Rect.fromCircle(center: holeAt, radius: 3.4));
  final lines = Path();
  for (final (y, w) in [(-3.0, 22.0), (4.5, 16.0), (12.0, 19.0)]) {
    lines.addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(-11, y - 1.6, w, 3.2), const Radius.circular(1.6)));
  }
  var body = Path.combine(PathOperation.difference, Path()..addRRect(plate), holePath);

  if (mono) {
    body = Path.combine(PathOperation.difference, body, lines);
    c.drawPath(body, white);
  } else {
    c.drawPath(
      body.shift(const Offset(0.6, 1.8)),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
    );
    c.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, -22), const Offset(0, 22),
            const [Color(0xFFFFFFFF), Color(0xFFD5DCE3)]),
    );
    c.drawRRect(
      plate.deflate(2.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = const Color(0xFFAEB8C2),
    );
    c.drawPath(lines, Paint()..color = const Color(0xFF3E4A54));
  }
  c.restore();
}

/// İkinci dereceden Bézier eğrisi boyunca eşit aralıklı boncuklar.
List<Offset> beads(Offset a, Offset ctrl, Offset b, {required double gap}) {
  Offset at(double t) => a * ((1 - t) * (1 - t)) + ctrl * (2 * (1 - t) * t) + b * (t * t);
  final out = [a];
  var last = a, run = 0.0;
  for (var i = 1; i <= 400; i++) {
    final p = at(i / 400);
    run += (p - last).distance;
    last = p;
    if (run >= gap) {
      out.add(p);
      run = 0;
    }
  }
  return out;
}

/// Tam kare simge: görünen alan (18..90) kareyi doldurur.
void fullBleed(Canvas c, double size) {
  c.drawRect(Rect.fromLTWH(0, 0, size, size), Paint()..color = bg);
  c.scale(size / 72);
  c.translate(-18, -18);
  art(c);
}

Future<ui.Image> render(int w, int h, void Function(Canvas) draw) async {
  final rec = ui.PictureRecorder();
  draw(Canvas(rec));
  return rec.endRecording().toImage(w, h);
}

Future<void> savePng(String path, ui.Image img) async {
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}

/// Alfa kanalı olmayan (RGB) PNG: App Store simgesi ve Play tanıtım görseli
/// alfa kabul etmez. Görüntü tamamen opak olmalı.
Future<void> saveOpaquePng(String path, ui.Image img) async {
  final rgba = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  final w = img.width, h = img.height;
  final raw = BytesBuilder();
  for (var y = 0; y < h; y++) {
    raw.addByte(0);
    final row = Uint8List(w * 3);
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      if (rgba[i + 3] != 255) throw StateError('$path: saydam piksel ($x, $y)');
      row[x * 3] = rgba[i];
      row[x * 3 + 1] = rgba[i + 1];
      row[x * 3 + 2] = rgba[i + 2];
    }
    raw.add(row);
  }
  final out = BytesBuilder()..add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final t = ascii.encode(type);
    out
      ..add(_u32(data.length))
      ..add(t)
      ..add(data)
      ..add(_u32(_crc([...t, ...data])));
  }

  chunk('IHDR', [..._u32(w), ..._u32(h), 8, 2, 0, 0, 0]);
  chunk('IDAT', ZLibEncoder(level: 9).convert(raw.takeBytes()));
  chunk('IEND', const []);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(out.takeBytes());
}

List<int> _u32(int v) => [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 255] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

/// Flutter SDK'nın getirdiği Roboto (Apache 2.0): test motorunun bulunduğu
/// yerden yukarı çıkıp `cache/artifacts/material_fonts` aranır.
Future<void> loadFont(String family, String file) async {
  var dir = File(Platform.resolvedExecutable).parent;
  while (!File('${dir.path}/artifacts/material_fonts/$file').existsSync()) {
    if (dir.parent.path == dir.path) throw StateError('$file bulunamadı');
    dir = dir.parent;
  }
  final bytes = File('${dir.path}/artifacts/material_fonts/$file').readAsBytesSync();
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

ui.Paragraph text(String s, double size, FontWeight weight, Color color, double width) {
  final b = ui.ParagraphBuilder(ui.ParagraphStyle(fontFamily: 'Roboto', fontSize: size, fontWeight: weight))
    ..pushStyle(ui.TextStyle(color: color, fontFamily: 'Roboto', fontSize: size, fontWeight: weight))
    ..addText(s);
  return b.build()..layout(ui.ParagraphConstraints(width: width));
}

void main() {
  testWidgets('Künye simgesi ve mağaza görselleri', (tester) async {
    await tester.runAsync(() async {
      // Android: uyarlanabilir simge katmanları (108 dp) ve eski tip simge (48 dp).
      const densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
      for (final MapEntry(key: d, value: k) in densities.entries) {
        final fg = (108 * k).round(), legacy = (48 * k).round();
        for (final mono in [false, true]) {
          await savePng(
            '$res/mipmap-$d/ic_launcher_${mono ? 'monochrome' : 'foreground'}.png',
            await render(fg, fg, (c) {
              c.scale(fg / grid);
              art(c, mono: mono);
            }),
          );
        }
        await savePng(
          '$res/mipmap-$d/ic_launcher.png',
          await render(legacy, legacy, (c) {
            final s = legacy.toDouble();
            c.clipRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, s, s), Radius.circular(s * 0.22)));
            fullBleed(c, s);
          }),
        );
      }

      // iOS: Contents.json'daki her dosya, alfasız.
      final contents = jsonDecode(File('$ios/Contents.json').readAsStringSync()) as Map;
      final done = <String>{};
      for (final img in (contents['images'] as List).cast<Map>()) {
        final name = img['filename'] as String;
        if (!done.add(name)) continue;
        final pt = double.parse((img['size'] as String).split('x').first);
        final px = (pt * int.parse((img['scale'] as String).replaceAll('x', ''))).round();
        await saveOpaquePng('$ios/$name', await render(px, px, (c) => fullBleed(c, px.toDouble())));
      }

      // Play Console: 512 px simge (Play köşeleri kendisi yuvarlar) ve tanıtım görseli.
      await savePng('$store/play-icon-512.png', await render(512, 512, (c) => fullBleed(c, 512)));
      await loadFont('Roboto', 'roboto-bold.ttf');
      await loadFont('Roboto', 'roboto-medium.ttf');
      await saveOpaquePng(
        '$store/play-feature-1024x500.png',
        await render(1024, 500, (c) {
          c.drawRect(const Rect.fromLTWH(0, 0, 1024, 500), Paint()..color = bg);
          c.save();
          c.translate(40, 30);
          c.scale(440 / 72);
          c.translate(-18, -18);
          art(c);
          c.restore();
          const x = 500.0, w = 490.0;
          final title = text('Künye', 118, FontWeight.w700, Colors.white, w);
          final line1 = text('Arama kurtarma personel takibi', 34, FontWeight.w500, Colors.white, w);
          final line2 = text('Kim enkazda, kim içeride.\nİnternet ve sunucu gerekmez.', 25,
              FontWeight.w500, const Color(0xE6FFFFFF), w);
          var y = (500 - title.height - 14 - line1.height - 12 - line2.height) / 2;
          c.drawParagraph(title, Offset(x, y));
          y += title.height + 14;
          c.drawParagraph(line1, Offset(x, y));
          y += line1.height + 12;
          c.drawParagraph(line2, Offset(x, y));
        }),
      );
    });
  });
}
