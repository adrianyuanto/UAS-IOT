import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_keamanan/models/system_status.dart';
import 'package:app_keamanan/screens/home_screen.dart';
import 'package:app_keamanan/screens/login_screen.dart';

void main() {
  test('SystemStatus mendeteksi online vs offline berdasar heartbeat 70 detik', () {
    final now = DateTime.utc(2026, 12, 11, 8, 0, 0);
    final fresh = SystemStatus.fromMap({
      'python_online': true,
      'esp32_online': true,
      'rssi': -55,
      'uptime_ms': 65000,
      'video_mode': 'MJPEG Port 81',
      'pir': true,
      'orang_terdeteksi': true,
      'jumlah_orang': 1,
      'flash': false,
      'flash_mode': 'auto',
      'mode_deteksi': 'PIR+YOLO',
      'sistem_aktif': true,
      'otomatis_aktif': true,
      'jadwal': '22:00-06:00',
      'status_oto_ket': 'Aktif (Jadwal 22:00-06:00)',
      'last_heartbeat_ms': now.subtract(const Duration(seconds: 25)).millisecondsSinceEpoch,
    });
    expect(fresh.isSystemOnline(now), isTrue);

    final stale = SystemStatus.fromMap({
      'python_online': true,
      'last_heartbeat_ms': now.subtract(const Duration(seconds: 80)).millisecondsSinceEpoch,
    });
    expect(stale.isSystemOnline(now), isFalse);
  });

  testWidgets('LoginScreen memvalidasi input dan memanggil onSignIn', (tester) async {
    String? capturedEmail;
    String? capturedPass;

    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          onSignIn: (email, pass) async {
            capturedEmail = email;
            capturedPass = pass;
          },
        ),
      ),
    );

    await tester.tap(find.text('Masuk'));
    await tester.pump();
    expect(find.text('Email wajib diisi.'), findsOneWidget);
    expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'pemilik@contoh.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'rahasia123');
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();

    expect(capturedEmail, 'pemilik@contoh.com');
    expect(capturedPass, 'rahasia123');
  });

  testWidgets('HomeScreen menampilkan status sistem online/offline dan sensor', (tester) async {
    final now = DateTime.utc(2026, 12, 11, 8, 0, 0);
    final status = SystemStatus.fromMap({
      'python_online': true,
      'esp32_online': true,
      'rssi': -61,
      'uptime_ms': 125000,
      'video_mode': 'MJPEG Port 81',
      'pir': true,
      'orang_terdeteksi': true,
      'jumlah_orang': 2,
      'flash': true,
      'flash_mode': 'on',
      'mode_deteksi': 'PIR+YOLO',
      'sistem_aktif': true,
      'otomatis_aktif': true,
      'jadwal': null,
      'status_oto_ket': 'Aktif (24 jam)',
      'last_heartbeat_ms': now.subtract(const Duration(seconds: 10)).millisecondsSinceEpoch,
    });

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          userEmail: 'pemilik@contoh.com',
          nowProvider: () => now,
          statusStream: Stream.value(status),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Sistem ONLINE'), findsOneWidget);
    expect(find.text('ESP32 Online'), findsOneWidget);
    expect(find.text('GERAK TERDETEKSI'), findsOneWidget);
    expect(find.text('ADA (2 orang)'), findsOneWidget);
    expect(find.text('PIR+YOLO'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Pemantauan Otomatis: AKTIF'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Pemantauan Otomatis: AKTIF'), findsOneWidget);
  });
}
