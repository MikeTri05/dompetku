import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../widgets/common.dart';
import 'budgets_screen.dart';
import 'categories_screen.dart';
import 'data_actions.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  void _comingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text('$feature segera hadir')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, kTabListBottomPadding),
        children: [
          const Text('Profil',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(16)),
                child: const Icon(Icons.account_balance_wallet_outlined,
                    color: Colors.white),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('DompetKu',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      SizedBox(height: 2),
                      Text('Data tersimpan di perangkat ini',
                          style: TextStyle(
                              fontSize: 12, color: AppColors.textMuted)),
                    ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          const SectionLabel('Data'),
          const SizedBox(height: 8),
          AppCard(
            padding: EdgeInsets.zero,
            radius: 16,
            child: Column(children: [
              _MenuTile(
                icon: Icons.grid_view_rounded,
                label: 'Kelola kategori',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const CategoriesScreen())),
              ),
              const Divider(height: 1, color: AppColors.divider),
              _MenuTile(
                icon: Icons.savings_outlined,
                label: 'Anggaran per kategori',
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const BudgetsScreen())),
              ),
              const Divider(height: 1, color: AppColors.divider),
              _MenuTile(
                icon: Icons.repeat_rounded,
                label: 'Transaksi berulang',
                badge: 'Segera',
                onTap: () => _comingSoon(context, 'Transaksi berulang'),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          const SectionLabel('Ekspor'),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: _ExportButton(
                    title: 'Ekspor CSV',
                    subtitle: 'Untuk Excel/Sheets',
                    onTap: () => exportCsv(context, ref))),
            const SizedBox(width: 10),
            Expanded(
                child: _ExportButton(
                    title: 'Laporan PDF',
                    subtitle: 'Ringkasan bulanan',
                    onTap: () => _comingSoon(context, 'Laporan PDF'))),
          ]),
          const SizedBox(height: 16),
          const SectionLabel('Cadangan'),
          const SizedBox(height: 8),
          AppCard(
            padding: EdgeInsets.zero,
            radius: 16,
            child: Column(children: [
              _MenuTile(
                icon: Icons.cloud_download_outlined,
                label: 'Backup data',
                onTap: () => backupData(context, ref),
              ),
              const Divider(height: 1, color: AppColors.divider),
              _MenuTile(
                icon: Icons.restore_rounded,
                label: 'Pulihkan dari backup',
                onTap: () => restoreData(context, ref),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          const Text(
            'Data hanya tersimpan di perangkat/browser ini. Backup berkala agar '
            'tidak hilang saat ganti HP atau membersihkan data browser.',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 24),
          const Text('DompetKu v1.0',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.badge});
  final IconData icon;
  final String label;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: AppColors.primary, size: 22),
      title: Text(label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (badge != null)
          Text(badge!,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        const Icon(Icons.chevron_right, color: AppColors.textMuted),
      ]),
    );
  }
}

class _ExportButton extends StatelessWidget {
  const _ExportButton(
      {required this.title, required this.subtitle, required this.onTap});
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(subtitle,
                style:
                    const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ]),
        ),
      ),
    );
  }
}
