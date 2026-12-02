/// Ekip üyesinin telefonunda çalan tahliye alarmı: her ekranın üstünde, tam
/// ekran; tek büyük düğme "ALDIM · SUSTUR" (gönderene "aldı" gider).
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../alarm/alarm.dart';
import 'scope.dart';
import 'theme.dart';

class AlarmScreen extends StatelessWidget {
  const AlarmScreen({super.key, required this.msg});

  final AlarmMsg msg;

  @override
  Widget build(BuildContext context) {
    final ok = app.alarm.sirenOk;
    const white = TextStyle(color: Colors.white);
    // Yazılar kaydırılabilir alanda, düğme hep altta: büyük sistem yazısında ve
    // küçük ekranda da "ALDIM" düğmesi ekrandan taşmaz.
    return Material(
      color: msg.test ? Palette.transit : Palette.danger,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(children: [
                    const Icon(Icons.campaign, size: 88, color: Colors.white),
                    const SizedBox(height: 8),
                    Text(
                      msg.find
                          ? 'SİZİ ARIYORLAR'
                          : msg.test
                              ? 'DENEME ALARMI'
                              : 'TAHLİYE!',
                      textAlign: TextAlign.center,
                      style: white.copyWith(fontSize: 48, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      msg.find
                          ? 'Ekibiniz sizi Bluetooth ile arıyor; telefonunuzun sesi yerinizi '
                              'gösterir. Bulunduğunuzda ALDIM\'a basın.'
                          : msg.test
                              ? 'Bu bir deneme. Gerçek alarmda enkazdan hemen çıkıp toplanma '
                                  'noktasına gidin.'
                              : 'Enkazdan HEMEN çıkın, toplanma noktasına gidin.',
                      textAlign: TextAlign.center,
                      style: white.copyWith(fontSize: 24, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      [
                        if (msg.site.isNotEmpty) msg.site,
                        if (msg.by.isNotEmpty) 'Gönderen: ${msg.by}',
                      ].join(' · '),
                      textAlign: TextAlign.center,
                      style: white.copyWith(fontSize: 18),
                    ),
                    if (ok == false) ...[
                      const SizedBox(height: 16),
                      Text(
                        Platform.isIOS
                            ? 'Telefon ses çıkaramadı: iPhone\'un sesi kısık, ses kulaklığa gidiyor '
                                'ya da arama sürüyor. Ses tuşuyla sonuna kadar açın. Korna '
                                'sinyaline ve ekibinize dikkat edin.'
                            : 'Telefon ses çıkaramadı (sessiz/rahatsız etme ya da ses kapalı). '
                                'Korna sinyaline ve ekibinize dikkat edin.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.yellowAccent, fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: msg.test ? Palette.transit : Palette.danger,
                minimumSize: const Size.fromHeight(104),
                textStyle: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
              ),
              onPressed: () {
                HapticFeedback.heavyImpact();
                app.alarm.silence();
              },
              child: const FittedBox(child: Text('ALDIM · SUSTUR')),
            ),
          ]),
        ),
      ),
    );
  }
}
