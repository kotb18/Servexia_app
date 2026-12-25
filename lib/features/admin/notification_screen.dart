import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

class _PendingNotification {
  const _PendingNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'createdAt': createdAt.toIso8601String(),
  };

  factory _PendingNotification.fromJson(Map<String, dynamic> json) {
    return _PendingNotification(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class Notificationpage extends StatefulWidget {
  const Notificationpage({super.key});
  static const String screenRoute = 'NotificationPage';

  @override
  State<Notificationpage> createState() => _NotificationpageState();
}

class _NotificationpageState extends State<Notificationpage> {
  static const _localStorageKey = 'pending_notifications';
  static const _firestoreCollection = 'pending_notifications';

  final _formKey = GlobalKey<FormState>();
  final _notTitle = TextEditingController();
  final _notBody = TextEditingController();
  final List<_PendingNotification> _pendingNotifications = [];
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool _isLoading = true;
  bool _isSending = false;
  String? _selectedNotificationId;
  String? _storageMessage;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  // ───────────────────────── Data layer (unchanged logic) ─────────────────

  Future<void> _loadNotifications() async {
    List<_PendingNotification>? localNotifications;
    try {
      final preferences = await SharedPreferences.getInstance();
      final encoded = preferences.getString(_localStorageKey);
      if (encoded != null && encoded.isNotEmpty) {
        final decoded = jsonDecode(encoded);
        if (decoded is List) {
          localNotifications = decoded
              .whereType<Map>()
              .map(
                (item) => _PendingNotification.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .where((item) => item.id.isNotEmpty && item.title.isNotEmpty)
              .toList();
        }
      }
    } catch (error) {
      debugPrint('Local notifications read failed: $error');
    }

    // المحلية لها الأولوية. نستخدم Firestore فقط عند عدم وجود بيانات محلية.
    if (localNotifications != null && localNotifications.isNotEmpty) {
      _replaceNotifications(localNotifications);
      return;
    }

    try {
      final remote = await _readFromFirestore();
      await _saveLocal(remote);
      _replaceNotifications(remote);
    } catch (error) {
      _setStorageMessage(tr('تعذر تحميل الإشعارات من الهاتف أو Firestore'));
      debugPrint('Firestore notifications read failed: $error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<List<_PendingNotification>> _readFromFirestore() async {
    final snapshot = await _firestore
        .collection(_firestoreCollection)
        .get(const GetOptions(source: Source.server));

    final notifications = snapshot.docs
        .map((doc) {
          final data = doc.data();
          return _PendingNotification(
            id: doc.id,
            title: (data['title'] ?? '').toString(),
            body: (data['body'] ?? '').toString(),
            createdAt: (data['createdAt'] is Timestamp)
                ? (data['createdAt'] as Timestamp).toDate()
                : DateTime.tryParse((data['createdAt'] ?? '').toString()) ??
                      DateTime.now(),
          );
        })
        .where((item) => item.title.isNotEmpty && item.body.isNotEmpty)
        .toList();
    notifications.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return notifications;
  }

  Future<void> _saveLocal(List<_PendingNotification> notifications) async {
    final preferences = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      notifications.map((item) => item.toJson()).toList(),
    );
    final saved = await preferences.setString(_localStorageKey, encoded);
    if (!saved) throw Exception(tr('تعذر حفظ الإشعارات محلياً'));
  }

  void _replaceNotifications(List<_PendingNotification> notifications) {
    if (!mounted) return;
    setState(() {
      _pendingNotifications
        ..clear()
        ..addAll(notifications);
      _isLoading = false;
    });
  }

  void _setStorageMessage(String message) {
    if (!mounted) return;
    setState(() {
      _storageMessage = message;
      _isLoading = false;
    });
  }

  Future<void> _addNotification(String title, String body) async {
    final notification = _PendingNotification(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      body: body,
      createdAt: DateTime.now(),
    );
    final updated = [..._pendingNotifications, notification];

    try {
      await _saveLocal(updated);
      if (mounted) {
        setState(() {
          _pendingNotifications.add(notification);
          _storageMessage = null;
        });
      }
    } catch (error) {
      _showMessage(trParams('تعذر حفظ الإشعار على الهاتف: {p1}', {'p1': error}), isError: true);
      return;
    }

    try {
      await _firestore
          .collection(_firestoreCollection)
          .doc(notification.id)
          .set({
            'title': notification.title,
            'body': notification.body,
            'createdAt': Timestamp.fromDate(notification.createdAt),
          });
    } catch (error) {
      _showMessage(
        tr('تم الحفظ محلياً، لكن تعذر الحفظ في Firestore'),
        isError: true,
      );
      debugPrint('Firestore notification write failed: $error');
    }
  }

  Future<void> _deleteNotification(int index) async {
    final notification = _pendingNotifications[index];
    final updated = [..._pendingNotifications]..removeAt(index);
    try {
      await _saveLocal(updated);
      if (mounted) {
        setState(() {
          _pendingNotifications.removeAt(index);
          if (_selectedNotificationId == notification.id) {
            _selectedNotificationId = null;
            _notTitle.clear();
            _notBody.clear();
          }
        });
      }
    } catch (error) {
      _showMessage(trParams('تعذر حذف الإشعار محلياً: {p1}', {'p1': error}), isError: true);
      return;
    }

    try {
      await _firestore
          .collection(_firestoreCollection)
          .doc(notification.id)
          .delete();
    } catch (error) {
      _showMessage(tr('حُذف محلياً، لكن تعذر حذفه من Firestore'), isError: true);
      debugPrint('Firestore notification delete failed: $error');
    }
  }

  Future<bool> _confirmDelete() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          icon: const Icon(Icons.delete_outline),
          title:  Text(tr('حذف الإشعار')),
          content:  Text(tr('هل تريد حذف هذا الإشعار من القائمة؟')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child:  Text(tr('إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:  Text(tr('حذف')),
            ),
          ],
        ),
      ),
    );
    return result ?? false;
  }

  void _selectNotification(_PendingNotification notification) {
    setState(() {
      // الضغط مرة ثانية يلغي التحديد
      if (_selectedNotificationId == notification.id) {
        _clearSelection();
        return;
      }
      _selectedNotificationId = notification.id;
      _notTitle
        ..text = notification.title
        ..selection = TextSelection.collapsed(
          offset: notification.title.length,
        );
      _notBody
        ..text = notification.body
        ..selection = TextSelection.collapsed(offset: notification.body.length);
    });
  }

  void _clearSelection() {
    _selectedNotificationId = null;
    _notTitle.clear();
    _notBody.clear();
  }

  _PendingNotification? get _selectedNotification {
    for (final notification in _pendingNotifications) {
      if (notification.id == _selectedNotificationId) return notification;
    }
    return null;
  }

  // ───────────────────────── Actions ──────────────────────────────────────

  void _handleAddNotification() {
    final titleController = TextEditingController();
    final bodyController = TextEditingController();
    final sheetFormKey = GlobalKey<FormState>();

    showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 4,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
          ),
          child: Form(
            key: sheetFormKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr('إضافة إشعار إلى القائمة'),
                  style: Theme.of(
                    sheetContext,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('سيُحفظ الإشعار ويمكنك إعادة إرساله في أي وقت'),
                  style: Theme.of(sheetContext).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                _textField(
                  titleController,
                  tr('العنوان'),
                  tr('اكتب عنوان الرسالة'),
                  icon: Icons.title_rounded,
                  maxLength: 60,
                ),
                const SizedBox(height: 14),
                _textField(
                  bodyController,
                  tr('الرسالة'),
                  tr('اكتب الرسالة هنا'),
                  icon: Icons.notes_rounded,
                  maxLines: 4,
                  maxLength: 200,
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: _buttonStyle(),
                        onPressed: () => Navigator.pop(sheetContext),
                        child:  Text(tr('إلغاء')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: _buttonStyle(),
                        icon: const Icon(Icons.add_rounded),
                        label:  Text(tr('إضافة')),
                        onPressed: () {
                          if (!sheetFormKey.currentState!.validate()) return;
                          Navigator.pop(sheetContext, <String>[
                            titleController.text.trim(),
                            bodyController.text.trim(),
                          ]);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ).then((result) async {
      if (result != null && result.length == 2 && mounted) {
        await Future<void>.delayed(Duration.zero);
        if (mounted) await _addNotification(result[0], result[1]);
      }
      titleController.dispose();
      bodyController.dispose();
    });
  }

  Future<void> _sendNotifications() async {
    final selectedNotification = _selectedNotification;
    if (selectedNotification == null && !_formKey.currentState!.validate()) {
      return;
    }

    final notificationToSend =
        selectedNotification ??
        _PendingNotification(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          title: _notTitle.text.trim(),
          body: _notBody.text.trim(),
          createdAt: DateTime.now(),
        );

    setState(() => _isSending = true);
    try {
      await sendTopicNotification(
        title: notificationToSend.title,
        body: notificationToSend.body,
      );
      if (!mounted) return;
      _showMessage(
        selectedNotification != null
            ? tr('تم إرسال الإشعار، وما زال محفوظاً لإعادة إرساله')
            : tr('تم إرسال الإشعار بنجاح'),
      );
    } catch (error) {
      _showMessage(trParams('تعذر إرسال الإشعار: {p1}', {'p1': error}), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError
              ? scheme.errorContainer
              : scheme.inverseSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              children: [
                Icon(
                  isError ? Icons.error_outline : Icons.check_circle_outline,
                  color: isError
                      ? scheme.onErrorContainer
                      : scheme.onInverseSurface,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(
                      color: isError
                          ? scheme.onErrorContainer
                          : scheme.onInverseSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }

  @override
  void dispose() {
    _notTitle.dispose();
    _notBody.dispose();
    super.dispose();
  }

  // ───────────────────────── UI ───────────────────────────────────────────

  ButtonStyle _buttonStyle() => FilledButton.styleFrom(
    minimumSize: const Size.fromHeight(52),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: scheme.surface,
        appBar: AppBar(
          centerTitle: true,
          title:  Text(tr('إرسال إشعارات')),
          backgroundColor: scheme.surface,
          scrolledUnderElevation: 0,
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _isLoading ? null : _handleAddNotification,
          icon: const Icon(Icons.add_rounded),
          label:  Text(tr('إشعار جديد')),
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: Column(
            children: [
              _buildComposer(scheme),
              _buildListHeader(scheme),
              if (_storageMessage != null) _buildStorageBanner(scheme),
              Expanded(child: _buildList(scheme)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposer(ColorScheme scheme) {
    final isEditing = _selectedNotificationId != null;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant.withOpacity(0.5)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEditing ? tr('إشعار محدد من القائمة') : tr('رسالة جديدة'),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        tr('تصل لجميع المستخدمين المشتركين'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isEditing)
                  IconButton(
                    tooltip: tr('إلغاء التحديد'),
                    onPressed: _isSending
                        ? null
                        : () => setState(_clearSelection),
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _textField(
              _notTitle,
              tr('العنوان'),
              tr('اكتب عنوان الرسالة'),
              icon: Icons.title_rounded,
            ),
            const SizedBox(height: 12),
            _textField(
              _notBody,
              tr('الرسالة'),
              tr('اكتب الرسالة هنا'),
              icon: Icons.notes_rounded,
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: _buttonStyle(),
              onPressed: _isLoading || _isSending ? null : _sendNotifications,
              icon: _isSending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(_isSending ? tr('جارٍ الإرسال...') : tr('إرسال الآن')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListHeader(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        children: [
          Text(
            tr('الإشعارات الجاهزة'),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${_pendingNotifications.length}',
              style: TextStyle(
                color: scheme.onSecondaryContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStorageBanner(ColorScheme scheme) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _storageMessage!,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(ColorScheme scheme) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_pendingNotifications.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: scheme.outline),
            const SizedBox(height: 12),
            Text(
              tr('لا توجد إشعارات مضافة حالياً'),
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Text(
              tr('اضغط على "إشعار جديد" لإضافة أول إشعار'),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.outline),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: _pendingNotifications.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final notification = _pendingNotifications[index];
        final selected = notification.id == _selectedNotificationId;

        return Dismissible(
          key: ValueKey(notification.id),
          direction: _isSending
              ? DismissDirection.none
              : DismissDirection.horizontal,
          confirmDismiss: (_) => _confirmDelete(),
          onDismissed: (_) {
            final i = _pendingNotifications.indexWhere(
              (n) => n.id == notification.id,
            );
            if (i != -1) _deleteNotification(i);
          },
          background: _dismissBackground(scheme, Alignment.centerRight),
          secondaryBackground: _dismissBackground(scheme, Alignment.centerLeft),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected
                    ? scheme.primary
                    : scheme.outlineVariant.withOpacity(0.5),
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _isSending
                    ? null
                    : () => _selectNotification(notification),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: selected
                            ? scheme.primary
                            : scheme.secondaryContainer,
                        foregroundColor: selected
                            ? scheme.onPrimary
                            : scheme.onSecondaryContainer,
                        child: selected
                            ? const Icon(Icons.check_rounded, size: 20)
                            : Text('${index + 1}'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              notification.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              notification.body,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: tr('حذف الإشعار'),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: scheme.error,
                        ),
                        onPressed: _isSending
                            ? null
                            : () async {
                                if (await _confirmDelete()) {
                                  final i = _pendingNotifications.indexWhere(
                                    (n) => n.id == notification.id,
                                  );
                                  if (i != -1) await _deleteNotification(i);
                                }
                              },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _dismissBackground(ColorScheme scheme, Alignment alignment) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Icon(Icons.delete_rounded, color: scheme.onErrorContainer),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label,
    String hint, {
    IconData icon = Icons.message_outlined,
    int maxLines = 1,
    int? maxLength,
  }) {
    return TextFormField(
      controller: controller,
      textDirection: TextDirection.rtl,
      maxLines: maxLines,
      minLines: 1,
      maxLength: maxLength,
      textInputAction: maxLines == 1
          ? TextInputAction.next
          : TextInputAction.newline,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.primary,
            width: 1.5,
          ),
        ),
      ),
      validator: (value) =>
          value == null || value.trim().isEmpty ? tr('هذا الحقل مطلوب') : null,
    );
  }

  // ───────────────────────── Cloud Function ───────────────────────────────
  //
  // الإرسال يتم من السيرفر عبر Cloud Function، فلا يوجد أي مفتاح داخل التطبيق.

  Future<void> sendTopicNotification({
    required String title,
    required String body,
  }) async {
    try {
      await FirebaseFunctions.instance
          .httpsCallable('sendTopicNotification')
          .call({'title': title, 'body': body});
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? e.code);
    }
  }
}
