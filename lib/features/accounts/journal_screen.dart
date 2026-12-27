import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_pagination/firebase_pagination.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:maintenance/features/accounts/accounting_models.dart';
import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة قيود اليومية — عرض كل القيود (يدوية وتلقائية) مع إنشاء قيود يدوية جديدة.
class JournalScreen extends StatefulWidget {
  final String groupId;

  const JournalScreen({super.key, required this.groupId});

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  String _filterSource = 'all'; // all / manual / auto / maintenance / opening

  /// استعلام القيود مع دعم الصفحات.
  ///
  /// [تحسين تكلفة Firestore] كان الاستريم يقرأ كل القيود دفعة واحدة
  /// ويُفلتر المصدر محلياً. الآن: الفلترة تتم في السيرفر والعرض على
  /// صفحات (15 قيداً) مع تمرير لا نهائي وتحديث حي — نفس النتائج
  /// تماماً مع قراءة المُعرض فقط.
  Query<Map<String, dynamic>> get _journalQuery {
    var query = AccountingService.entriesRef(widget.groupId).orderBy(
      'createdAt',
      descending: true,
    );
    if (_filterSource != 'all') {
      query = query.where('source', isEqualTo: _filterSource);
    }
    return query;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFF059669),
          title:  Text(tr('قيود اليومية')),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            IconButton(
              tooltip: tr('ترحيل الفواتير القديمة'),
              icon: const Icon(Icons.history_rounded),
              onPressed: _backfillOldInvoices,
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final added = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    JournalEntryEditorScreen(groupId: widget.groupId),
              ),
            );
            if (added == true && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                 SnackBar(
                  content: Text(tr('تم حفظ القيد بنجاح.')),
                  backgroundColor: Color(0xFF10B981),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          },
          backgroundColor: const Color(0xFF059669),
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_rounded),
          label:  Text(tr('قيد جديد')),
        ),
        body: Column(
          children: [
            _buildFilterChips(),
            Expanded(
              // [تحسين تكلفة Firestore] قائمة القيود على صفحات (15 قيداً)
              // بدلاً من استريم يقرأ كل القيود دفعة واحدة.
              child: FirestorePagination(
                key: ValueKey('journal-$_filterSource'),
                query: _journalQuery,
                limit: 15,
                viewType: ViewType.list,
                isLive: true,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                initialLoader: const Center(
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                bottomLoader: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                ),
                onEmpty: _buildEmpty(
                  tr('لا توجد قيود بعد'),
                  Icons.receipt_long_rounded,
                ),
                itemBuilder: (context, docs, index) =>
                    _buildEntryCard(
                  JournalEntryModel.fromFirestore(docs[index]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _backfillOldInvoices() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title:  Text(tr('ترحيل الفواتير القديمة')),
        content:  Text(
          tr('سيتم إنشاء قيود تلقائية لكل فواتير البيع والشراء والمرتجعات المحفوظة قبل تفعيل النظام المحاسبي والتي ليس لها قيد بعد. الفواتير التي لها قيد بالفعل لن تتأثر.\n\nهل تريد المتابعة؟'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child:  Text(tr('إلغاء')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.history_rounded, size: 18),
            label:  Text(tr('ترحيل')),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF059669)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>  PopScope(
        canPop: false,
        child: Dialog(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(strokeWidth: 3.5),
                SizedBox(height: 16),
                Text(tr('جارٍ فحص وترحيل الفواتير...'),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                SizedBox(height: 8),
                Text(tr('يرجى الانتظار وعدم إغلاق الشاشة'),
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final count =
          await AccountingService.backfillInvoiceEntries(widget.groupId);
      if (!mounted) return;
      Navigator.pop(context); // إغلاق نافذة الانتظار
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(count > 0
              ? '${tr('تم ترحيل')} $count فاتورة إلى قيود اليومية.'
              : tr('لا توجد فواتير قديمة بحاجة إلى ترحيل.')),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context); // إغلاق نافذة الانتظار
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${tr('حدث خطأ أثناء الترحيل:')} $e'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _buildEmpty(String message, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(message,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 15)),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    final filters = <String, String>{
      'all': 'الكل',
      EntrySource.auto: 'تلقائية (فواتير)',
      EntrySource.maintenance: 'صيانة',
      EntrySource.manual: 'يدوية',
      EntrySource.opening: 'افتتاحية',
    };
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: filters.entries.map((entry) {
            final selected = _filterSource == entry.key;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(entry.value),
                selected: selected,
                selectedColor: const Color(0xFF059669),
                labelStyle: TextStyle(
                  color: selected ? Colors.white : const Color(0xFF334155),
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                ),
                onSelected: (_) => setState(() => _filterSource = entry.key),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildEntryCard(JournalEntryModel entry) {
    final sourceColor = entry.source == EntrySource.auto
        ? const Color(0xFF2563EB)
        : entry.source == EntrySource.maintenance
            ? const Color(0xFFEA580C)
            : entry.source == EntrySource.manual
                ? const Color(0xFF7C3AED)
                : const Color(0xFF64748B);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showEntryDetails(entry),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: sourceColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        EntrySource.label(entry.source),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: sourceColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (entry.entryNumber > 0)
                      Text(
                        '${tr('قيد #')} ${entry.entryNumber}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF172033),
                        ),
                      ),
                    if (entry.reference.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          entry.reference,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11.5, color: Color(0xFF64748B)),
                        ),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      DateFormat('yyyy/MM/dd').format(entry.date),
                      style: const TextStyle(
                          fontSize: 11.5, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  tr(entry.description),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF172033),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _buildAmountChip(
                          tr('مدين'), entry.totalDebit, const Color(0xFF059669)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildAmountChip(
                          tr('دائن'), entry.totalCredit, const Color(0xFFDC2626)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAmountChip(String label, double value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(fontSize: 11, color: color)),
          Text(
            NumberFormat('#,##0.00', 'en_US').format(value),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  void _showEntryDetails(JournalEntryModel entry) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        minChildSize: 0.3,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.entryNumber > 0
                          ? '${tr('قيد #')} ${entry.entryNumber}'
                          : 'قيد تلقائي — ${entry.reference}',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (!entry.isAutoEntry)
                    IconButton(
                      tooltip: tr('حذف القيد'),
                      onPressed: () => _deleteEntry(entry, sheetContext),
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: Color(0xFFDC2626)),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${DateFormat('yyyy/MM/dd — HH:mm').format(entry.date)}'
                '${entry.createdByName.isNotEmpty ? ' — بواسطة: ${entry.createdByName}' : ''}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 8),
              Text(
                tr(entry.description),
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              _buildLinesTable(entry),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLinesTable(JournalEntryModel entry) {
    final format = NumberFormat('#,##0.00', 'en_US');
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE2E8F0)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFF1F5F9),
              borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child:  Row(
              children: [
                Expanded(
                    flex: 3,
                    child: Text(tr('الحساب'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5))),
                Expanded(
                    flex: 2,
                    child: Text(tr('مدين'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5))),
                Expanded(
                    flex: 2,
                    child: Text(tr('دائن'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5))),
              ],
            ),
          ),
          ...entry.lines.asMap().entries.map(
                (lineEntry) => Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
                  decoration: const BoxDecoration(
                    border: Border(
                        top: BorderSide(color: Color(0xFFF1F5F9))),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          '${lineEntry.value.code} — ${lineEntry.value.name}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          lineEntry.value.debit > 0
                              ? format.format(lineEntry.value.debit)
                              : '—',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF059669)),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          lineEntry.value.credit > 0
                              ? format.format(lineEntry.value.credit)
                              : '—',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFDC2626)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius:
                  BorderRadius.vertical(bottom: Radius.circular(14)),
            ),
            child: Row(
              children: [
                 Expanded(
                    flex: 3,
                    child: Text(tr('الإجمالي'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12.5))),
                Expanded(
                  flex: 2,
                  child: Text(
                    format.format(entry.totalDebit),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF059669)),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    format.format(entry.totalCredit),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFDC2626)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteEntry(
      JournalEntryModel entry, BuildContext sheetContext) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title:  Text(tr('تأكيد حذف القيد')),
        content:  Text(tr('سيتم حذف القيد وكل تأثيره على التقارير. هل أنت متأكد؟')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child:  Text(tr('إلغاء')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label:  Text(tr('حذف')),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AccountingService.deleteManualEntry(widget.groupId, entry.id);
      if (sheetContext.mounted) Navigator.pop(sheetContext);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(
            content: Text(tr('تم حذف القيد.')),
            backgroundColor: Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$e'.replaceFirst('StateError: ', '')),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}

/// ==================== شاشة إنشاء قيد يدوي ====================
class JournalEntryEditorScreen extends StatefulWidget {
  final String groupId;

  const JournalEntryEditorScreen({super.key, required this.groupId});

  @override
  State<JournalEntryEditorScreen> createState() =>
      _JournalEntryEditorScreenState();
}

class _JournalEntryEditorScreenState extends State<JournalEntryEditorScreen> {
  final _descriptionController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  final List<_EditableLine> _lines = [];
  List<AccountModel> _leafAccounts = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
    _lines.addAll([
      _EditableLine(),
      _EditableLine(),
    ]);
  }

  Future<void> _loadAccounts() async {
    try {
      final accounts = await AccountingService.getAllAccounts(widget.groupId);
      if (!mounted) return;
      setState(() {
        _leafAccounts =
            accounts.where((a) => a.isLeaf && a.isActive).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  double get _totalDebit => AccountingService.round2(
      _lines.fold<double>(0, (sum, l) => sum + l.debit));

  double get _totalCredit => AccountingService.round2(
      _lines.fold<double>(0, (sum, l) => sum + l.credit));

  bool get _isBalanced =>
      (_totalDebit - _totalCredit).abs() < 0.009 && _totalDebit > 0;

  int get _filledLinesCount =>
      _lines.where((l) => l.account != null && (l.debit > 0 || l.credit > 0)).length;

  @override
  void dispose() {
    _descriptionController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('ar', 'AE'),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _save() async {
    if (_descriptionController.text.trim().isEmpty) {
      _showError(tr('اكتب وصف القيد (البيان).'));
      return;
    }
    if (_filledLinesCount < 2) {
      _showError(tr('القيد يحتاج سطرين مكتملين على الأقل (حساب + مبلغ).'));
      return;
    }
    if (!_isBalanced) {
      _showError(tr('القيد غير متوازن: المدين لا يساوي الدائن.'));
      return;
    }

    setState(() => _saving = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      await AccountingService.addManualEntry(
        widget.groupId,
        date: _selectedDate,
        description: _descriptionController.text.trim(),
        lines: _lines
            .where((l) => l.account != null && (l.debit > 0 || l.credit > 0))
            .map((l) => JournalLineModel(
                  code: l.account!.code,
                  name: tr(l.account!.name),
                  debit: l.debit,
                  credit: l.credit,
                ))
            .toList(),
        createdByName: user?.displayName ?? user?.email ?? '',
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showError('$e'.replaceFirst('StateError: ', ''));
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final format = NumberFormat('#,##0.00', 'en_US');
    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFF059669),
          title:  Text(tr('قيد يومية جديد')),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: _saving ? null : () => Navigator.pop(context, false),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 10,
                    offset: Offset(0, -3)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                        child: Text(
                            '${tr('مدين:')} ${format.format(_totalDebit)}'
                      ,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: Color(0xFF059669)))),
                    Expanded(
                        child: Text('${tr('دائن:')} ${format.format(_totalCredit)}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: Color(0xFFDC2626)))),
                    Expanded(
                        child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _isBalanced
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _isBalanced ? tr('متوازن') : tr('غير متوازن'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
                      ),
                    )),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _saving || !_isBalanced ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.save_rounded),
                    label: Text(
                        _saving ? tr('جارٍ الحفظ...') : tr('حفظ القيد'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold)),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      disabledBackgroundColor: Colors.grey.shade300,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // التاريخ والبيان
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border:
                          Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        InkWell(
                          onTap: _pickDate,
                          borderRadius: BorderRadius.circular(12),
                          child: InputDecorator(
                            decoration:  InputDecoration(
                              labelText: tr('تاريخ القيد'),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 14),
                            ),
                            child: Text(DateFormat('yyyy/MM/dd — EEEE', 'ar')
                                .format(_selectedDate)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _descriptionController,
                          textAlign: TextAlign.right,
                          maxLines: 2,
                          decoration:  InputDecoration(
                            labelText: tr('البيان / الوصف'),
                            hintText: tr('مثال: سداد إيجار شهر يناير'),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  // السطور
                  ..._lines.asMap().entries.map((entry) {
                    final index = entry.key;
                    return _buildLineCard(index);
                  }),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => setState(() => _lines.add(_EditableLine())),
                    icon: const Icon(Icons.add_rounded),
                    label:  Text(tr('إضافة سطر آخر')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF059669),
                      side: const BorderSide(color: Color(0xFF059669)),
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 100),
                ],
              ),
      ),
    );
  }

  Widget _buildLineCard(int index) {
    final line = _lines[index];
    final account = line.account;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text('${tr('سطر')} ${index + 1}',
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF64748B))),
              const Spacer(),
              if (_lines.length > 2)
                IconButton(
                  tooltip: tr('حذف السطر'),
                  visualDensity: VisualDensity.compact,
                  onPressed: _saving
                      ? null
                      : () => setState(() => _lines.removeAt(index)),
                  icon: const Icon(Icons.close_rounded,
                      size: 18, color: Color(0xFFDC2626)),
                ),
            ],
          ),
          const SizedBox(height: 4),
          InkWell(
            onTap: _saving ? null : () => _pickAccount(index),
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: tr('الحساب'),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                suffixIcon: const Icon(Icons.account_tree_rounded, size: 20),
              ),
              child: Text(
                account == null
                    ? tr('اختر الحساب')
                    : '${account.code} — ${account.name}',
                style: TextStyle(
                  fontSize: 13.5,
                  color: account == null
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF172033),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: line.debitController,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true),
                  textAlign: TextAlign.center,
                  decoration: _amountDecoration(tr('مدين'), const Color(0xFF059669)),
                  onChanged: (v) {
                    line.debit = double.tryParse(v) ?? 0;
                    setState(() {});
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: line.creditController,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true),
                  textAlign: TextAlign.center,
                  decoration: _amountDecoration(tr('دائن'), const Color(0xFFDC2626)),
                  onChanged: (v) {
                    line.credit = double.tryParse(v) ?? 0;
                    setState(() {});
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _amountDecoration(String hint, Color color) {
    return InputDecoration(
      labelText: hint,
      labelStyle: TextStyle(color: color, fontSize: 12.5),
      hintText: '0.00',
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Future<void> _pickAccount(int lineIndex) async {
    final searchController = TextEditingController();
    AccountModel? result = await showModalBottomSheet<AccountModel>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          var filtered = _leafAccounts;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            maxChildSize: 0.95,
            builder: (context, scrollController) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: searchController,
                    textAlign: TextAlign.right,
                    decoration: InputDecoration(
                      hintText: tr('ابحث باسم الحساب أو الكود...'),
                      prefixIcon:
                          const Icon(Icons.search_rounded, size: 20),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onChanged: (v) {
                      setSheetState(() {
                        filtered = _leafAccounts
                            .where((a) =>
                                a.name.contains(v) || a.code.contains(v))
                            .toList();
                      });
                    },
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final account = filtered[index];
                      return ListTile(
                        dense: true,
                        title: Text(
                          tr(account.name),
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${account.typeLabel} — طبيعته ${account.isDebitNature ? "مدينة" : "دائنة"}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        leading: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E88E5)
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            account.code,
                            style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E88E5)),
                          ),
                        ),
                        onTap: () => Navigator.pop(sheetContext, account),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    searchController.dispose();
    if (result != null) {
      setState(() => _lines[lineIndex].account = result);
    }
  }
}

/// سطر قابل للتعديل في محرر القيد
class _EditableLine {
  AccountModel? account;
  double debit = 0;
  double credit = 0;
  final TextEditingController debitController = TextEditingController();
  final TextEditingController creditController = TextEditingController();

  void dispose() {
    debitController.dispose();
    creditController.dispose();
  }
}
