import '../../../core/database/local_database.dart';

/// Generates sequential receipt numbers: REC-000001, REC-000002, ...
/// Stored in the local config table so it survives app restarts.
class ReceiptNumberService {
  ReceiptNumberService._();
  static final ReceiptNumberService instance = ReceiptNumberService._();

  static const _key = 'receipt_counter';

  Future<String> next() async {
    final db  = LocalDatabase.instance;
    final row = await db.query('config', where: 'key = ?', whereArgs: [_key]);

    int counter = 1;
    if (row.isNotEmpty) {
      counter = int.parse(row.first['value'] as String) + 1;
      await db.update(
        'config',
        {'value': counter.toString()},
        where: 'key = ?',
        whereArgs: [_key],
      );
    } else {
      await db.insert('config', {'key': _key, 'value': '1'});
    }

    // REC-000001 format — 6 digits, pads as business grows
    return 'REC-${counter.toString().padLeft(6, '0')}';
  }

  Future<int> currentCount() async {
    final db  = LocalDatabase.instance;
    final row = await db.query('config', where: 'key = ?', whereArgs: [_key]);
    if (row.isEmpty) return 0;
    return int.parse(row.first['value'] as String);
  }
}
