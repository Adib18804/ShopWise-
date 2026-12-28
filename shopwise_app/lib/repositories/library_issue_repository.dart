import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/network/api_exception.dart';
import '../models/product_model.dart';
import '../models/sale_request.dart';
import '../services/notification_service.dart';

/// Tracks book loans separately from retail sales and physical stock batches.
class LibraryIssueRepository {
  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw ApiException(message: 'প্রথমে লগইন করুন');
    }
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _issues =>
      _firestore.collection('shops').doc(_uid).collection('library_issues');

  Future<void> issueBooks({
    required String memberId,
    required String memberName,
    required List<SaleRequestItem> items,
    required DateTime dueDate,
  }) async {
    try {
      final uid = _uid;
      final shop = _firestore.collection('shops').doc(uid);
      final products = await shop.collection('products').get();
      final productById = <int, ProductModel>{};
      for (final doc in products.docs) {
        final product = ProductModel.fromFirestore(doc, shopId: uid);
        productById[product.id] = product;
      }
      final productRefs = <String, DocumentReference<Map<String, dynamic>>>{};
      final issueRefs = <DocumentReference<Map<String, dynamic>>>[];
      for (final item in items) {
        final product = productById[item.productId];
        if (product == null || product.docId == null) {
          throw ApiException(message: 'বইটি পাওয়া যায়নি');
        }
        productRefs[product.docId!] =
            shop.collection('products').doc(product.docId);
        issueRefs.add(_issues.doc());
      }

      final memberRef = shop.collection('customers').doc(memberId);
      final now = DateTime.now();
      await _firestore.runTransaction((tx) async {
        final memberSnap = await tx.get(memberRef);
        if (!memberSnap.exists)
          throw ApiException(message: 'সদস্য পাওয়া যায়নি');
        final productSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        for (final entry in productRefs.entries) {
          productSnaps[entry.key] = await tx.get(entry.value);
        }

        for (var index = 0; index < items.length; index++) {
          final item = items[index];
          final product = productById[item.productId]!;
          final data = productSnaps[product.docId!]?.data();
          if (data == null) throw ApiException(message: 'বইটি পাওয়া যায়নি');
          final stock = (data['total_stock'] as num?)?.toDouble() ?? 0;
          final issued = (data['issued_stock'] as num?)?.toDouble() ?? 0;
          if (item.quantity <= 0 || stock - issued + 0.000001 < item.quantity) {
            throw ApiException(
                message: '${product.name} বইয়ের পর্যাপ্ত কপি নেই');
          }
        }

        for (var index = 0; index < items.length; index++) {
          final item = items[index];
          final product = productById[item.productId]!;
          final docId = product.docId!;
          final data = productSnaps[docId]!.data()!;
          final issued = (data['issued_stock'] as num?)?.toDouble() ?? 0;
          tx.update(productRefs[docId]!, {
            'issued_stock': issued + item.quantity,
            'updated_at': Timestamp.fromDate(now),
          });
          tx.set(issueRefs[index], {
            'product_id': docId,
            'product_name': product.name,
            'member_id': memberId,
            'member_name': memberName,
            'quantity': item.quantity,
            'issued_at': Timestamp.fromDate(now),
            'due_date': Timestamp.fromDate(dueDate),
            'status': 'issued',
          });
          tx.set(shop.collection('stock_transactions').doc(), {
            'product_id': docId,
            'transaction_type': 'ISSUE',
            'quantity': item.quantity,
            'notes': 'সদস্য $memberName-কে বই ইস্যু',
            'created_at': Timestamp.fromDate(now),
          });
        }
      });

      for (var index = 0; index < items.length; index++) {
        final product = productById[items[index].productId]!;
        try {
          await NotificationService.instance.scheduleLibraryReturnReminder(
            issueId: issueRefs[index].id,
            memberName: memberName,
            bookName: product.name,
            dueDate: dueDate,
          );
        } catch (_) {
          // Reminder failure must not make a committed issue look failed.
        }
      }
    } on ApiException {
      rethrow;
    } catch (error) {
      if (error is FirebaseException) {
        throw ApiException(message: error.message ?? 'বই ইস্যু করা যায়নি');
      }
      throw ApiException(message: 'বই ইস্যু করা যায়নি');
    }
  }

  Future<void> returnBook(String issueId) async {
    try {
      final issueRef = _issues.doc(issueId);
      await _firestore.runTransaction((tx) async {
        final issueSnap = await tx.get(issueRef);
        final issue = issueSnap.data();
        if (issue == null)
          throw ApiException(message: 'ইস্যু তথ্য পাওয়া যায়নি');
        if (issue['status'] != 'issued') {
          throw ApiException(message: 'বইটি আগেই ফেরত নেওয়া হয়েছে');
        }
        final productId = issue['product_id'] as String?;
        if (productId == null || productId.isEmpty) {
          throw ApiException(message: 'বইয়ের তথ্য পাওয়া যায়নি');
        }
        final productRef = _firestore
            .collection('shops')
            .doc(_uid)
            .collection('products')
            .doc(productId);
        final productSnap = await tx.get(productRef);
        if (!productSnap.exists)
          throw ApiException(message: 'বইটি পাওয়া যায়নি');
        final quantity = (issue['quantity'] as num?)?.toDouble() ?? 0;
        final issued =
            (productSnap.data()?['issued_stock'] as num?)?.toDouble() ?? 0;
        final now = Timestamp.now();
        tx.update(productRef, {
          'issued_stock':
              (issued - quantity).clamp(0.0, double.infinity).toDouble(),
          'updated_at': now,
        });
        tx.update(issueRef, {'status': 'returned', 'returned_at': now});
        tx.set(
            _firestore
                .collection('shops')
                .doc(_uid)
                .collection('stock_transactions')
                .doc(),
            {
              'product_id': productId,
              'transaction_type': 'RETURN',
              'quantity': quantity,
              'notes': 'সদস্যের কাছ থেকে বই ফেরত নেওয়া হয়েছে',
              'created_at': now,
            });
      });
      await NotificationService.instance.cancelLibraryReturnReminder(issueId);
    } on ApiException {
      rethrow;
    } catch (error) {
      if (error is FirebaseException) {
        throw ApiException(message: error.message ?? 'বই ফেরত নেওয়া যায়নি');
      }
      throw ApiException(message: 'বই ফেরত নেওয়া যায়নি');
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> issueStream() =>
      _issues.orderBy('issued_at', descending: true).snapshots();

  /// Recreates local reminders for existing loans after sign-in/reinstall.
  Future<void> syncScheduledReminders() async {
    final snapshot = await _issues.where('status', isEqualTo: 'issued').get();
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final dueValue = data['due_date'];
      if (dueValue is! Timestamp) continue;
      await NotificationService.instance.scheduleLibraryReturnReminder(
        issueId: doc.id,
        memberName: data['member_name']?.toString() ?? 'সদস্য',
        bookName: data['product_name']?.toString() ?? 'বই',
        dueDate: dueValue.toDate(),
      );
    }
  }
}
