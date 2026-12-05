import 'dart:convert';

import 'package:drift/drift.dart';

import 'database.dart';

/// Penanda file backup Dompetku dan versi formatnya. Naikkan [kBackupVersion]
/// hanya jika struktur JSON berubah, dan tetap dukung versi lama saat membaca.
const kBackupFormat = 'dompetku-backup';

/// Riwayat: 1 — kategori, transaksi, anggaran; 2 — + transaksi berulang.
const kBackupVersion = 2;

/// Isi satu file backup yang sudah divalidasi.
class BackupData {
  const BackupData({
    required this.exportedAt,
    required this.categories,
    required this.transactions,
    required this.budgets,
    this.recurring = const [],
  });

  final DateTime? exportedAt;
  final List<CategoryEntry> categories;
  final List<TxEntry> transactions;
  final List<BudgetEntry> budgets;
  final List<RecurringEntry> recurring;

  Map<String, Object?> toJson() => {
        'format': kBackupFormat,
        'version': kBackupVersion,
        'exportedAt': exportedAt?.toIso8601String(),
        'categories': [
          for (final c in categories)
            {'id': c.id, 'name': c.name, 'color': c.color, 'type': c.type.name},
        ],
        'transactions': [
          for (final t in transactions)
            {
              'id': t.id,
              'amount': t.amount,
              'type': t.type.name,
              'categoryId': t.categoryId,
              // Waktu lokal tanpa zona, sama seperti yang ditampilkan aplikasi.
              'date': t.date.toIso8601String(),
              'note': t.note,
            },
        ],
        'budgets': [
          for (final b in budgets)
            {'categoryId': b.categoryId, 'amount': b.amount},
        ],
        'recurring': [
          for (final r in recurring)
            {
              'id': r.id,
              'amount': r.amount,
              'type': r.type.name,
              'categoryId': r.categoryId,
              'note': r.note,
              'firstDate': r.firstDate.toIso8601String(),
              'generatedCount': r.generatedCount,
              'active': r.active,
            },
        ],
      };

  Uint8List encode() => Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(toJson())));

  /// Baca & validasi SELURUH isi file sebelum apa pun diubah di database.
  /// Melempar [FormatException] berbahasa Indonesia jika file tidak valid.
  factory BackupData.decode(List<int> bytes) {
    Object? root;
    try {
      var text = utf8.decode(bytes);
      if (text.startsWith('﻿')) text = text.substring(1);
      root = jsonDecode(text);
    } on FormatException {
      throw const FormatException(
          'File bukan backup Dompetku (bukan JSON yang valid).');
    }
    if (root is! Map<String, Object?> || root['format'] != kBackupFormat) {
      throw const FormatException('File ini bukan backup Dompetku.');
    }
    final version = root['version'];
    if (version is! int || version < 1) {
      throw const FormatException('Versi backup tidak dikenali.');
    }
    if (version > kBackupVersion) {
      throw const FormatException(
          'Backup dibuat oleh versi Dompetku yang lebih baru. Perbarui aplikasi dulu.');
    }

    List<Map<String, Object?>> list(String key) {
      final v = root as Map<String, Object?>;
      final items = v[key];
      if (items is! List || items.any((e) => e is! Map<String, Object?>)) {
        throw FormatException('Bagian "$key" di backup rusak.');
      }
      return items.cast<Map<String, Object?>>();
    }

    Never bad(String what) => throw FormatException('Backup rusak: $what.');
    int intField(Map<String, Object?> m, String k, String ctx) {
      final v = m[k];
      return v is int ? v : bad('$ctx tidak punya "$k" yang valid');
    }

    TxType typeField(Map<String, Object?> m, String ctx) {
      final v = m['type'];
      for (final t in TxType.values) {
        if (t.name == v) return t;
      }
      bad('$ctx punya jenis "$v" yang tidak dikenal');
    }

    final categories = <CategoryEntry>[];
    final catType = <int, TxType>{};
    for (final m in list('categories')) {
      final id = intField(m, 'id', 'kategori');
      final name = m['name'];
      if (name is! String || name.trim().isEmpty || name.length > 40) {
        bad('kategori #$id punya nama tidak valid');
      }
      if (catType.containsKey(id)) bad('id kategori #$id ganda');
      final type = typeField(m, 'kategori #$id');
      catType[id] = type;
      categories.add(CategoryEntry(
          id: id,
          name: name,
          color: intField(m, 'color', 'kategori #$id'),
          type: type));
    }

    final transactions = <TxEntry>[];
    final txIds = <int>{};
    for (final m in list('transactions')) {
      final id = intField(m, 'id', 'transaksi');
      if (!txIds.add(id)) bad('id transaksi #$id ganda');
      final amount = intField(m, 'amount', 'transaksi #$id');
      if (amount <= 0) bad('transaksi #$id bernominal $amount');
      final categoryId = intField(m, 'categoryId', 'transaksi #$id');
      if (!catType.containsKey(categoryId)) {
        bad('transaksi #$id memakai kategori #$categoryId yang tidak ada');
      }
      final rawDate = m['date'];
      final date = rawDate is String ? DateTime.tryParse(rawDate) : null;
      if (date == null) bad('transaksi #$id punya tanggal tidak valid');
      final note = m['note'];
      if (note != null && note is! String) {
        bad('transaksi #$id punya catatan tidak valid');
      }
      transactions.add(TxEntry(
        id: id,
        amount: amount,
        type: typeField(m, 'transaksi #$id'),
        categoryId: categoryId,
        date: date.toLocal(),
        note: note as String?,
      ));
    }

    final budgets = <BudgetEntry>[];
    final budgetCats = <int>{};
    for (final m in list('budgets')) {
      final categoryId = intField(m, 'categoryId', 'anggaran');
      if (catType[categoryId] != TxType.expense) {
        bad('anggaran untuk kategori #$categoryId yang bukan kategori pengeluaran');
      }
      if (!budgetCats.add(categoryId)) {
        bad('anggaran kategori #$categoryId ganda');
      }
      final amount = intField(m, 'amount', 'anggaran kategori #$categoryId');
      if (amount <= 0) bad('anggaran kategori #$categoryId bernominal $amount');
      budgets.add(BudgetEntry(categoryId: categoryId, amount: amount));
    }

    // Versi 1 belum punya transaksi berulang.
    final recurring = <RecurringEntry>[];
    final ruleIds = <int>{};
    for (final m
        in version >= 2 ? list('recurring') : const <Map<String, Object?>>[]) {
      final id = intField(m, 'id', 'transaksi berulang');
      final ctx = 'transaksi berulang #$id';
      if (!ruleIds.add(id)) bad('id $ctx ganda');
      final amount = intField(m, 'amount', ctx);
      if (amount <= 0) bad('$ctx bernominal $amount');
      final type = typeField(m, ctx);
      final categoryId = intField(m, 'categoryId', ctx);
      if (catType[categoryId] != type) {
        bad('$ctx memakai kategori #$categoryId yang tidak ada atau jenisnya berbeda');
      }
      final rawDate = m['firstDate'];
      final firstDate = rawDate is String ? DateTime.tryParse(rawDate) : null;
      if (firstDate == null) bad('$ctx punya tanggal tidak valid');
      final count = intField(m, 'generatedCount', ctx);
      if (count < 0) bad('$ctx punya generatedCount negatif');
      final note = m['note'];
      if (note != null && note is! String) {
        bad('$ctx punya catatan tidak valid');
      }
      final active = m['active'];
      if (active is! bool) bad('$ctx tidak punya status aktif yang valid');
      recurring.add(RecurringEntry(
        id: id,
        amount: amount,
        type: type,
        categoryId: categoryId,
        note: note as String?,
        firstDate: firstDate.toLocal(),
        generatedCount: count,
        active: active,
      ));
    }

    final exportedAt = root['exportedAt'];
    return BackupData(
      exportedAt: exportedAt is String ? DateTime.tryParse(exportedAt) : null,
      categories: categories,
      transactions: transactions,
      budgets: budgets,
      recurring: recurring,
    );
  }
}

extension BackupDatabase on AppDatabase {
  /// Ambil semua data sebagai satu backup.
  Future<BackupData> createBackup({required DateTime now}) async {
    return transaction(() async {
      return BackupData(
        exportedAt: now,
        categories: await (select(categories)
              ..orderBy([(c) => OrderingTerm.asc(c.id)]))
            .get(),
        transactions: await (select(transactions)
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get(),
        budgets: await select(budgets).get(),
        recurring: await (select(recurringRules)
              ..orderBy([(r) => OrderingTerm.asc(r.id)]))
            .get(),
      );
    });
  }

  /// Ganti SELURUH data dengan isi backup, dalam satu transaksi: jika ada yang
  /// gagal di tengah jalan, semua dibatalkan dan data lama tetap utuh.
  Future<void> restoreBackup(BackupData data) {
    return transaction(() async {
      await delete(budgets).go();
      await delete(recurringRules).go();
      await delete(transactions).go();
      await delete(categories).go();
      await batch((b) {
        b.insertAll(categories, data.categories);
        b.insertAll(transactions, data.transactions);
        b.insertAll(budgets, data.budgets);
        b.insertAll(recurringRules, data.recurring);
      });
    });
  }
}
