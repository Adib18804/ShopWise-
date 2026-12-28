import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/shopwise_palette.dart';
import '../../../repositories/library_issue_repository.dart';

class LibraryIssueHistoryScreen extends StatelessWidget {
  const LibraryIssueHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = LibraryIssueRepository();
    return Scaffold(
      appBar: AppBar(
        title: const Text('বই ইস্যু ও ফেরত'),
        backgroundColor: context.shopColors.primary,
        foregroundColor: context.shopColors.textOnPrimary,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: repository.issueStream(),
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return const Center(child: Text('ইস্যু তালিকা লোড করা যায়নি'));
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          final issues = snapshot.data!.docs;
          if (issues.isEmpty)
            return const Center(child: Text('এখনও কোনো বই ইস্যু করা হয়নি'));
          final today = DateTime.now();
          final tomorrow = DateTime(today.year, today.month, today.day)
              .add(const Duration(days: 1));
          final overdueCount = issues.where((doc) {
            final data = doc.data();
            final due = (data['due_date'] as Timestamp?)?.toDate();
            return data['status'] == 'issued' &&
                due != null &&
                DateTime(due.year, due.month, due.day).isBefore(
                  DateTime(today.year, today.month, today.day),
                );
          }).length;
          final dueTomorrowCount = issues.where((doc) {
            final data = doc.data();
            final due = (data['due_date'] as Timestamp?)?.toDate();
            return data['status'] == 'issued' &&
                due != null &&
                DateTime(due.year, due.month, due.day) == tomorrow;
          }).length;
          final dueTodayCount = issues.where((doc) {
            final data = doc.data();
            final due = (data['due_date'] as Timestamp?)?.toDate();
            return data['status'] == 'issued' &&
                due != null &&
                DateTime(due.year, due.month, due.day) ==
                    DateTime(today.year, today.month, today.day);
          }).length;
          return ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: issues.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Card(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      'ফেরতের অনুস্মারক: আগামীকাল $dueTomorrowCountটি, '
                      'আজ ফেরত দিতে হবে $dueTodayCountটি, '
                      'সময় পেরিয়েছে $overdueCountটি বই।',
                    ),
                  ),
                );
              }
              index -= 1;
              final doc = issues[index];
              final data = doc.data();
              final issued = data['status'] == 'issued';
              final dueDate = (data['due_date'] as Timestamp?)?.toDate();
              final overdue =
                  issued && dueDate != null && dueDate.isBefore(DateTime.now());
              return Card(
                child: ListTile(
                  leading: Icon(issued ? Icons.menu_book : Icons.check_circle,
                      color: issued
                          ? (overdue ? Colors.red : context.shopColors.primary)
                          : Colors.green),
                  title: Text(data['product_name']?.toString() ?? 'বই'),
                  subtitle: Text([
                    'সদস্য: ${data['member_name'] ?? '—'}',
                    'কপি: ${data['quantity'] ?? 0}',
                    if (dueDate != null) 'ফেরতের তারিখ: ${_date(dueDate)}',
                    overdue
                        ? 'ফেরতের সময় পেরিয়েছে'
                        : (issued ? 'ইস্যু করা আছে' : 'ফেরত নেওয়া হয়েছে'),
                  ].join(' • ')),
                  isThreeLine: true,
                  trailing: issued
                      ? TextButton(
                          onPressed: () => _return(context, repository, doc.id),
                          child: const Text('ফেরত নিন'))
                      : const Icon(Icons.done),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _return(BuildContext context, LibraryIssueRepository repository,
      String id) async {
    try {
      await repository.returnBook(id);
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('বই ফেরত নেওয়া হয়েছে')));
    } catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
}
