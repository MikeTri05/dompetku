import 'package:dompetku/core/budget.dart';
import 'package:dompetku/data/database.dart';
import 'package:dompetku/widgets/common.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

CategoryEntry cat(int id, String name) =>
    CategoryEntry(id: id, name: name, color: 0xFF000000, type: TxType.expense);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('budgetLevel', () {
    test('batas 80% dan 100%', () {
      expect(budgetLevel(0, 1000), BudgetLevel.safe);
      expect(budgetLevel(799, 1000), BudgetLevel.safe);
      expect(budgetLevel(800, 1000), BudgetLevel.warning);
      expect(budgetLevel(999, 1000), BudgetLevel.warning);
      expect(budgetLevel(1000, 1000), BudgetLevel.over);
      expect(budgetLevel(1500, 1000), BudgetLevel.over);
    });

    test('limit tidak valid dianggap aman', () {
      expect(budgetLevel(100, 0), BudgetLevel.safe);
    });

    test('tidak meluap untuk nominal besar (12 digit)', () {
      expect(budgetLevel(800000000000, 999999999999), BudgetLevel.warning);
    });
  });

  test('buildBudgetStatuses: gabung, abaikan kategori hilang, urut rasio', () {
    final result = buildBudgetStatuses(
      budgets: const [
        BudgetEntry(categoryId: 1, amount: 1000),
        BudgetEntry(categoryId: 2, amount: 1000),
        BudgetEntry(categoryId: 99, amount: 1000), // kategori tidak ada
      ],
      expenseCategories: [cat(1, 'Makan'), cat(2, 'Transport'), cat(3, 'Kos')],
      totals: const [
        CategoryTotal(id: 2, name: 'Transport', color: 0, total: 900),
        CategoryTotal(
            id: 3, name: 'Kos', color: 0, total: 5000), // tanpa anggaran
      ],
    );
    expect(result.map((s) => s.category.id), [2, 1]);
    expect(result.first.spent, 900);
    expect(result.first.percent, 90);
    expect(result.first.remaining, 100);
    expect(result.last.spent, 0);
  });

  group('budgetCrossingMessage', () {
    String? msg(int before, int after) => budgetCrossingMessage(
        categoryName: 'Makan',
        limit: 1000000,
        spentBefore: before,
        spentAfter: after);

    test('tidak ada pesan bila level sama', () {
      expect(msg(0, 500000), isNull);
      expect(msg(810000, 850000), isNull);
      expect(msg(1100000, 1200000), isNull);
    });

    test('aman -> hampir habis', () {
      expect(msg(700000, 850000),
          'Anggaran Makan sudah terpakai 85% · sisa Rp 150.000');
    });

    test('-> habis tepat', () {
      expect(msg(900000, 1000000), 'Anggaran Makan bulan ini sudah habis');
    });

    test('-> terlampaui (melompati level hampir habis)', () {
      expect(msg(100000, 1250000), 'Anggaran Makan terlampaui Rp 250.000');
    });

    test('turun level (edit nominal jadi lebih kecil) tidak memberi pesan', () {
      expect(msg(1200000, 300000), isNull);
    });
  });

  group('RupiahInputFormatter', () {
    final f = RupiahInputFormatter(maxDigits: 12);
    TextEditingValue v(String t) => TextEditingValue(text: t);

    test('kelompokkan ribuan & buang non-digit / nol depan', () {
      expect(f.formatEditUpdate(v(''), v('1500000')).text, '1.500.000');
      expect(f.formatEditUpdate(v(''), v('00123')).text, '123');
      expect(f.formatEditUpdate(v(''), v('1a2.3')).text, '123');
      expect(f.formatEditUpdate(v(''), v('0')).text, '');
    });

    test('tolak lebih dari maxDigits', () {
      final old = v('999.999.999.999');
      expect(f.formatEditUpdate(old, v('9999999999999')), old);
    });

    TextEditingValue at(String t, int caret) => TextEditingValue(
        text: t, selection: TextSelection.collapsed(offset: caret));

    test('edit di tengah: kursor tetap di posisinya (bukan lompat ke akhir)',
        () {
      // "1|.500.000" -> backspace hapus "1" -> ".500.000", kursor 0
      final r1 = f.formatEditUpdate(at('1.500.000', 1), at('.500.000', 0));
      expect(r1.text, '500.000');
      expect(r1.selection.baseOffset, 0);
      // ketik "2" di depan -> "2500.000", kursor 1
      final r2 = f.formatEditUpdate(r1, at('2500.000', 1));
      expect(r2.text, '2.500.000');
      expect(r2.selection.baseOffset, 1);
      expect(RupiahInputFormatter.parse(r2.text), 2500000);
    });

    test('backspace tepat setelah titik menghapus angka sebelum titik', () {
      // "1.|500.000" -> backspace menghapus "." -> "1500.000", kursor 1
      final r = f.formatEditUpdate(at('1.500.000', 2), at('1500.000', 1));
      expect(r.text, '500.000');
      expect(r.selection.baseOffset, 0);
    });

    test('tempel nominal dengan desimal tidak dikali 100', () {
      final r = f.formatEditUpdate(at('', 0), at('Rp 1.500.000,00', 15));
      expect(r.text, '1.500.000');
      expect(r.selection.baseOffset, 9);
      expect(RupiahInputFormatter.parse('1.500.000,00'), 1500000);
    });

    test('mengetik biasa di akhir: kursor di akhir', () {
      final r = f.formatEditUpdate(at('150.000', 7), at('150.0000', 8));
      expect(r.text, '1.500.000');
      expect(r.selection.baseOffset, 9);
    });

    test('parse & format bolak-balik', () {
      expect(RupiahInputFormatter.parse('1.500.000'), 1500000);
      expect(RupiahInputFormatter.parse(''), 0);
      expect(RupiahInputFormatter.format(1500000), '1.500.000');
      expect(RupiahInputFormatter.format(0), '');
    });
  });

  group('defisit', () {
    final dec = DateTime(2026, 12);

    test('kontribusi saldo: +pemasukan, −pengeluaran, 0 di luar bulan', () {
      expect(
          balanceContribution(
              type: TxType.income,
              amount: 360000,
              date: DateTime(2026, 12, 1),
              month: dec),
          360000);
      expect(
          balanceContribution(
              type: TxType.expense,
              amount: 85000,
              date: DateTime(2026, 12, 31, 23),
              month: dec),
          -85000);
      expect(
          balanceContribution(
              type: TxType.expense,
              amount: 85000,
              date: DateTime(2027, 1, 1),
              month: dec),
          0);
    });

    test('pesan hanya saat saldo berubah dari >= 0 menjadi minus', () {
      // Contoh: gaji 360rb, transport 295rb (saldo 65rb), lalu makan 85rb.
      expect(deficitCrossingMessage(balanceBefore: 65000, balanceAfter: -20000),
          'Pengeluaran bulan ini melebihi pemasukan · saldo −Rp 20.000');
      expect(deficitCrossingMessage(balanceBefore: 0, balanceAfter: -1),
          isNotNull);
      expect(
          deficitCrossingMessage(balanceBefore: -20000, balanceAfter: -50000),
          isNull);
      expect(deficitCrossingMessage(balanceBefore: 65000, balanceAfter: 0),
          isNull);
      expect(deficitCrossingMessage(balanceBefore: -20000, balanceAfter: 10000),
          isNull);
    });

    test('anggaran vs pemasukan', () {
      expect(budgetOverIncome(totalBudget: 400000, income: 360000), 40000);
      expect(budgetOverIncome(totalBudget: 350000, income: 360000), isNull);
      expect(budgetOverIncome(totalBudget: 360000, income: 360000), isNull);
      expect(budgetOverIncome(totalBudget: 400000, income: 0),
          isNull); // belum gajian
    });
  });
}
