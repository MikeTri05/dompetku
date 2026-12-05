import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/reminder.dart';
import '../core/theme.dart';
import '../providers.dart';
import '../data/sync_controller.dart';
import '../widgets/common.dart';
import 'account.dart';
import 'auth_screen.dart';
import 'budgets_screen.dart';
import 'categories_screen.dart';
import 'data_actions.dart';
import 'recurring_screen.dart';

const kAppVersion = '1.0';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoryCount = ref.watch(categoryCountProvider).valueOrNull;
    void push(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, kTabListBottomPadding),
        children: [
          const Text('Profil',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          const _ProfileHeader(),
          const SizedBox(height: 20),
          const SectionLabel('Data'),
          const SizedBox(height: 8),
          _MenuCard(children: [
            _MenuTile(
              icon: Icons.grid_view_rounded,
              label: 'Kelola kategori',
              value: categoryCount?.toString(),
              onTap: () => push(const CategoriesScreen()),
            ),
            _MenuTile(
              icon: Icons.savings_outlined,
              label: 'Budget per kategori',
              onTap: () => push(const BudgetsScreen()),
            ),
            _MenuTile(
              icon: Icons.repeat_rounded,
              label: 'Transaksi berulang',
              onTap: () => push(const RecurringScreen()),
            ),
          ]),
          const SizedBox(height: 20),
          const SectionLabel('Ekspor'),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: _ExportButton(
                    icon: Icons.table_chart_outlined,
                    title: 'Ekspor CSV',
                    subtitle: 'Excel / Sheets',
                    onTap: () => exportCsv(context, ref))),
            const SizedBox(width: 10),
            Expanded(
                child: _ExportButton(
                    icon: Icons.picture_as_pdf_outlined,
                    title: 'Laporan PDF',
                    subtitle: 'Ringkasan bulanan',
                    onTap: () => exportMonthlyPdf(context, ref))),
          ]),
          const SizedBox(height: 20),
          const SectionLabel('Cadangan'),
          const SizedBox(height: 8),
          _MenuCard(children: [
            _MenuTile(
              icon: Icons.cloud_download_outlined,
              label: 'Backup ke file',
              onTap: () => backupData(context, ref),
            ),
            _MenuTile(
              icon: Icons.restore_rounded,
              label: 'Pulihkan dari file',
              onTap: () => restoreData(context, ref),
            ),
          ]),
          const SizedBox(height: 20),
          const SectionLabel('Preferensi'),
          const SizedBox(height: 8),
          const _PreferencesCard(),
          if (ref.watch(firebaseReadyProvider)) ...[
            const SizedBox(height: 20),
            const SectionLabel('Akun'),
            const SizedBox(height: 8),
            const _AccountCard(),
          ],
          const SizedBox(height: 24),
          Text(
              '${ref.watch(authUidProvider) == null ? 'Data tersimpan di perangkat ini' : 'Tersinkron dengan akunmu'} · v$kAppVersion',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(accountNameProvider);
    final since = ref.watch(recordingSinceProvider).valueOrNull;
    final shown =
        (name == null || name.trim().isEmpty) ? 'Pengguna DompetKu' : name;

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration:
              BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
          child: Text(initials(shown),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(shown,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(
                since == null
                    ? 'Mencatat dengan DompetKu'
                    : 'Mencatat sejak ${formatMonth(since)}',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
          ]),
        ),
      ]),
    );
  }
}

class _PreferencesCard extends ConsumerWidget {
  const _PreferencesCard();

  String _time(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}.${(minutes % 60).toString().padLeft(2, '0')}';

  Future<void> _toggleReminder(
      BuildContext context, WidgetRef ref, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(settingsProvider.notifier);
    final minutes = ref.read(settingsProvider).reminderMinutes;
    try {
      if (on) {
        if (!await ReminderService.requestPermission()) {
          messenger.showSnackBar(const SnackBar(
              content: Text(
                  'Izin notifikasi ditolak. Aktifkan dari pengaturan perangkat.')));
          return;
        }
        await ReminderService.schedule(minutes);
        await notifier.setReminder(on: true);
        messenger.showSnackBar(SnackBar(
            content:
                Text('Pengingat aktif setiap hari pukul ${_time(minutes)}')));
      } else {
        await ReminderService.cancel();
        await notifier.setReminder(on: false);
      }
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('Gagal mengatur pengingat: $e')));
    }
  }

  Future<void> _pickTime(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = ref.read(settingsProvider);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
          hour: s.reminderMinutes ~/ 60, minute: s.reminderMinutes % 60),
      helpText: 'Jam pengingat',
    );
    if (picked == null) return;
    final minutes = picked.hour * 60 + picked.minute;
    try {
      if (s.reminderOn) await ReminderService.schedule(minutes);
      await ref
          .read(settingsProvider.notifier)
          .setReminder(on: s.reminderOn, minutes: minutes);
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('Gagal mengatur pengingat: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final supported = ReminderService.supported;

    return _MenuCard(children: [
      _SwitchTile(
        icon: Icons.notifications_none_rounded,
        label: 'Pengingat harian',
        subtitle: supported
            ? 'Setiap hari pukul ${_time(s.reminderMinutes)}'
            : 'Hanya tersedia di aplikasi Android/iOS',
        value: supported && s.reminderOn,
        onTap: supported ? () => _pickTime(context, ref) : null,
        onChanged: supported ? (v) => _toggleReminder(context, ref, v) : null,
      ),
      _SwitchTile(
        icon: Icons.dark_mode_outlined,
        label: 'Mode gelap',
        value: s.darkMode,
        onChanged: notifier.setDarkMode,
      ),
      _MenuTile(
        icon: Icons.event_outlined,
        label: 'Mulai bulan pada tanggal',
        value: '${s.monthStartDay}',
        onTap: () => _pickStartDay(context, ref),
      ),
    ]);
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard();

  String _time(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authUserProvider).valueOrNull;
    if (user == null) {
      return _MenuCard(children: [
        _MenuTile(
          icon: Icons.login_rounded,
          label: 'Masuk / Daftar',
          subtitle: 'Simpan data di cloud & buka di perangkat lain',
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const AuthScreen())),
        ),
      ]);
    }

    final status = ref.watch(syncStatusProvider).valueOrNull;
    final (IconData icon, String text) = switch (status?.phase) {
      SyncPhase.syncing => (Icons.sync_rounded, 'Menyinkronkan…'),
      SyncPhase.offline => (
          Icons.cloud_off_outlined,
          'Belum tersinkron · ketuk untuk coba lagi'
        ),
      SyncPhase.conflict => (
          Icons.error_outline_rounded,
          'Data berbeda · ketuk untuk memilih'
        ),
      _ => (
          Icons.cloud_done_outlined,
          status?.lastSyncedAt == null
              ? 'Tersinkron'
              : 'Tersinkron · ${_time(status!.lastSyncedAt!)}'
        ),
    };

    return _MenuCard(children: [
      _MenuTile(
        icon: icon,
        label: 'Sinkronisasi cloud',
        subtitle: '${user.email ?? ''}\n$text',
        onTap: () {
          final c = ref.read(syncControllerProvider);
          if (c == null) return;
          if (c.status.phase == SyncPhase.conflict) {
            showSyncConflictDialog(context, c);
          } else {
            c.sync();
          }
        },
      ),
      _MenuTile(
        icon: Icons.logout_rounded,
        label: 'Keluar',
        danger: true,
        onTap: () => signOut(context, ref),
      ),
    ]);
  }
}

Future<void> _pickStartDay(BuildContext context, WidgetRef ref) async {
  final current = ref.read(monthStartDayProvider);
  final day = await showModalBottomSheet<int>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Mulai bulan pada tanggal',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
                'Cocok bila gajian bukan tanggal 1. Contoh: tanggal 25 berarti '
                'periode Desember = 25 Des – 24 Jan. Ringkasan, anggaran, '
                'statistik, dan ekspor mengikuti periode ini.',
                style: TextStyle(
                    fontSize: 13, height: 1.4, color: AppColors.textMuted)),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var d = 1; d <= kMaxMonthStartDay; d++)
                  Material(
                    color: d == current
                        ? AppColors.primary
                        : AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(sheet).pop(d),
                      child: Center(
                        child: Text('$d',
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: d == current
                                    ? Colors.white
                                    : AppColors.text)),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (day != null && day != current) {
    await ref.read(settingsProvider.notifier).setMonthStartDay(day);
  }
}

/// Kartu berisi beberapa baris menu yang dipisah garis tipis.
class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      radius: 16,
      child: Column(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, color: AppColors.divider),
          children[i],
        ],
      ]),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.value,
      this.subtitle,
      this.danger = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? subtitle;

  /// Aksi berbahaya (mis. Keluar): ikon & teks merah, tanpa "›".
  final bool danger;

  /// Nilai kecil di kanan sebelum "›" (mis. jumlah kategori).
  final String? value;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.expense : AppColors.primary;
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: color, size: 22),
      title: Text(label,
          style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: danger ? AppColors.expense : null)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!,
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
      trailing: danger
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [
              if (value != null)
                Text(value!,
                    style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, color: AppColors.textMuted),
            ]),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.onTap,
  });
  final IconData icon;
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Ketuk baris (bukan sakelar). Default: membalik sakelar.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap ?? (onChanged == null ? null : () => onChanged!(!value)),
      leading: Icon(icon, color: AppColors.primary, size: 22),
      title: Text(label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!,
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeThumbColor: Colors.white,
        activeTrackColor: AppColors.primary,
      ),
    );
  }
}

class _ExportButton extends StatelessWidget {
  const _ExportButton(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: AppColors.primary, size: 22),
            const SizedBox(height: 10),
            Text(title,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(subtitle,
                style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ]),
        ),
      ),
    );
  }
}
