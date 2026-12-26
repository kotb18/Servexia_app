import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:maintenance/features/groups/join_group_screen.dart';
import 'package:maintenance/features/workspace/attendance_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:maintenance/features/workspace/home_screen.dart';
import 'package:maintenance/core/utils/platform_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:maintenance/core/localization/locale_controller.dart';
import 'package:maintenance/core/utils/app_logger.dart';

class EmployeeDetailsPage extends StatefulWidget {
  final Map<String, dynamic> employeeData;
  final bool isConfirmed;
  final String groupId;
  final bool isAdmin;

  const EmployeeDetailsPage({
    super.key,
    required this.employeeData,
    required this.isConfirmed,
    required this.groupId,
    required this.isAdmin,
  });

  @override
  State<EmployeeDetailsPage> createState() => _EmployeeDetailsPageState();
}

class _EmployeeDetailsPageState extends State<EmployeeDetailsPage> {
  bool isLoading = false;
  static String _localKey(String uid) => 'face_data_$uid';
  File? _image;
  // Permissions state
  Map<String, bool> permissions = {
    'المخازن': false,
    'إضافة صنف مخزني': false,
    'الفواتير والمشتريات': false,
    'العملاء والموردين': false,
    'المتجر الإليكتروني': false,
    'الأصول والمعدات': false,
    'إضافة أصل أو معدة': false,
    'إضافة مهمة': false,
    'إنهاء المهام': false,
    'طلبات الانضمام': false,
    'الحضور والانصراف': false,
    'التقارير المالية': false,
    'إدخال القيود المحاسبية': false,
    'التسويات المحاسبية': false,
    'الإقفال والاستعادة': false,
  };

  @override
  void initState() {
    super.initState();
    _loadExistingPermissions();
  }

  bool _isFaceEmbeddingFound = false;
  void openGooglePlay() {
    launchUrl(
      Uri.parse(
        'https://play.google.com/store/apps/details?id=com.masry.maintenance',
      ),
      mode: LaunchMode.externalApplication,
    );
  }

  final Color successColor = const Color(0xFF4CAF50);
  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
          textAlign: TextAlign.right,
        ),
        backgroundColor: isError ? Colors.redAccent : successColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(10),
      ),
    );
  }

  Future<List<dynamic>?> loadFaceEmbedding() async {
    final firestore = FirebaseFirestore.instance;
    final auth = FirebaseAuth.instance;

    /// 🔑 Key خاص بكل مستخدم
    String localKey(String uid) => 'face_data_$uid';

    final user = auth.currentUser;

    if (user == null) return null;

    final prefs = await SharedPreferences.getInstance();
    final localValue = prefs.get(localKey('${widget.groupId} ${user.uid}'));

    // ✅ 1. لو موجود محليًا
    if (localValue != null) {
      final List decoded = localValue is String
          ? jsonDecode(localValue) as List
          : localValue is List
          ? localValue
          : <dynamic>[];
      setState(() {
        _isFaceEmbeddingFound = true;
        AppLog.d('yessssssssssssssssssssssssssss');
      });
      return decoded.map((e) => e.toDouble()).toList();
    }

    // ☁️ 2. مش موجود محليًا → Firebase
    final doc = await firestore
        .collection('faceEmbedding')
        .doc(widget.groupId)
        .collection('users')
        .doc(user.uid)
        .get();

    if (!doc.exists || doc.data()?['faceEmbedding'] == null) {
      return null;
    }

    final List cloudData = doc['faceEmbedding'];

    final embedding = cloudData.map((e) => (e as num).toDouble()).toList();

    // 💾 خزنه محليًا
    await prefs.setString(
      localKey('${widget.groupId} ${user.uid}'),
      jsonEncode(embedding),
    );
    if (embedding.isNotEmpty) {
      setState(() {
        _isFaceEmbeddingFound = true;
        //  AppLog.d('yessssssssssssssssssssssssssss');
      });
      return embedding;
    }
    return embedding;
  }

  void _changePhoto() async {
    await loadFaceEmbedding();
    if (kIsWeb) {
      AppLog.d('المستخدم فاتح من Web');
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) {
          return AlertDialog(
            title: Text(tr('بصمة الوجه متاحة عبر تطبيق الاندرويد فقط')),
            content: Text(
              tr('لتسجيل الحضور الرجاء تحميل التطبيق (للاندرويد).'),
            ),
            actions: [
              TextButton(
                child: Text(tr('الغاء')),
                onPressed: () async {
                  Navigator.pop(context);
                },
              ),
              ElevatedButton(
                child: Text(tr('تحميل')),
                onPressed: () async {
                  Navigator.pop(context);
                  openGooglePlay();
                },
              ),
            ],
          );
        },
      );
    } else {
      AppLog.d('المستخدم فاتح من App');
      if (!_isFaceEmbeddingFound) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            return AlertDialog(
              title: Text(tr('بصمة الوجه ليست مسجله.')),
              content: Text(tr('سجل بصمة الوجه الاْن.')),
              actions: [
                TextButton(
                  child: Text(tr('الغاء')),
                  onPressed: () async {
                    Navigator.pop(context);
                  },
                ),
                ElevatedButton(
                  child: Text(tr('تسجيل')),
                  onPressed: () async {
                    Navigator.pop(context);
                    FocusManager.instance.primaryFocus?.unfocus();
                    final FaceRegisterResult? result =
                        await Navigator.push<FaceRegisterResult>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const FaceRegisterScreen(),
                          ),
                        );

                    if (result != null) {
                      setState(() {
                        isLoading = true;
                        faceEmbeddingLive = result.embedding;
                        _isFaceEmbeddingFound = true;
                        _image = result.image;
                        _showSnackBar(tr('تم تسجيل بصمة الوجه بنجاح.'));
                      });
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString(
                        _localKey('${widget.groupId} $uid'),
                        jsonEncode(faceEmbeddingLive),
                      );

                      // إنشاء Batch
                      final batch = FirebaseFirestore.instance.batch();
                      final memberRef = FirebaseFirestore.instance
                          .collection('teams')
                          .doc(widget.groupId)
                          .collection('members')
                          .doc(uid);
                      final storageRef = FirebaseStorage.instance
                          .ref()
                          .child('users')
                          .child(widget.groupId)
                          .child(uid);

                      await storageRef.putFile(
                        _image!,
                        SettableMetadata(contentType: 'image/jpeg'),
                      );

                      final imageUrl = await storageRef.getDownloadURL();
                      batch.set(memberRef, {
                        'faceImageUrl': imageUrl,
                      }, SetOptions(merge: true));
                      await prefs.setString(
                        _localKey('faceImage${widget.groupId} $uid'),
                        jsonEncode(imageUrl),
                      );
                      // faceEmbedding
                      final faceRef = FirebaseFirestore.instance
                          .collection('faceEmbedding')
                          .doc(widget.groupId)
                          .collection('users')
                          .doc(uid);
                      final facePreRef = FirebaseFirestore.instance
                          .collection('faceEmbedding')
                          .doc(widget.groupId);
                      batch.set(facePreRef, {
                        'lastFaceEmbeddingUpdate': FieldValue.serverTimestamp(),
                      });
                      batch.set(faceRef, {
                        'faceEmbedding': faceEmbeddingLive,
                        'updatedAt': FieldValue.serverTimestamp(),
                      });
                      await batch.commit();
                      if (!mounted) return;
                      Navigator.of(this.context).pop(true);
                    } else if (mounted) {
                      setState(() => isLoading = false);
                    }
                  },
                ),
              ],
            );
          },
        );
      } else {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            return AlertDialog(
              title: Text(tr('تعديل صورة الوجه والبصمة')),
              content: Text(tr('تعديل بصمة الوجه الاَن.')),
              actions: [
                TextButton(
                  child: Text(tr('الغاء')),
                  onPressed: () async {
                    Navigator.pop(context);
                  },
                ),
                ElevatedButton(
                  child: Text(tr('تعديل')),
                  onPressed: () async {
                    Navigator.pop(context);

                    FocusManager.instance.primaryFocus?.unfocus();

                    final FaceRegisterResult? result =
                        await Navigator.push<FaceRegisterResult>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const FaceRegisterScreen(),
                          ),
                        );

                    if (result != null) {
                      if (!mounted) return;

                      setState(() {
                        isLoading = true;
                        faceEmbeddingLive = result.embedding;
                        _isFaceEmbeddingFound = true;
                        _image = result.image;
                      });

                      try {
                        // =========================
                        // SharedPreferences
                        // =========================

                        final prefs = await SharedPreferences.getInstance();

                        await prefs.setString(
                          _localKey('${widget.groupId} $uid'),
                          jsonEncode(faceEmbeddingLive),
                        );

                        // =========================
                        // Firestore References
                        // =========================

                        final firestore = FirebaseFirestore.instance;

                        final memberRef = firestore
                            .collection('teams')
                            .doc(widget.groupId)
                            .collection('members')
                            .doc(uid);

                        final faceRef = firestore
                            .collection('faceEmbedding')
                            .doc(widget.groupId)
                            .collection('users')
                            .doc(uid);

                        final facePreRef = firestore
                            .collection('faceEmbedding')
                            .doc(widget.groupId);

                        // =========================
                        // Storage Reference
                        // =========================

                        final storageRef = FirebaseStorage.instance
                            .ref()
                            .child('users')
                            .child(widget.groupId)
                            .child(uid);

                        // =========================
                        // 1. رفع صورة الوجه
                        // =========================

                        await storageRef.putFile(
                          _image!,
                          SettableMetadata(contentType: 'image/jpeg'),
                        );

                        // =========================
                        // 2. الحصول على رابط الصورة
                        // =========================

                        final imageUrl = await storageRef.getDownloadURL();

                        // =========================
                        // 3. إنشاء Batch واحد فقط
                        // =========================

                        final batch = firestore.batch();

                        // تحديث صورة العضو
                        batch.update(memberRef, {'faceImageUrl': imageUrl});

                        // تحديث آخر وقت لتحديث الـ face embedding
                        batch.set(facePreRef, {
                          'lastFaceEmbeddingUpdate':
                              FieldValue.serverTimestamp(),
                        }, SetOptions(merge: true));

                        // تحديث الـ face embedding للمستخدم
                        batch.set(faceRef, {
                          'faceEmbedding': faceEmbeddingLive,
                          'updatedAt': FieldValue.serverTimestamp(),
                        }, SetOptions(merge: true));

                        // =========================
                        // 4. تنفيذ كل عمليات Firestore
                        //    مرة واحدة
                        // =========================

                        await batch.commit();

                        // =========================
                        // 5. حفظ البيانات محليًا
                        // =========================

                        await prefs.setString(
                          _localKey('faceImage${widget.groupId} $uid'),
                          jsonEncode(imageUrl),
                        );

                        debugPrint('Face data updated successfully');

                        // =========================
                        // 6. رسالة نجاح
                        // =========================

                        _showSnackBar(tr('تم تسجيل بصمة الوجه بنجاح.'));

                        if (!mounted) return;

                        Navigator.of(context).pop(true);
                      } catch (e, stackTrace) {
                        debugPrint('فشل تسجيل بصمة الوجه: $e');

                        debugPrint(stackTrace.toString());

                        if (!mounted) return;

                        setState(() {
                          isLoading = false;
                        });

                        _showSnackBar(tr('حدث خطأ أثناء تسجيل بصمة الوجه.'));
                      }
                    } else if (mounted) {
                      setState(() {
                        isLoading = false;
                      });
                    }

                    AppLog.d('333333333333333333');
                  },
                ),
              ],
            );
          },
        );
      }
    }
  }

  Future<void> _loadExistingPermissions() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('employees_permissions')
          .doc(widget.groupId)
          .collection('items')
          .doc(widget.employeeData['id'])
          .get();

      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        setState(() {
          permissions.forEach((key, value) {
            if (data.containsKey(key)) {
              permissions[key] = data[key] ?? false;
            }
          });
        });
      }
    } catch (e) {
      debugPrint('Error loading permissions: \$e');
    }
  }

  Future<void> _savePermissions() async {
    setState(() => isLoading = true);

    try {
      await FirebaseFirestore.instance
          .collection('employees_permissions')
          .doc(widget.groupId)
          .set({'groupId': widget.groupId});
      await FirebaseFirestore.instance
          .collection('employees_permissions')
          .doc(widget.groupId)
          .collection('items')
          .doc(widget.employeeData['id'])
          .set({
            ...permissions,
            'employeeId': widget.employeeData['id'],
            'employeeName': widget.employeeData['name'],
            'updatedAt': FieldValue.serverTimestamp(),
          });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('تم حفظ الصلاحيات بنجاح ✅')),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(trParams('حدث خطأ: {p1}', {'p1': e})),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  String _formatDate(Timestamp? timestamp) {
    if (timestamp == null) return tr('غير متوفر');
    final date = timestamp.toDate();
    return '${date.day}/${date.month}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final employee = widget.employeeData;
    final Timestamp? joinedAt = employee['joinedAt'];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFF1E3A5F),
          title: Text(
            tr('بيانات الموظف'),
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
          ),
          centerTitle: true,
          actions: [
            if (widget.isConfirmed)
              IconButton(
                icon: const Icon(Icons.save, color: Colors.white),
                tooltip: tr('حفظ الصلاحيات'),
                onPressed: isLoading ? null : _savePermissions,
              ),
          ],
        ),
        body: isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Employee Info Card
                    _buildInfoCard(employee, joinedAt),

                    const SizedBox(height: 24),

                    // Permissions Section
                    if (widget.isConfirmed && widget.isAdmin) ...[
                      _buildSectionTitle(tr('صلاحيات الوصول')),
                      const SizedBox(height: 12),
                      _buildPermissionsCard(),
                      const SizedBox(height: 24),
                      _buildSaveButton(),
                    ],

                    const SizedBox(height: 32),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildInfoCard(Map<String, dynamic> employee, Timestamp? joinedAt) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header with photo
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [const Color(0xFF1E3A5F), const Color(0xFF2D5A87)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                // Photo
                SizedBox(
                  width: 100,
                  height: 100,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.grey.shade200,
                          border: Border.all(color: Colors.white, width: 4),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.30),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child:
                              employee['faceImageUrl'] != null &&
                                  employee['faceImageUrl'].isNotEmpty
                              ? WebImage(
                                  src: employee['faceImageUrl'],
                                  width: 92,
                                  height: 92,
                                  fit: BoxFit.cover,
                                )
                              : employee['photoURL'] != null &&
                                    employee['photoURL'].isNotEmpty
                              ? WebImage(
                                  src: employee['photoURL'],
                                  width: 92,
                                  height: 92,
                                  fit: BoxFit.cover,
                                )
                              : Icon(
                                  Icons.person,
                                  size: 52,
                                  color: Colors.grey.shade500,
                                ),
                        ),
                      ),

                      // أيقونة تغيير الصورة
                      if (widget.isAdmin && employee['id'] == uid)
                        Positioned(
                          bottom: -2,
                          right: -2,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _changePhoto,
                              borderRadius: BorderRadius.circular(24),
                              child: Container(
                                width: 35,
                                height: 35,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1976D2),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.30,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        employee['name'] ?? tr('غير معروف'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          employee['job'] ?? tr('غير محدد'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Details
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _buildDetailRow(
                  icon: Icons.badge_outlined,
                  label: tr('معرف الموظف'),
                  value: employee['id'] ?? tr('غير متوفر'),
                  isCopyable: true,
                ),
                const Divider(height: 24),
                _buildDetailRow(
                  icon: Icons.phone_outlined,
                  label: tr('رقم الهاتف'),
                  value: employee['phone'] ?? tr('غير متوفر'),
                  isCopyable: true,
                ),
                const Divider(height: 24),
                _buildDetailRow(
                  icon: Icons.calendar_today_outlined,
                  label: tr('تاريخ الانضمام'),
                  value: _formatDate(joinedAt),
                ),
                const Divider(height: 24),
                _buildDetailRow(
                  icon: Icons.verified_outlined,
                  label: tr('حالة التأكيد'),
                  value: widget.isConfirmed
                      ? tr('تم التأكيد ✅')
                      : tr('في انتظار التأكيد ⏳'),
                  valueColor: widget.isConfirmed ? Colors.green : Colors.orange,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
    bool isCopyable = false,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF1E3A5F).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 22, color: const Color(0xFF1E3A5F)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  color: valueColor ?? const Color(0xFF1E3A5F),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        if (isCopyable)
          IconButton(
            icon: const Icon(Icons.copy, size: 18, color: Colors.grey),
            onPressed: () {
              // Copy to clipboard logic
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(tr('تم النسخ ✅')),
                  duration: Duration(seconds: 1),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 24,
            decoration: BoxDecoration(
              color: const Color(0xFF1E3A5F),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E3A5F),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: permissions.entries.map((entry) {
          final index = permissions.keys.toList().indexOf(entry.key);
          return Column(
            children: [
              if (index > 0)
                const Divider(height: 1, indent: 20, endIndent: 20),
              _buildPermissionTile(entry.key, entry.value),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildPermissionTile(String title, bool value) {
    IconData icon;
    switch (title) {
      case 'المخازن':
        icon = Icons.warehouse_outlined;
        break;
      case 'إضافة صنف مخزني':
        icon = Icons.add_box_outlined;
        break;
      case 'الفواتير والمشتريات':
        icon = Icons.receipt_long_outlined;
        break;
      case 'العملاء والموردين':
        icon = Icons.people_outline;
        break;
      case 'المتجر الإليكتروني':
        icon = Icons.shopping_cart_outlined;
        break;
      case 'الأصول والمعدات':
        icon = Icons.account_balance_outlined;
        break;
      case 'إضافة أصل أو معدة':
        icon = Icons.add_business_outlined;
        break;
      case 'إضافة مهمة':
        icon = Icons.build_outlined;
      case 'إنهاء المهام':
        icon = Icons.done;
        break;
      case 'طلبات الانضمام':
        icon = Icons.groups_outlined;
        break;
      case 'الحضور والانصراف':
        icon = Icons.face;
        break;
      case 'التقارير المالية':
        icon = Icons.bar_chart_outlined;
        break;
      case 'إدخال القيود المحاسبية':
        icon = Icons.edit_note_outlined;
        break;
      case 'التسويات المحاسبية':
        icon = Icons.balance_outlined;
        break;
      case 'الإقفال والاستعادة':
        icon = Icons.lock_clock_outlined;
        break;
      default:
        icon = Icons.check_circle_outline;
    }

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: value
              ? const Color(0xFF1E3A5F).withValues(alpha: 0.1)
              : Colors.grey[100],
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          icon,
          color: value ? const Color(0xFF1E3A5F) : Colors.grey[400],
          size: 24,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: value ? const Color(0xFF1E3A5F) : Colors.grey[600],
        ),
      ),
      subtitle: Text(
        value ? tr('مسموح بالوصول') : tr('غير مسموح'),
        style: TextStyle(
          fontSize: 12,
          color: value ? Colors.green[600] : Colors.grey[400],
        ),
      ),
      trailing: Switch.adaptive(
        value: value,
        onChanged: (newValue) {
          setState(() {
            permissions[title] = newValue;
          });
        },
        activeColor: const Color(0xFF1E3A5F),
        activeTrackColor: const Color(0xFF1E3A5F).withValues(alpha: 0.3),
      ),
    );
  }

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: isLoading ? null : _savePermissions,
        icon: isLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : const Icon(Icons.save),
        label: Text(
          isLoading ? tr('جاري الحفظ...') : tr('حفظ الصلاحيات'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF1E3A5F),
          foregroundColor: Colors.white,
          elevation: 4,
          shadowColor: const Color(0xFF1E3A5F).withValues(alpha: 0.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  /*   Widget _buildUnconfirmedBanner() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.orange[50],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange[200]!),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: Colors.orange[700], size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('الموظف غير مؤكد'),
                  style: TextStyle(
                    color: Colors.orange[800],
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('لا يمكن إضافة صلاحيات حتى يتم تأكيد حساب الموظف'),
                  style: TextStyle(color: Colors.orange[600], fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  } */
}

// ==================== USAGE EXAMPLE ====================
// Navigate to this page from your previous page like this:
/*
Navigator.push(
  context,
  MaterialPageRoute(
    builder: (context) => EmployeeDetailsPage(
      employeeData: {
        'id': '<example-uid>',
        'name': 'Ahmed Mohamed Kotb',
        'job': 'مدير المجموعة',
        'phone': '+200000000000',
        'photoURL': 'https://example.com/photo.jpg',
        'joinedAt': Timestamp.fromDate(DateTime(2026, 4, 19, 0, 40, 57)),
      },
      isConfirmed: true,
    ),
  ),
);
*/

// ==================== FIRESTORE RULES (Optional) ====================
/*
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /employees_permissions/{employeeId} {
      allow read, write: if request.auth != null;
    }
  }
}
*/
