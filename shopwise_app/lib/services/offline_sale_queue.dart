import 'dart:async' as dart_async;
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_exception.dart';
import '../models/sale_request.dart';
import '../repositories/sales_repository.dart';
import 'legacy_sale_import.dart';

/// Status values stored in the [_colStatus] column.
class _Status {
  static const pending = 'pending';
  static const failed = 'failed';
  static const synced = 'synced';
  static const review = 'review';
}

/// SQLite-backed pending-sale queue.
///
/// Replaces the previous SharedPreferences implementation with a proper
/// transactional database so that:
///   • Entries survive app-kill, OS storage trimming and low-memory evictions.
///   • Each write is atomic — a half-written entry can never corrupt the queue.
///   • A stable, server-generated invoice id prevents duplicate commits even
///     after repeated retries.
///
/// **Public API is unchanged** — all callers ([main.dart], [create_sale_screen],
/// [pending_sales_screen]) continue to use [start], [enqueue], [pending] and
/// [sync] with the same signatures and return shapes.
class OfflineSaleQueue {
  OfflineSaleQueue._();
  static final instance = OfflineSaleQueue._();

  // ── DB constants ────────────────────────────────────────────────────────────
  static const _dbName = 'shopwise_pending_sales.db';
  static const _dbVersion = 1;
  static const _table = 'pending_sales';

  static const _colId = 'id'; // TEXT PRIMARY KEY — Firestore doc id
  static const _colShopId = 'shop_id'; // TEXT — owner's Firebase UID
  static const _colCreatedAt = 'created_at'; // TEXT — ISO-8601 UTC
  static const _colPayload = 'payload'; // TEXT — JSON of items/payments/etc.
  static const _colStatus = 'status'; // TEXT — pending | failed | synced
  static const _colError = 'error'; // TEXT — last error message, nullable
  static const _colRetryCount = 'retry_count'; // INTEGER

  // ── Runtime state ────────────────────────────────────────────────────────────
  Database? _db;
  dart_async.Timer? _timer;
  bool _syncing = false;
  Future<void>? _importing;
  String? _importShop;
  final _sales = SalesRepository();

  String? get _shop => FirebaseAuth.instance.currentUser?.uid;

  // ── Initialisation ───────────────────────────────────────────────────────────

  /// Opens (or creates) the SQLite database. Idempotent — safe to call twice.
  Future<Database> _openDb() async {
    if (_db != null && _db!.isOpen) return _db!;
    final dbsPath = await getDatabasesPath();
    final path = p.join(dbsPath, _dbName);
    _db = await openDatabase(
      path,
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            $_colId         TEXT    PRIMARY KEY,
            $_colShopId     TEXT    NOT NULL,
            $_colCreatedAt  TEXT    NOT NULL,
            $_colPayload    TEXT    NOT NULL,
            $_colStatus     TEXT    NOT NULL DEFAULT '${_Status.pending}',
            $_colError      TEXT,
            $_colRetryCount INTEGER NOT NULL DEFAULT 0
          )
        ''');
      },
    );
    return _db!;
  }

  // Keep the original preferences intact. Only import rows with an explicit
  // owner, original ID and timestamp. Imported rows require manual review.
  Future<void> _importLegacy(Database db, String shop) async {
    if (_importing != null) {
      await _importing;
      if (_importShop != shop) return _importLegacy(db, shop);
      return;
    }
    _importShop = shop;
    final operation = () async {
      final prefs = await SharedPreferences.getInstance();
      for (final key in const [
        'pending_sales', 'shopwise_pending_sales', 'offline_sales',
      ]) {
        for (final row in LegacySaleImport.parse(prefs.get(key), shop)) {
          final marker = 'shopwise_import_v1_' + shop + '_' + row.id;
          if (prefs.getBool(marker) == true) continue;
          await db.insert(_table, {
            _colId: row.id,
            _colShopId: shop,
            _colCreatedAt: row.createdAt.toIso8601String(),
            _colPayload: jsonEncode(row.payload),
            _colStatus: _Status.review,
            _colError: 'পুরোনো বিক্রি। আগের চালানের সঙ্গে মিলিয়ে তারপর আলাদাভাবে sync করুন।',
            _colRetryCount: 0,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
          await prefs.setBool(marker, true);
        }
      }
    }();
    _importing = operation;
    try {
      await operation;
    } finally {
      _importing = null;
    }
  }

  /// Review one imported sale without retrying other legacy rows.
  Future<void> retryReviewed(String id) async {
    final shop = _shop;
    if (shop == null || _syncing) return;
    final db = await _openDb();
    final changed = await db.update(_table,
      {_colStatus: _Status.failed},
      where: '$_colId = ? AND $_colShopId = ? AND $_colStatus = ?',
      whereArgs: [id, shop, _Status.review],
    );
    if (changed > 0) await sync(retryFailed: true, onlyId: id);
  }

  // ── Public API ───────────────────────────────────────────────────────────────

  /// Starts the 30-second background sync timer and immediately attempts one
  /// sync pass. Called once from [main].
  void start() {
    _timer ??= dart_async.Timer.periodic(
      const Duration(seconds: 30),
      (_) => sync(),
    );
    dart_async.unawaited(sync());
  }

  /// Saves [request] as a pending entry in SQLite.
  ///
  /// Throws [StateError] if the user is not signed in.
  Future<void> enqueue(SaleRequest request) async {
    final shop = _shop;
    if (shop == null) throw StateError('Shop unavailable — user not signed in');

    final db = await _openDb();
    final id = FirebaseFirestore.instance.collection('shops').doc().id;
    final now = DateTime.now().toUtc().toIso8601String();

    // Serialise every field needed to reconstruct the SaleRequest at sync time,
    // including customerDocId / customerName which are not in toJson().
    final payload = jsonEncode(<String, dynamic>{
      'items': request.items.map((i) => i.toJson()).toList(),
      'payments': request.payments.map((p) => p.toJson()).toList(),
      'discount': request.discount,
      'customerDocId': request.customerDocId,
      'customerName': request.customerName,
      if (request.returnDate != null)
        'returnDate': request.returnDate!.toIso8601String(),
    });

    await db.insert(
      _table,
      {
        _colId: id,
        _colShopId: shop,
        _colCreatedAt: now,
        _colPayload: payload,
        _colStatus: _Status.pending,
        _colError: null,
        _colRetryCount: 0,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// Returns all non-synced entries for the current user, ordered oldest first.
  ///
  /// Each map contains:
  ///   `id`, `createdAt`, `items`, `payments`, `discount`,
  ///   `customerDocId`, `customerName`, `error` (nullable).
  ///
  /// This matches the shape previously returned by the SharedPreferences
  /// implementation so [PendingSalesScreen] needs no changes.
  Future<List<Map<String, dynamic>>> pending() async {
    final shop = _shop;
    if (shop == null) return const [];

    final db = await _openDb();
    await _importLegacy(db, shop);
    final rows = await db.query(
      _table,
      where: '$_colShopId = ? AND $_colStatus != ?',
      whereArgs: [shop, _Status.synced],
      orderBy: '$_colCreatedAt ASC',
    );

    return rows.map((row) {
      final payload = _decodePayload(row[_colPayload] as String? ?? '{}');
      return <String, dynamic>{
        'id': row[_colId],
        'createdAt': row[_colCreatedAt],
        'error': row[_colError],
        'retryCount': row[_colRetryCount],
        'status': row[_colStatus],
        // Flatten payload fields to top level for backward compatibility.
        ...payload,
      };
    }).toList();
  }

  /// Attempts to sync pending entries with Firestore.
  ///
  /// Pass [retryFailed] = true (from the UI retry button) to also re-attempt
  /// entries that previously failed with a business-logic error.
  Future<void> sync({bool retryFailed = false, String? onlyId}) async {
    final shop = _shop;
    if (shop == null || _syncing) return;
    _syncing = true;

    try {
      final db = await _openDb();

      await _importLegacy(db, shop);
      // Fetch pending (and optionally failed) entries for this shop.
      final whereClause = retryFailed
          ? '$_colShopId = ? AND $_colStatus IN (?, ?)'
          : '$_colShopId = ? AND $_colStatus = ?';
      final whereArgs = retryFailed
          ? [shop, _Status.pending, _Status.failed]
          : [shop, _Status.pending];

      final rows = await db.query(
        _table,
        where: whereClause,
        whereArgs: whereArgs,
        orderBy: '$_colCreatedAt ASC',
      );

      for (final row in rows) {
        // Abort mid-pass if the user signed out.
        if (_shop != shop) break;

        final id = row[_colId]?.toString() ?? '';
        final createdAtRaw =
            row[_colCreatedAt]?.toString() ?? DateTime.now().toUtc().toIso8601String();
        final payload = _decodePayload(row[_colPayload]?.toString() ?? '{}');

        // Skip malformed rows.
        if (id.isEmpty || (onlyId != null && id != onlyId)) continue;

        try {
          // ── Idempotency check ──────────────────────────────────────────────
          // Check the server first (covers interrupted previous commits).
          final invoiceSnap = await FirebaseFirestore.instance
              .collection('shops')
              .doc(shop)
              .collection('invoices')
              .doc(id)
              .get(const GetOptions(source: Source.server))
              .timeout(const Duration(seconds: 12));

          if (!invoiceSnap.exists) {
            if (_shop != shop) break;
            if (payload['items'] is! List || (payload['items'] as List).isEmpty) {
              throw ApiException(message: 'Pending sale has invalid or empty items');
            }
            final request = _buildRequest(payload);
            await _sales.processSale(
              request,
              queuedId: id,
              queuedShopId: shop,
              queuedAt: DateTime.parse(createdAtRaw),
            );
          }

          // Mark as synced so it is excluded from future passes.
          await db.update(
            _table,
            {_colStatus: _Status.synced, _colError: null},
            where: '$_colId = ?',
            whereArgs: [id],
          );
        } on ApiException catch (error) {
          // Business-logic failure (insufficient stock, deleted product, etc.)
          // — mark failed so the user can review it. Do not auto-retry.
          await db.update(
            _table,
            {
              _colStatus: _Status.failed,
              _colError: error.message,
              _colRetryCount: (row[_colRetryCount] as int? ?? 0) + 1,
            },
            where: '$_colId = ?',
            whereArgs: [id],
          );
        } on FirebaseException {
          // Network / Firestore service error — keep status as-is and try
          // again on the next timer tick.
          break;
        } on dart_async.TimeoutException {
          // Server unreachable — stop this pass and retry later.
          break;
        } catch (error) {
          // Unexpected error — mark failed with a generic message.
          await db.update(
            _table,
            {
              _colStatus: _Status.failed,
              _colError:
                  'Pending sale could not be processed. Review before retrying.',
              _colRetryCount: (row[_colRetryCount] as int? ?? 0) + 1,
            },
            where: '$_colId = ?',
            whereArgs: [id],
          );
        }
      }

      // House-keeping: remove synced rows older than 30 days.
      final cutoff = DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 30))
          .toIso8601String();
      await db.delete(
        _table,
        where: '$_colStatus = ? AND $_colCreatedAt < ?',
        whereArgs: [_Status.synced, cutoff],
      );
    } catch (error) {
      // Top-level guard: never let the queue crash the app.
      debugPrint('OfflineSaleQueue.sync error: $error');
    } finally {
      _syncing = false;
    }
  }

  /// Permanently removes an entry by [id].
  ///
  /// Used by the UI to discard a failed entry after the shopkeeper has reviewed
  /// it. The entry must belong to the current user's shop.
  Future<void> discard(String id) async {
    final shop = _shop;
    if (shop == null) return;
    final db = await _openDb();
    await db.delete(
      _table,
      where: '$_colId = ? AND $_colShopId = ?',
      whereArgs: [id, shop],
    );
  }

  /// Returns true if there are any pending or failed entries for the current
  /// user. Used to warn before logout.
  Future<bool> hasUnsyncedEntries() async {
    final shop = _shop;
    if (shop == null) return false;
    final db = await _openDb();
    await _importLegacy(db, shop);
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM $_table '
      'WHERE $_colShopId = ? AND $_colStatus != ?',
      [shop, _Status.synced],
    );
    return (result.first['cnt'] as int? ?? 0) > 0;
  }

  // ── Private helpers ──────────────────────────────────────────────────────────

  /// Safely decodes a JSON string; returns an empty map on any parse error.
  Map<String, dynamic> _decodePayload(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  /// Reconstructs a [SaleRequest] from the stored payload map.
  SaleRequest _buildRequest(Map<String, dynamic> entry) => SaleRequest(
        items: (entry['items'] as List<dynamic>? ?? []).map((raw) {
          final i = Map<String, dynamic>.from(raw as Map);
          return SaleRequestItem(
            productId: (i['product_id'] as num).toInt(),
            quantity: (i['quantity'] as num).toDouble(),
            unitPrice: (i['unit_price'] as num).toDouble(),
          );
        }).toList(),
        payments: (entry['payments'] as List<dynamic>? ?? []).map((raw) {
          final p = Map<String, dynamic>.from(raw as Map);
          return SaleRequestPayment(
            amount: (p['amount'] as num).toDouble(),
            paymentMethod: p['payment_method'] as String,
          );
        }).toList(),
        discount: (entry['discount'] as num? ?? 0).toDouble(),
        customerDocId: entry['customerDocId'] as String?,
        customerName: entry['customerName'] as String?,
        returnDate: entry['returnDate'] is String
            ? DateTime.tryParse(entry['returnDate'] as String)
            : null,
      );
}
