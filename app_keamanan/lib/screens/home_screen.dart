import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/system_status.dart';

/// Halaman Beranda: menampilkan status real-time sistem dan kondisi online/offline.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.statusStream,
    this.userEmail,
    this.onSignOut,
    this.nowProvider,
  });

  final Stream<SystemStatus?>? statusStream;
  final String? userEmail;
  final Future<void> Function()? onSignOut;
  final DateTime Function()? nowProvider;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _heartbeatTimer;
  late Stream<SystemStatus?> _stream;

  @override
  void initState() {
    super.initState();
    _stream = widget.statusStream ?? _defaultStatusStream();
    // Perbarui tampilan setiap 5 detik agar status berubah ke OFFLINE jika heartbeat > 70s.
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    super.dispose();
  }

  Stream<SystemStatus?> _defaultStatusStream() {
    return FirebaseFirestore.instance
        .collection('sistem')
        .doc('status')
        .snapshots()
        .map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) return null;
      return SystemStatus.fromMap(data);
    });
  }

  DateTime _now() => widget.nowProvider?.call() ?? DateTime.now();

  Future<void> _handleSignOut() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Akun'),
        content: const Text('Apakah Anda yakin ingin keluar dari aplikasi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    if (widget.onSignOut != null) {
      await widget.onSignOut!();
    } else {
      await FirebaseAuth.instance.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.userEmail ?? FirebaseAuth.instance.currentUser?.email;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Beranda Keamanan'),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            onPressed: _handleSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: StreamBuilder<SystemStatus?>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _ErrorView(error: snapshot.error.toString());
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final status = snapshot.data;
          if (status == null) {
            return _EmptyStatusView(email: email);
          }

          final now = _now();
          final systemOnline = status.isSystemOnline(now);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (email != null && email.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Akun: $email',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
              _ConnectionBanner(
                systemOnline: systemOnline,
                esp32Online: status.esp32Online,
                heartbeatAgeText: status.formatHeartbeatAge(now),
                rssi: status.rssi,
                uptimeText: status.formattedUptime,
                videoMode: status.videoMode,
              ),
              const SizedBox(height: 16),
              Text(
                'Status Sensor & Sistem',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.35,
                children: [
                  _StatusTile(
                    icon: Icons.sensors,
                    title: 'Sensor PIR',
                    value: status.pir ? 'GERAK TERDETEKSI' : 'Tidak Ada Gerakan',
                    active: status.pir,
                    activeColor: Colors.orange,
                  ),
                  _StatusTile(
                    icon: Icons.person_search,
                    title: 'Deteksi Orang',
                    value: status.orangTerdeteksi
                        ? 'ADA (${status.jumlahOrang} orang)'
                        : 'Tidak Ada Orang',
                    active: status.orangTerdeteksi,
                    activeColor: Colors.red,
                  ),
                  _StatusTile(
                    icon: status.flash ? Icons.flash_on : Icons.flash_off,
                    title: 'LED Flash',
                    value: '${status.flash ? "ON" : "OFF"}\n${status.flashModeLabel}',
                    active: status.flash,
                    activeColor: Colors.amber.shade700,
                  ),
                  _StatusTile(
                    icon: Icons.tune,
                    title: 'Mode Deteksi',
                    value: status.modeDeteksi,
                    active: true,
                    activeColor: Colors.indigo,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: Icon(
                    status.otomatisAktif
                        ? Icons.verified_user
                        : Icons.pause_circle_outline,
                    color: status.otomatisAktif ? Colors.green : Colors.grey,
                  ),
                  title: Text(
                    status.otomatisAktif
                        ? 'Pemantauan Otomatis: AKTIF'
                        : 'Pemantauan Otomatis: NONAKTIF',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Jadwal: ${status.jadwal ?? "24 jam"}\n${status.statusOtoKet}',
                  ),
                  isThreeLine: true,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner({
    required this.systemOnline,
    required this.esp32Online,
    required this.heartbeatAgeText,
    required this.rssi,
    required this.uptimeText,
    required this.videoMode,
  });

  final bool systemOnline;
  final bool esp32Online;
  final String heartbeatAgeText;
  final int rssi;
  final String uptimeText;
  final String videoMode;

  @override
  Widget build(BuildContext context) {
    final bgColor = systemOnline ? Colors.green.shade50 : Colors.red.shade50;
    final fgColor = systemOnline ? Colors.green.shade900 : Colors.red.shade900;
    final badgeColor = systemOnline ? Colors.green.shade700 : Colors.red.shade700;

    return Card(
      color: bgColor,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: badgeColor.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  systemOnline ? Icons.cloud_done : Icons.cloud_off,
                  color: badgeColor,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    systemOnline ? 'Sistem ONLINE' : 'Sistem OFFLINE',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: fgColor,
                        ),
                  ),
                ),
                Chip(
                  label: Text(
                    esp32Online ? 'ESP32 Online' : 'ESP32 Offline',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  backgroundColor:
                      esp32Online ? Colors.green.shade700 : Colors.red.shade700,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Tanda hidup terakhir: $heartbeatAgeText',
              style: TextStyle(color: fgColor),
            ),
            const SizedBox(height: 4),
            Text(
              'WiFi ESP32: $rssi dBm  •  Uptime: $uptimeText  •  $videoMode',
              style: TextStyle(color: fgColor.withValues(alpha: 0.85), fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.active,
    required this.activeColor,
  });

  final IconData icon;
  final String title;
  final String value;
  final bool active;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final color = active ? activeColor : Theme.of(context).colorScheme.outline;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.labelLarge,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: active ? color : null,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyStatusView extends StatelessWidget {
  const _EmptyStatusView({this.email});

  final String? email;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.hourglass_empty, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            const Text(
              'Belum ada data status dari Python.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Pastikan monitor_yolo_pir.py sedang berjalan dan terhubung ke Firestore.'
              '${email != null ? '\nAkun aktif: $email' : ''}',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            const Text(
              'Gagal membaca status Firestore',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
