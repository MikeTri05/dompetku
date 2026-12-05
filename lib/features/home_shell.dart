import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../data/sync_controller.dart';
import '../providers.dart';
import 'account.dart';
import 'add_transaction_screen.dart';
import 'dashboard_screen.dart';
import 'history_screen.dart';
import 'profile_screen.dart';
import 'stats_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  bool _runningRecurring = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _runRecurring());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _onResume();
  }

  /// Ambil perubahan dari perangkat lain dulu, baru catat transaksi berulang.
  Future<void> _onResume() async {
    try {
      await ref
          .read(syncControllerProvider)
          ?.sync()
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
    _runRecurring();
  }

  /// Catat transaksi berulang yang sudah jatuh tempo (saat dibuka / kembali
  /// aktif). Kegagalan tidak mengganggu pemakaian aplikasi.
  Future<void> _runRecurring() async {
    if (_runningRecurring || !mounted) return;
    _runningRecurring = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      // Tunggu sinkron pertama agar transaksi berulang yang sudah dicatat
      // perangkat lain tidak dicatat dua kali.
      final sync = ref.read(syncControllerProvider);
      if (sync != null) {
        await sync.firstSync
            .timeout(const Duration(seconds: 10), onTimeout: () {});
      }
      final n =
          await ref.read(databaseProvider).generateDueRecurring(DateTime.now());
      if (n > 0) {
        messenger.showSnackBar(SnackBar(
          content: Text('$n transaksi berulang dicatat otomatis'),
          action: SnackBarAction(
            label: 'Lihat',
            onPressed: () => ref.read(navIndexProvider.notifier).state = 1,
          ),
        ));
      }
    } catch (_) {
      // Dicoba lagi saat aplikasi aktif berikutnya.
    } finally {
      _runningRecurring = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(navIndexProvider);
    // Menjaga pengendali sinkron tetap hidup selama aplikasi terbuka.
    ref.watch(syncControllerProvider);
    ref.listen(syncStatusProvider, (prev, next) {
      final controller = ref.read(syncControllerProvider);
      if (controller != null &&
          next.valueOrNull?.phase == SyncPhase.conflict &&
          prev?.valueOrNull?.phase != SyncPhase.conflict) {
        showSyncConflictDialog(context, controller);
      }
    });

    return Scaffold(
      body: IndexedStack(
        index: index,
        children: const [
          DashboardScreen(),
          HistoryScreen(),
          StatsScreen(),
          ProfileScreen()
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        tooltip: 'Tambah transaksi',
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AddTransactionScreen()),
        ),
        child: const Icon(Icons.add, size: 28),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                _NavItem(
                    icon: Icons.home_outlined,
                    label: 'Beranda',
                    index: 0,
                    current: index),
                _NavItem(
                    icon: Icons.format_list_bulleted,
                    label: 'Riwayat',
                    index: 1,
                    current: index),
                const SizedBox(width: 72), // ruang untuk tombol tambah
                _NavItem(
                    icon: Icons.bar_chart_rounded,
                    label: 'Statistik',
                    index: 2,
                    current: index),
                _NavItem(
                    icon: Icons.person_outline,
                    label: 'Profil',
                    index: 3,
                    current: index),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends ConsumerWidget {
  const _NavItem(
      {required this.icon,
      required this.label,
      required this.index,
      required this.current});

  final IconData icon;
  final String label;
  final int index;
  final int current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = index == current;
    final color = active ? AppColors.primary : AppColors.textMuted;
    return Expanded(
      child: InkWell(
        onTap: () => ref.read(navIndexProvider.notifier).state = index,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 3),
            Text(label,
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                )),
          ],
        ),
      ),
    );
  }
}
