import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:maintenance/features/accounts/accounting_service.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// شاشة النسخ الاحتياطي:
/// 1) نسخة سحابية كاملة بضغطة واحدة (دليل الحسابات + كل القيود).
/// 2) استعادة أي نسخة سابقة (استبدال كامل للبيانات الحالية).
/// 3) تصدير النسخة كملف JSON خارجي على Firebase Storage مع رابط تنزيل.
class BackupScreen extends StatefulWidget {
  final String groupId;

  const BackupScreen({super.key, required this.groupId});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _working = false;

  String get _userName {
    final user = FirebaseAuth.instance.currentUser;
    return user?.displayName ?? user?.email ?? '';
  }

  Future<void> _createBackup() async {
    setState(() => _working = true);
    try {
      await AccountingService.createBackup(
        widget.groupId,
        createdByName: _userName,
      );
      if (!mounted) return;
      setState(() => _working = false);
      _showSuccess(tr('تم إنشاء النسخة الاحتياطية بنجاح.'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _working = false);
      _showError('${tr('حدث خطأ أثناء إنشاء النسخة:')} $e');
    }
  }

  Future<void> _restoreBackup(String backupId, String info) async {
    // [إصلاح ملاحظة 3.7]: تأكيد قوي بكتابة كلمة "استعادة" + إعلام
    // بأن نسخة أمان تلقائية ستُنشأ قبل الاستبدال وأن العملية تُسجّل
    // في سجل التدقيق.
    final confirmController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Expanded(child: Text(tr('تأكيد الاستعادة'))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${tr('سيتم استرجاع بيانات النسخة (دليل الحسابات والقيود) بإصدار جديد موثق: ')}${tr('تُستعاد قيود النسخة بمعرفاتها، ويُعكس أي قيد أحدث منها بقيد عكسي موثق (لا حذف لأي قيد — التاريخ المالي دائم)، والحسابات الأحدث تُعطّل بدل حذفها.')} $info\n\n'
              '${tr('حمايات مفعّلة تلقائياً:')}\n'
              '• ${tr('نسخة أمان تلقائية للوضع الحالي قبل الاستعادة')}\n'
              '• ${tr('تسجيل العملية كاملة في سجل التدقيق إلزامياً')}\n\n'
              '${tr('للتأكيد اكتب كلمة')} "استعادة" ${tr('في الحقل أدناه:')}',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmController,
              decoration: InputDecoration(
                labelText: tr('اكتب: استعادة'),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('إلغاء')),
          ),
          FilledButton.icon(
            onPressed: () {
              if (confirmController.text.trim() != 'استعادة') {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(
                      content: Text(
                          tr('اكتب كلمة "استعادة" بالضبط لتفعيل الزر.'))),
                );
                return;
              }
              Navigator.pop(dialogContext, true);
            },
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: Text(tr('استعادة الآن')),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626)),
          ),
        ],
      ),
    );
    final typed = confirmController.text.trim();
    confirmController.dispose();
    if (confirmed != true || typed != 'استعادة') return;

    setState(() => _working = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      // [إصلاح H8 — تقرير المراجعة الشاملة] الاستعادة عبر الدالة
      // السحابية restoreAccountingBackup: أزيلت الكتابة الواسعة على
      // القيود وجذر المحاسبة من قواعد العميل، والسيرفر يوثق كل تغيير
      // في سجل التدقيق ويبني نسخة أمان تلقائية قبل الاستعادة.
      final callable = FirebaseFunctions.instance.httpsCallable(
        'restoreAccountingBackup',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 300)),
      );
      final response = await callable
          .call<Map<String, dynamic>>({
        'groupId': widget.groupId,
        'backupId': backupId,
        'restoredByName': user?.displayName ?? user?.email ?? '',
      });
      final result = response.data;
      if (!mounted) return;
      setState(() => _working = false);
      _showSuccess(tr(
          'تمت الاستعادة بنجاح بإصدار جديد موثق — قيود مستعادة: ${result['restoredEntries']}، قيود أحدث عُكست بقيد عكسي: ${result['reversedEntries']}، حسابات أحدث عُطّلت: ${result['deactivatedAccounts']} (وُثّق كل شيء في سجل التدقيق).'));
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      setState(() => _working = false);
      _showError('${tr('حدث خطأ أثناء الاستعادة:')} '
          '${e.message?.isNotEmpty == true ? e.message : e.code}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _working = false);
      _showError('${tr('حدث خطأ أثناء الاستعادة:')} $e');
    }
  }

  Future<void> _exportBackup(String backupId) async {
    setState(() => _working = true);
    try {
      final url = await AccountingService.exportBackupToStorage(
          widget.groupId, backupId);
      if (!mounted) return;
      setState(() => _working = false);
      _showSuccess(tr('تم رفع النسخة خارجياً. جارٍ فتح رابط التنزيل...'));
      final uri = Uri.tryParse(url);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _working = false);
      _showError('${tr('تعذر التصدير الخارجي (تأكد من صلاحيات التخزين):')} $e');
    }
  }

  Future<void> _deleteBackup(String backupId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title:  Text(tr('حذف النسخة الاحتياطية')),
        content:  Text(tr('هل أنت متأكد من حذف هذه النسخة نهائياً؟')),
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
      await AccountingService.deleteBackup(widget.groupId, backupId);
      if (!mounted) return;
      _showSuccess(tr('تم حذف النسخة.'));
    } catch (e) {
      if (!mounted) return;
      _showError('${tr('حدث خطأ:')} $e');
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

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: LocaleController.instance.direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFF0F9D91),
          title:  Text(tr('النسخ الاحتياطي')),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: _working
            ?  Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(strokeWidth: 3),
                    SizedBox(height: 16),
                    Text(tr('جارٍ تنفيذ العملية...'),
                        style: TextStyle(
                            fontSize: 14, color: Color(0xFF64748B))),
                  ],
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildInfoCard(),
                  const SizedBox(height: 14),
                  _buildCreateButton(),
                  const SizedBox(height: 18),
                   Text(
                    tr('النسخ الاحتياطية المحفوظة'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildBackupsList(),
                ],
              ),
      ),
    );
  }

  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
           Row(
            children: [
              Icon(Icons.shield_outlined, color: Color(0xFF0F9D91), size: 22),
              SizedBox(width: 8),
              Text(
                tr('حماية بياناتك المحاسبية'),
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...[
            'كل نسخة تشمل: دليل الحسابات كاملاً + جميع قيود اليومية + إعدادات النظام.',
            'الاستعادة تعيد بيانات النسخة بإصدار جديد موثق: قيود النسخة تُستعاد وقيم ما بعدها تُعكس بقيد عكسي (لا حذف لسجل مالي).',
            'التصدير الخارجي يرفع النسخة كملف JSON على التخزين السحابي ويعطيك رابط تنزيل للاحتفاظ بها خارجياً.',
          ].map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: 6, right: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_circle_rounded,
                      color: Color(0xFF0F9D91), size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      line,
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF334155)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateButton() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF0F9D91), Color(0xFF0D9488)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F9D91).withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _working ? null : _createBackup,
          child:  Padding(
            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.backup_rounded, color: Colors.white, size: 26),
                SizedBox(width: 12),
                Text(
                  tr('إنشاء نسخة احتياطية الآن'),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBackupsList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: AccountingService.backupsRef(widget.groupId)
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return  Text(tr('حدث خطأ في تحميل النسخ الاحتياطية'));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          );
        }
        final backups = snapshot.data?.docs ?? [];
        if (backups.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                Icon(Icons.cloud_off_rounded,
                    size: 46, color: Colors.grey.shade400),
                const SizedBox(height: 10),
                Text(tr('لا توجد نسخ احتياطية بعد'),
                    style: TextStyle(
                        color: Colors.grey.shade600, fontSize: 14)),
              ],
            ),
          );
        }
        return Column(
          children: backups.map((doc) {
            final data = doc.data();
            final createdAt = data['createdAt'] is Timestamp
                ? (data['createdAt'] as Timestamp).toDate()
                : null;
            final createdByName = (data['createdByName'] ?? '').toString();
            final accountsCount = (data['accountsCount'] ?? 0).toString();
            final entriesCount = (data['entriesCount'] ?? 0).toString();
            final storageUrl = (data['storageUrl'] ?? '').toString();

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Color(0xFFF0FDFA),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.cloud_done_rounded,
                            color: Color(0xFF0F9D91), size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              createdAt == null
                                  ? tr('نسخة احتياطية')
                                  : DateFormat('yyyy/MM/dd — HH:mm')
                                      .format(createdAt),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF172033),
                              ),
                            ),
                            Text(
                              '$accountsCount حساب — $entriesCount قيد'
                              '${createdByName.isNotEmpty ? ' — بواسطة: $createdByName' : ''}',
                              style: const TextStyle(
                                  fontSize: 11.5, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      if (storageUrl.isNotEmpty)
                         Tooltip(
                          message: tr('مصدّرة خارجياً'),
                          child: Icon(Icons.verified_rounded,
                              color: Color(0xFF2563EB), size: 18),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _actionChip(
                          icon: Icons.restore_rounded,
                          label: tr('استعادة'),
                          color: const Color(0xFFEA580C),
                          onTap: () => _restoreBackup(
                            doc.id,
                            createdAt == null
                                ? ''
                                : DateFormat('yyyy/MM/dd — HH:mm')
                                    .format(createdAt),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _actionChip(
                          icon: Icons.download_rounded,
                          label: storageUrl.isNotEmpty ? tr('رابط التنزيل') : tr('تصدير خارجي'),
                          color: const Color(0xFF2563EB),
                          onTap: () => _exportBackup(doc.id),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _actionChip(
                          icon: Icons.delete_outline_rounded,
                          label: tr('حذف'),
                          color: const Color(0xFFDC2626),
                          onTap: () => _deleteBackup(doc.id),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _actionChip({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: _working ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
