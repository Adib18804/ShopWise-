import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/network/api_exception.dart';
import '../models/batch_model.dart';

/// Batch (stock) service backed by Cloud Firestore.
///
/// Batches live at `shops/{ownerUid}/batches/{id}` with a `product_id` field
/// that stores the product's Firestore document id. To keep the existing
/// [BatchModel.fromJson]-based provider and screens untouched, [getBatches]
/// and [getFefoRecommendations] return legacy-shaped maps (snake_case keys,
/// ISO date strings, stable int ids) rather than typed model objects.
class BatchService {
  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw ApiException(message: 'প্রথমে লগইন করুন');
    }
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _productsRef =>
      _firestore.collection('shops').doc(_uid).collection('products');

  CollectionReference<Map<String, dynamic>> get _batchesRef =>
      _firestore.collection('shops').doc(_uid).collection('batches');

  CollectionReference<Map<String, dynamic>> get _stockTransactionsRef =>
      _firestore.collection('shops').doc(_uid).collection('stock_transactions');

  // ---------------------------------------------------------------------------
  // Public API (contract unchanged from the old Dio version)
  // ---------------------------------------------------------------------------

  /// Returns `{'product': {'current_stock': <double>}, 'batches': [<legacy map>, ...]}`.
  Future<Map<String, dynamic>> getBatches(
    int productId, {
    bool includeDepleted = false,
  }) async {
    try {
      final productDocId = await _resolveProductDocId(productId);

      final batchSnap =
          await _batchesRef.where('product_id', isEqualTo: productDocId).get();

      var batches =
          batchSnap.docs.map((d) => _batchToLegacyMap(d, productId)).toList();

      if (!includeDepleted) {
        batches = batches
            .where((b) => ((b['quantity'] as num?)?.toDouble() ?? 0) > 0)
            .toList();
      }

      final productDoc = await _productsRef.doc(productDocId).get();
      final currentStock =
          (productDoc.data()?['total_stock'] as num?)?.toDouble() ?? 0;

      return {
        'product': {'current_stock': currentStock},
        'batches': batches,
      };
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _mapError(error);
    }
  }

  /// Adds a batch and increments the product's denormalised `total_stock` so
  /// the product list and Smart Assistant insights stay in sync.
  Future<BatchModel> addBatch({
    required int productId,
    required DateTime purchaseDate,
    required double quantity,
    required double purchasePrice,
    String? batchNumber,
    DateTime? expiryDate,
  }) async {
    try {
      final productDocId = await _resolveProductDocId(productId);
      final now = DateTime.now().toUtc();

      final batchData = <String, dynamic>{
        'product_id': productDocId,
        if (batchNumber != null && batchNumber.trim().isNotEmpty)
          'batch_number': batchNumber.trim(),
        'purchase_date': Timestamp.fromDate(
          DateTime(purchaseDate.year, purchaseDate.month, purchaseDate.day),
        ),
        'expiry_date': expiryDate == null
            ? null
            : Timestamp.fromDate(
                DateTime(expiryDate.year, expiryDate.month, expiryDate.day),
              ),
        'quantity': quantity,
        'purchase_price': purchasePrice,
        'is_active': true,
        'created_at': Timestamp.fromDate(now),
        'updated_at': Timestamp.fromDate(now),
      };

      // Use a batch write so both the new batch doc and the total_stock
      // increment happen atomically.
      final productRef = _productsRef.doc(productDocId);
      final batchRef = _batchesRef.doc();
      final historyRef = _stockTransactionsRef.doc();
      await _firestore.runTransaction((tx) async {
        final productSnap = await tx.get(productRef);
        if (!productSnap.exists)
          throw ApiException(message: 'পণ্য পাওয়া যায়নি');
        final currentStock =
            (productSnap.data()?['total_stock'] as num?)?.toDouble() ?? 0;
        tx.set(batchRef, batchData);
        tx.update(productRef, {
          'total_stock': currentStock + quantity,
          'updated_at': Timestamp.fromDate(now),
        });
        tx.set(historyRef, {
          'product_id': productDocId,
          'batch_id': batchRef.id,
          'batch_number': batchNumber?.trim(),
          'transaction_type': 'PURCHASE',
          'quantity': quantity,
          'notes': 'নতুন স্টক যোগ',
          'created_at': Timestamp.fromDate(now),
        });
      });

      // The provider calls load() after this, so a minimal model is fine.
      return BatchModel(
        id: 0,
        productId: productId,
        batchNumber: batchNumber,
        purchaseDate: purchaseDate,
        expiryDate: expiryDate,
        quantity: quantity,
        purchasePrice: purchasePrice,
        createdAt: now,
        updatedAt: now,
      );
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _mapError(error);
    }
  }

  Future<BatchModel> getBatch(int batchId) async {
    try {
      final uid = _uid;
      final docId = await _resolveBatchDocId(batchId);
      final doc = await _batchesRef.doc(docId).get();
      if (!doc.exists) throw ApiException(message: 'ব্যাচ পাওয়া যায়নি');
      return BatchModel.fromFirestore(doc, shopId: uid);
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _mapError(error);
    }
  }

  /// Applies a map of legacy-keyed changes (e.g. `{'quantity': 5.0}`) to a batch.
  Future<BatchModel> updateBatch(
    int batchId,
    Map<String, dynamic> changes,
  ) async {
    try {
      final uid = _uid;
      final docId = await _resolveBatchDocId(batchId);
      final now = DateTime.now().toUtc();
      final data = <String, dynamic>{'updated_at': Timestamp.fromDate(now)};

      for (final entry in changes.entries) {
        switch (entry.key) {
          case 'quantity':
            data['quantity'] = (entry.value as num).toDouble();
            break;
          case 'purchase_price':
            data['purchase_price'] = (entry.value as num).toDouble();
            break;
          case 'batch_number':
            data['batch_number'] = entry.value?.toString();
            break;
          case 'purchase_date':
            if (entry.value != null) {
              data['purchase_date'] =
                  Timestamp.fromDate(DateTime.parse(entry.value.toString()));
            }
            break;
          case 'expiry_date':
            data['expiry_date'] = entry.value == null
                ? null
                : Timestamp.fromDate(
                    DateTime.parse(entry.value.toString()),
                  );
            break;
          case 'is_active':
            data['is_active'] = entry.value == true || entry.value == 1;
            break;
        }
      }

      final batchRef = _batchesRef.doc(docId);
      await _firestore.runTransaction((tx) async {
        final batchSnap = await tx.get(batchRef);
        if (!batchSnap.exists)
          throw ApiException(message: 'ব্যাচ পাওয়া যায়নি');
        final batchData = batchSnap.data()!;
        final productId = batchData['product_id'] as String?;
        if (productId == null || productId.isEmpty) {
          throw ApiException(message: 'ব্যাচের পণ্য খুঁজে পাওয়া যায়নি');
        }
        final productRef = _productsRef.doc(productId);
        final productSnap = await tx.get(productRef);
        if (!productSnap.exists)
          throw ApiException(message: 'পণ্য পাওয়া যায়নি');

        final oldQuantity = (batchData['quantity'] as num?)?.toDouble() ?? 0;
        final newQuantity =
            (data['quantity'] as num?)?.toDouble() ?? oldQuantity;
        final oldActive = batchData['is_active'] as bool? ?? true;
        final newActive = data['is_active'] as bool? ?? oldActive;
        final oldContribution = oldActive ? oldQuantity : 0.0;
        final newContribution = newActive ? newQuantity : 0.0;
        final delta = newContribution - oldContribution;

        tx.update(batchRef, data);
        if (delta.abs() > 0.000001) {
          final currentStock =
              (productSnap.data()?['total_stock'] as num?)?.toDouble() ?? 0;
          tx.update(productRef, {
            'total_stock':
                (currentStock + delta).clamp(0.0, double.infinity).toDouble(),
            'updated_at': Timestamp.fromDate(now),
          });
          tx.set(_stockTransactionsRef.doc(), {
            'product_id': productId,
            'batch_id': docId,
            'batch_number': data['batch_number'] ?? batchData['batch_number'],
            'transaction_type': delta > 0 ? 'ADJUSTMENT_IN' : 'ADJUSTMENT_OUT',
            'quantity': delta.abs(),
            'notes':
                newActive ? 'ব্যাচের পরিমাণ সমন্বয়' : 'ব্যাচ বন্ধ করা হয়েছে',
            'created_at': Timestamp.fromDate(now),
          });
        }
      });
      final doc = await batchRef.get();
      return BatchModel.fromFirestore(doc, shopId: uid);
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _mapError(error);
    }
  }

  Future<void> deactivateBatch(int batchId) async {
    try {
      await updateBatch(batchId, {'is_active': false});
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _mapError(error);
    }
  }

  /// Stock changes, newest first.
  Future<Map<String, dynamic>> getStockHistory(int productId) async {
    try {
      final productDocId = await _resolveProductDocId(productId);
      final snap = await _stockTransactionsRef
          .where('product_id', isEqualTo: productDocId)
          .get();
      final docs = snap.docs.toList()
        ..sort((a, b) {
          final aDate = _tsToDate(a.data()['created_at']) ?? DateTime(1970);
          final bDate = _tsToDate(b.data()['created_at']) ?? DateTime(1970);
          return bDate.compareTo(aDate);
        });
      return {
        'transactions': docs.map((doc) {
          final data = doc.data();
          final createdAt = _tsToDate(data['created_at']);
          return {
            ...data,
            'created_at': createdAt?.toIso8601String(),
          };
        }).toList(),
      };
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _mapError(error);
    }
  }

  /// FEFO recommendation: active batches with remaining stock, sorted
  /// earliest-expiry first, no-expiry batches last.
  Future<Map<String, dynamic>> getFefoRecommendations(int productId) async {
    try {
      final productDocId = await _resolveProductDocId(productId);
      final snap =
          await _batchesRef.where('product_id', isEqualTo: productDocId).get();

      // Filter: active && quantity > 0
      final docs = snap.docs.where((d) {
        final data = d.data();
        final active = data['is_active'] as bool? ?? true;
        final qty = (data['quantity'] as num?)?.toDouble() ?? 0;
        return active && qty > 0;
      }).toList();

      // Sort FEFO: earliest expiry first, null expiry last.
      docs.sort((a, b) {
        final ae = _tsToDate(a.data()['expiry_date']);
        final be = _tsToDate(b.data()['expiry_date']);
        if (ae == null && be == null) return 0;
        if (ae == null) return 1;
        if (be == null) return -1;
        return ae.compareTo(be);
      });

      final batches = <Map<String, dynamic>>[];
      for (var i = 0; i < docs.length; i++) {
        final data = docs[i].data();
        final expiry = _tsToDate(data['expiry_date']);
        final days = expiry == null ? 0 : _daysUntilExpiry(expiry);
        batches.add({
          'batch_id': _stableId(docs[i].id),
          'batch_number': data['batch_number'],
          'expiry_date': expiry == null ? '' : _dateOnly(expiry),
          'quantity': (data['quantity'] as num?)?.toDouble() ?? 0,
          'days_until_expiry': days,
          'priority': i + 1,
        });
      }
      return {'batches': batches};
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _mapError(error);
    }
  }

  // ---------------------------------------------------------------------------
  // Private helpers
  // ---------------------------------------------------------------------------

  Future<String> _resolveProductDocId(int productId) async {
    final snap = await _productsRef.get();
    for (final doc in snap.docs) {
      if (_stableId(doc.id) == productId) return doc.id;
    }
    throw ApiException(message: 'পণ্য পাওয়া যায়নি');
  }

  Future<String> _resolveBatchDocId(int batchId) async {
    final snap = await _batchesRef.get();
    for (final doc in snap.docs) {
      if (_stableId(doc.id) == batchId) return doc.id;
    }
    throw ApiException(message: 'ব্যাচ পাওয়া যায়নি');
  }

  /// Converts a Firestore document to the snake_case map shape that
  /// [BatchModel.fromJson] and the legacy provider expect.
  Map<String, dynamic> _batchToLegacyMap(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    int productId,
  ) {
    final data = doc.data();
    final purchase = _tsToDate(data['purchase_date']);
    final expiry = _tsToDate(data['expiry_date']);
    final createdAt = _tsToDate(data['created_at']) ?? DateTime.now();
    final updatedAt = _tsToDate(data['updated_at']) ?? DateTime.now();
    return {
      'id': _stableId(doc.id),
      'product_id': productId,
      'batch_number': data['batch_number'],
      'purchase_date': _dateOnly(purchase),
      'expiry_date': expiry == null ? null : _dateOnly(expiry),
      'quantity': (data['quantity'] as num?)?.toDouble() ?? 0,
      'purchase_price': (data['purchase_price'] as num?)?.toDouble() ?? 0,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'is_active': data['is_active'] ?? true,
    };
  }

  /// Converts a Firestore [Timestamp], [DateTime], or ISO [String] to a
  /// [DateTime]. Returns `null` if the value is absent.
  DateTime? _tsToDate(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  String _dateOnly(DateTime? date) {
    if (date == null) return '';
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  int _daysUntilExpiry(DateTime expiry) {
    final today = DateTime.now();
    return DateTime.utc(expiry.year, expiry.month, expiry.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
  }

  /// Deterministic FNV-1a hash — matches the mapping used by every other
  /// Firestore-backed service so the same doc id always maps to the same int.
  static int _stableId(String value) {
    var hash = 0x811c9dc5;
    for (final byte in value.codeUnits) {
      hash = ((hash ^ byte) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  ApiException _mapError(Object error) {
    if (error is FirebaseException) {
      return ApiException(
        message: error.message ?? 'স্টক তথ্য লোড করা যায়নি',
      );
    }
    return ApiException(message: 'স্টক তথ্য লোড করা যায়নি');
  }
}
