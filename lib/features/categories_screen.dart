import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../data/database.dart';
import '../providers.dart';
import '../widgets/common.dart';

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  TxType _type = TxType.expense;

  @override
  Widget build(BuildContext context) {
    final expenseCount =
        ref.watch(categoriesProvider(TxType.expense)).valueOrNull?.length ?? 0;
    final incomeCount =
        ref.watch(categoriesProvider(TxType.income)).valueOrNull?.length ?? 0;
    final list = ref.watch(categoriesProvider(_type));

    return Scaffold(
      appBar: AppBar(title: const Text('Kelola kategori')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TypeToggle(
                value: _type,
                labels: [
                  'Pemasukan · $incomeCount',
                  'Pengeluaran · $expenseCount'
                ],
                onChanged: (t) => setState(() => _type = t),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: list.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => EmptyState(message: '$e'),
                  data: (items) => SingleChildScrollView(
                    child: AppCard(
                      padding: EdgeInsets.zero,
                      radius: 16,
                      child: Column(children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0)
                            const Divider(height: 1, color: AppColors.divider),
                          Padding(
                            padding: const EdgeInsets.only(
                                left: 14, right: 4, top: 6, bottom: 6),
                            child: Row(children: [
                              CategoryBadge(
                                  name: items[i].name, color: items[i].color),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(items[i].name,
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600)),
                              ),
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: Color(items[i].color),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Edit ${items[i].name}',
                                icon: const Icon(Icons.edit_outlined,
                                    size: 20, color: AppColors.textMuted),
                                onPressed: () => showCategoryEditor(
                                    context, ref,
                                    type: _type, existing: items[i]),
                              ),
                            ]),
                          ),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: AppColors.primarySoft,
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary, width: 1.5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
                onPressed: () => showCategoryEditor(context, ref, type: _type),
                child: const Text('+ Tambah kategori'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sama dengan `withLength(max: 40)` pada tabel Categories.
const _maxCategoryName = 40;

/// Bottom sheet tambah/edit kategori. Mengembalikan id kategori yang disimpan.
Future<int?> showCategoryEditor(
  BuildContext context,
  WidgetRef ref, {
  required TxType type,
  CategoryEntry? existing,
}) {
  final db = ref.read(databaseProvider);
  final name = TextEditingController(text: existing?.name ?? '');
  var color = existing?.color ?? AppColors.categoryPalette.first;
  var busy = false;
  String? error;

  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) {
        void fail(String message) {
          busy = false;
          if (sheetContext.mounted) setSheet(() => error = message);
        }

        Future<void> save() async {
          if (busy) return;
          final value = name.text.trim();
          if (value.isEmpty) {
            setSheet(() => error = 'Nama kategori wajib diisi');
            return;
          }
          // Batas DB dihitung per code unit (emoji bisa dihitung 2), bukan per karakter tampilan.
          if (value.length > _maxCategoryName) {
            setSheet(() => error = 'Nama terlalu panjang');
            return;
          }
          setSheet(() {
            busy = true;
            error = null;
          });
          int id;
          try {
            if (existing == null) {
              id = await db.addCategory(value, color, type);
            } else {
              await db.updateCategory(existing.id, value, color);
              id = existing.id;
            }
          } catch (e) {
            fail('Gagal menyimpan: $e');
            return;
          }
          if (sheetContext.mounted) Navigator.of(sheetContext).pop(id);
        }

        Future<void> remove() async {
          if (busy) return;
          setSheet(() {
            busy = true;
            error = null;
          });
          try {
            if (await db.categoryInUse(existing!.id)) {
              fail(
                  'Kategori masih dipakai transaksi atau transaksi berulang, jadi tidak bisa dihapus');
              return;
            }
            await db.deleteCategory(existing.id);
          } catch (e) {
            fail('Gagal menghapus: $e');
            return;
          }
          if (sheetContext.mounted) Navigator.of(sheetContext).pop();
        }

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.of(sheetContext).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(existing == null ? 'Kategori baru' : 'Edit kategori',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              TextField(
                controller: name,
                autofocus: existing == null,
                maxLength: _maxCategoryName,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                    labelText: 'Nama kategori',
                    counterText: '',
                    errorText: error),
                onChanged: (_) {
                  if (error != null) setSheet(() => error = null);
                },
                onSubmitted: (_) => save(),
              ),
              const SizedBox(height: 16),
              const SectionLabel('Warna'),
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final c in AppColors.categoryPalette)
                  Semantics(
                    button: true,
                    selected: c == color,
                    label: 'Warna',
                    child: GestureDetector(
                      onTap: () => setSheet(() => color = c),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: c == color
                                  ? AppColors.text
                                  : Colors.transparent,
                              width: 2.5),
                        ),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 20),
              FilledButton(
                  onPressed: busy ? null : save, child: const Text('Simpan')),
              if (existing != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: busy ? null : remove,
                  style:
                      TextButton.styleFrom(foregroundColor: AppColors.expense),
                  child: const Text('Hapus kategori'),
                ),
              ],
            ],
          ),
        );
      },
    ),
  );
}
