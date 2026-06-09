import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../shared/constants/app_constants.dart';

class LocalDatabase {
  LocalDatabase._();
  static final LocalDatabase instance = LocalDatabase._();

  Database? _db;

  Future<Database> get db async {
    _db ??= await _init();
    return _db!;
  }

  Future<Database> _init() async {
    // Use FFI for Windows/Linux desktop
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dir  = await getApplicationDocumentsDirectory();
    final path = join(dir.path, 'POS_SaaS', AppConstants.dbName);
    await Directory(dirname(path)).create(recursive: true);

    return openDatabase(
      path,
      version: AppConstants.dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (db) async {
        // Enable WAL mode for better concurrent read performance
        await db.execute('PRAGMA journal_mode=WAL');
        await db.execute('PRAGMA foreign_keys=ON');
      },
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute(_sql);
    debugPrint('[DB] Schema created at version $version');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE products ADD COLUMN image_url TEXT');
      await db.execute('ALTER TABLE products ADD COLUMN image_local_path TEXT');
    }
    debugPrint('[DB] Upgraded from $oldVersion to $newVersion');
  }

  // ── Full local schema ───────────────────────────────────────────────────────
  // Mirrors the backend schema. Every syncable record has:
  //   sync_status: 'pending' | 'synced' | 'failed'
  //   synced_at: nullable timestamp (epoch ms)
  //   device_id: the local device UUID
  // IDs are generated on-device as UUIDs — no server round-trip needed to create records.

  static const String _sql = '''
    -- ── Business config (set once during activation) ──────────────────────────
    CREATE TABLE IF NOT EXISTS config (
      key   TEXT PRIMARY KEY,
      value TEXT NOT NULL
    );

    -- ── Users ──────────────────────────────────────────────────────────────────
    CREATE TABLE IF NOT EXISTS users (
      id          TEXT PRIMARY KEY,
      business_id TEXT NOT NULL,
      branch_id   TEXT,
      name        TEXT NOT NULL,
      role        TEXT NOT NULL, -- CASHIER | MANAGER
      pin_hash    TEXT NOT NULL,
      is_active   INTEGER NOT NULL DEFAULT 1,
      created_at  INTEGER NOT NULL,
      updated_at  INTEGER NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'synced'
    );

    -- ── Categories ─────────────────────────────────────────────────────────────
    CREATE TABLE IF NOT EXISTS categories (
      id          TEXT PRIMARY KEY,
      business_id TEXT NOT NULL,
      name        TEXT NOT NULL,
      created_at  INTEGER NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'synced'
    );

    -- ── Suppliers ──────────────────────────────────────────────────────────────
    CREATE TABLE IF NOT EXISTS suppliers (
      id             TEXT PRIMARY KEY,
      business_id    TEXT NOT NULL,
      name           TEXT NOT NULL,
      address        TEXT,
      contact_person TEXT,
      contact_phone  TEXT,
      notes          TEXT,
      is_active      INTEGER NOT NULL DEFAULT 1,
      created_at     INTEGER NOT NULL,
      sync_status    TEXT NOT NULL DEFAULT 'synced'
    );

    -- ── Products ───────────────────────────────────────────────────────────────
    CREATE TABLE IF NOT EXISTS products (
      id           TEXT PRIMARY KEY,
      business_id  TEXT NOT NULL,
      category_id  TEXT,
      supplier_id  TEXT,
      name         TEXT NOT NULL,
      barcode      TEXT,
      image_url        TEXT,
      image_local_path TEXT,
      shelf_price  INTEGER NOT NULL, -- AFN whole integer
      cost_price   INTEGER,
      stock_qty    INTEGER NOT NULL DEFAULT 0,
      low_stock_at INTEGER,
      expiry_date  INTEGER,          -- epoch ms, nullable
      is_active    INTEGER NOT NULL DEFAULT 1,
      created_at   INTEGER NOT NULL,
      updated_at   INTEGER NOT NULL,
      sync_status  TEXT NOT NULL DEFAULT 'synced'
    );
    CREATE INDEX IF NOT EXISTS idx_products_barcode     ON products(barcode);
    CREATE INDEX IF NOT EXISTS idx_products_business_id ON products(business_id);
    CREATE INDEX IF NOT EXISTS idx_products_category_id ON products(category_id);

    -- ── Customers ──────────────────────────────────────────────────────────────
    CREATE TABLE IF NOT EXISTS customers (
      id          TEXT PRIMARY KEY,
      business_id TEXT NOT NULL,
      name        TEXT NOT NULL,
      phone       TEXT,
      address     TEXT,
      notes       TEXT,
      is_active   INTEGER NOT NULL DEFAULT 1,
      created_at  INTEGER NOT NULL,
      updated_at  INTEGER NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'synced'
    );
    CREATE INDEX IF NOT EXISTS idx_customers_business_id ON customers(business_id);
    CREATE INDEX IF NOT EXISTS idx_customers_phone       ON customers(phone);

    -- ── Sales ──────────────────────────────────────────────────────────────────
    CREATE TABLE IF NOT EXISTS sales (
      id             TEXT PRIMARY KEY,  -- UUID generated on device
      business_id    TEXT NOT NULL,
      branch_id      TEXT NOT NULL,
      user_id        TEXT NOT NULL,
      customer_id    TEXT,              -- null = walk-in
      session_id     TEXT,
      status         TEXT NOT NULL DEFAULT 'COMPLETED', -- COMPLETED | REFUNDED | HELD
      payment_method TEXT NOT NULL DEFAULT 'CASH',
      subtotal       INTEGER NOT NULL,  -- AFN
      discount_amt   INTEGER NOT NULL DEFAULT 0,
      total          INTEGER NOT NULL,  -- AFN
      note           TEXT,
      created_at     INTEGER NOT NULL,  -- epoch ms (device time)
      device_id      TEXT,
      sync_status    TEXT NOT NULL DEFAULT 'pending',
      synced_at      INTEGER
    );
    CREATE INDEX IF NOT EXISTS idx_sales_business_id ON sales(business_id);
    CREATE INDEX IF NOT EXISTS idx_sales_sync_status ON sales(sync_status);
    CREATE INDEX IF NOT EXISTS idx_sales_created_at  ON sales(created_at);

    -- ── Sale items ─────────────────────────────────────────────────────────────
    CREATE TABLE IF NOT EXISTS sale_items (
      id           TEXT PRIMARY KEY,
      sale_id      TEXT NOT NULL,
      product_id   TEXT NOT NULL,
      product_name TEXT NOT NULL,  -- snapshot at time of sale
      unit_price   INTEGER NOT NULL,
      quantity     INTEGER NOT NULL,
      discount     INTEGER NOT NULL DEFAULT 0,
      total        INTEGER NOT NULL,
      FOREIGN KEY (sale_id) REFERENCES sales(id)
    );
    CREATE INDEX IF NOT EXISTS idx_sale_items_sale_id ON sale_items(sale_id);

    -- ── Inventory movements (delta events — never raw overwrites) ──────────────
    CREATE TABLE IF NOT EXISTS inventory_movements (
      id          TEXT PRIMARY KEY,
      business_id TEXT NOT NULL,
      product_id  TEXT NOT NULL,
      branch_id   TEXT NOT NULL,
      type        TEXT NOT NULL, -- SALE | REFUND | ADJUSTMENT | INITIAL
      delta       INTEGER NOT NULL, -- positive=in, negative=out
      note        TEXT,
      sale_id     TEXT,
      created_at  INTEGER NOT NULL,
      device_id   TEXT,
      sync_status TEXT NOT NULL DEFAULT 'pending',
      synced_at   INTEGER
    );
    CREATE INDEX IF NOT EXISTS idx_inv_mov_product_id  ON inventory_movements(product_id);
    CREATE INDEX IF NOT EXISTS idx_inv_mov_sync_status ON inventory_movements(sync_status);

    -- ── Debt events (balance derived from events, never stored raw) ────────────
    CREATE TABLE IF NOT EXISTS debt_events (
      id          TEXT PRIMARY KEY,
      business_id TEXT NOT NULL,
      customer_id TEXT NOT NULL,
      sale_id     TEXT,
      type        TEXT NOT NULL, -- CHARGE | PAYMENT
      amount      INTEGER NOT NULL, -- AFN
      note        TEXT,
      created_at  INTEGER NOT NULL,
      device_id   TEXT,
      sync_status TEXT NOT NULL DEFAULT 'pending',
      synced_at   INTEGER
    );
    CREATE INDEX IF NOT EXISTS idx_debt_customer_id  ON debt_events(customer_id);
    CREATE INDEX IF NOT EXISTS idx_debt_sync_status  ON debt_events(sync_status);

    -- ── App logs (synced to backend for remote debugging) ─────────────────────
    CREATE TABLE IF NOT EXISTS app_logs (
      id          TEXT PRIMARY KEY,
      business_id TEXT NOT NULL,
      branch_id   TEXT,
      device_id   TEXT,
      level       TEXT NOT NULL, -- INFO | WARN | ERROR
      event       TEXT NOT NULL,
      detail      TEXT,
      created_at  INTEGER NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'pending',
      synced_at   INTEGER
    );
    CREATE INDEX IF NOT EXISTS idx_logs_sync_status ON app_logs(sync_status);
    CREATE INDEX IF NOT EXISTS idx_logs_created_at  ON app_logs(created_at);


    -- ── Branches (cached from server on activation) ───────────────────────────
    CREATE TABLE IF NOT EXISTS branches (
      id          TEXT PRIMARY KEY,
      business_id TEXT NOT NULL,
      name        TEXT NOT NULL,
      address     TEXT,
      phone       TEXT,
      is_active   INTEGER NOT NULL DEFAULT 1,
      created_at  INTEGER NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'synced'
    );
    CREATE INDEX IF NOT EXISTS idx_branches_business_id ON branches(business_id);

    -- ── Deliveries (cached/synced from server) ────────────────────────────────
    CREATE TABLE IF NOT EXISTS deliveries (
      id              TEXT PRIMARY KEY,
      sale_id         TEXT NOT NULL UNIQUE,
      customer_name   TEXT NOT NULL,
      phone           TEXT NOT NULL,
      address         TEXT NOT NULL,
      delivery_fee    INTEGER NOT NULL,
      status          TEXT NOT NULL DEFAULT 'PENDING',
      note            TEXT,
      dispatched_at   INTEGER,
      delivered_at    INTEGER,
      created_at      INTEGER NOT NULL,
      sync_status     TEXT NOT NULL DEFAULT 'pending',
      synced_at       INTEGER
    );
    CREATE INDEX IF NOT EXISTS idx_deliveries_sale_id    ON deliveries(sale_id);
    CREATE INDEX IF NOT EXISTS idx_deliveries_status     ON deliveries(status);

    -- ── Shift sessions (Pro/Enterprise) ───────────────────────────────────────
    CREATE TABLE IF NOT EXISTS shift_sessions (
      id           TEXT PRIMARY KEY,
      business_id  TEXT NOT NULL,
      branch_id    TEXT NOT NULL,
      user_id      TEXT NOT NULL,
      opening_cash INTEGER NOT NULL DEFAULT 0,
      closing_cash INTEGER NOT NULL DEFAULT 0,
      started_at   INTEGER NOT NULL,
      ended_at     INTEGER,
      sync_status  TEXT NOT NULL DEFAULT 'pending',
      synced_at    INTEGER
    );
    CREATE INDEX IF NOT EXISTS idx_sessions_business_id ON shift_sessions(business_id);
    CREATE INDEX IF NOT EXISTS idx_sessions_branch_id   ON shift_sessions(branch_id);
    CREATE INDEX IF NOT EXISTS idx_sessions_started_at  ON shift_sessions(started_at);

    -- ── Held (parked) orders ───────────────────────────────────────────────────
    CREATE TABLE IF NOT EXISTS held_orders (
      id          TEXT PRIMARY KEY,
      label       TEXT,
      cart_json   TEXT NOT NULL,  -- JSON snapshot of cart items
      customer_id TEXT,
      created_at  INTEGER NOT NULL
    );
  ''';

  // ── Helper: query with logging ────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> query(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
    String? orderBy,
    int? limit,
  }) async {
    final database = await db;
    return database.query(
      table,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
      limit: limit,
    );
  }

  Future<int> insert(String table, Map<String, dynamic> values) async {
    final database = await db;
    return database.insert(table, values, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> update(
    String table,
    Map<String, dynamic> values, {
    required String where,
    required List<dynamic> whereArgs,
  }) async {
    final database = await db;
    return database.update(table, values, where: where, whereArgs: whereArgs);
  }

  Future<int> delete(
    String table, {
    required String where,
    required List<dynamic> whereArgs,
  }) async {
    final database = await db;
    return database.delete(table, where: where, whereArgs: whereArgs);
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final database = await db;
    return database.transaction(action);
  }

  Future<List<Map<String, dynamic>>> rawQuery(String sql, [List<dynamic>? args]) async {
    final database = await db;
    return database.rawQuery(sql, args);
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
