import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../services/offline_sale_queue.dart';

/// Shows all pending (unsynced) sale entries stored in the local SQLite queue.
///
/// Each entry that failed with a business-logic error (e.g. insufficient stock)
/// is highlighted in red with the error message and a discard option so the
/// shopkeeper can clear it after review.
class PendingSalesScreen extends StatefulWidget {
  const PendingSalesScreen({super.key});

  @override
  State<PendingSalesScreen> createState() => _PendingSalesScreenState();
}

class _PendingSalesScreenState extends State<PendingSalesScreen> {
  List<Map<String, dynamic>>? _entries;
  Timer? _timer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    // Refresh the list every 5 seconds so the UI reflects sync progress.
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final entries = await OfflineSaleQueue.instance.pending();
    if (mounted) setState(() => _entries = entries);
  }

  Future<void> _retryAll() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await OfflineSaleQueue.instance.sync(retryFailed: true);
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('পুরোনো বিক্রি যাচাই'),
        content: const Text('আগের চালানে বিক্রিটি নেই এবং পণ্য ও টাকার হিসাব ঠিক আছে কি না মিলিয়েছেন? নিশ্চিত হলে sync করুন।'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('যাচাই করেছি')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await OfflineSaleQueue.instance.retryReviewed(id);
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discard(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('এন্ট্রি মুছবেন?'),
        content: const Text(
          'এই pending বিক্রিটি স্থায়ীভাবে মুছে ফেলা হবে। '
          'স্টক বা ইনভয়েসে কোনো পরিবর্তন হবে না।',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('মুছুন'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await OfflineSaleQueue.instance.discard(id);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    final failedCount =
        entries?.where((e) => e['error'] != null).length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pending বিক্রি'),
        actions: [
          if (entries != null && entries.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'রিফ্রেশ',
              onPressed: _busy ? null : _refresh,
            ),
        ],
      ),
      body: entries == null
          ? const Center(child: CircularProgressIndicator())
          : entries.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_outline,
                            size: 64, color: Colors.green),
                        SizedBox(height: 16),
                        Text(
                          'কোনো pending বিক্রি নেই',
                          style: TextStyle(fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                  children: [
                    // ── Info banner ──────────────────────────────────────────
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Theme.of(context).colorScheme.surfaceContainerHigh
                            : failedCount > 0 ? Colors.red.shade50 : Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: failedCount > 0
                              ? Colors.red.shade200
                              : Colors.amber.shade200,
                        ),
                      ),
                      child: Text(
                        failedCount > 0
                            ? '$failedCount টি এন্ট্রি সম্পন্ন হয়নি (লাল রঙে দেখানো হয়েছে)। '
                                'কারণ দেখে Discard করুন অথবা Retry করুন।'
                            : 'সংযোগ ফিরলে অ্যাপ খোলা অবস্থায় pending বিক্রি যাচাই করে জমা হবে। '
                                'স্টক না থাকলে রেকর্ডটি এখানে থাকবে।',
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Theme.of(context).colorScheme.onSurface
                              : failedCount > 0 ? Colors.red.shade800 : Colors.amber.shade900,
                        ),
                      ),
                    ),

                    // ── Entry cards ──────────────────────────────────────────
                    for (final entry in entries)
                      _PendingEntryCard(
                        entry: entry,
                        onReview: () => _review(entry['id']?.toString() ?? ''),
                        onDiscard: () =>
                            _discard(entry['id']?.toString() ?? ''),
                      ),
                  ],
                ),

      // ── Retry FAB ───────────────────────────────────────────────────────────
      floatingActionButton: entries != null && entries.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : _retryAll,
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.sync),
              label: const Text('আবার sync করুন'),
            )
          : null,
    );
  }
}

// ── Entry card ───────────────────────────────────────────────────────────────

class _PendingEntryCard extends StatelessWidget {
  const _PendingEntryCard({
    required this.entry,
    required this.onDiscard,
    required this.onReview,
  });

  final Map<String, dynamic> entry;
  final VoidCallback onDiscard;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final id = entry['id']?.toString() ?? '—';
    final error = entry['error']?.toString();
    final retryCount = entry['retryCount'] as int? ?? 0;
    final hasFailed = error != null;

    // Parse and format the creation timestamp.
    String dateLabel = '—';
    final createdAtRaw = entry['createdAt']?.toString();
    if (createdAtRaw != null) {
      try {
        final dt = DateTime.parse(createdAtRaw).toLocal();
        dateLabel = DateFormat('dd MMM yyyy, HH:mm').format(dt);
      } catch (_) {}
    }

    // Count items.
    final items = entry['items'];
    final itemCount =
        items is List ? items.length : 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: hasFailed && Theme.of(context).brightness == Brightness.light ? Colors.red.shade50 : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header row ──────────────────────────────────────────────────
            Row(
              children: [
                Icon(
                  hasFailed
                      ? Icons.error_outline
                      : Icons.pending_actions_outlined,
                  color: hasFailed ? Colors.red : Colors.orange,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hasFailed ? 'সম্পন্ন হয়নি' : 'Sync বাকি',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: hasFailed ? Colors.red.shade700 : Colors.orange.shade800,
                    ),
                  ),
                ),
                if (hasFailed)
                  TextButton.icon(
                    onPressed: onDiscard,
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Discard'),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
              ],
            ),
            const Divider(height: 14),

            if (entry['status'] == 'review')
              TextButton(onPressed: onReview, child: const Text('যাচাই করে sync করুন')),
            // ── Details ─────────────────────────────────────────────────────
            _DetailRow(label: 'সময়', value: dateLabel),
            _DetailRow(
              label: 'পণ্য',
              value: '$itemCount টি আইটেম',
            ),
            if (retryCount > 0)
              _DetailRow(
                label: 'চেষ্টা',
                value: '$retryCount বার',
              ),
            _DetailRow(
              label: 'ID',
              value: id.length > 16 ? '…${id.substring(id.length - 12)}' : id,
            ),

            // ── Error message ────────────────────────────────────────────────
            if (hasFailed) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Theme.of(context).colorScheme.errorContainer : Colors.red.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  error,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.onErrorContainer : Colors.red.shade900,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      );
}
