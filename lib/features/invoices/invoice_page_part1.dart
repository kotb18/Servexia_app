// [L2 — تقرير المراجعة الشاملة] جزء من مكتبة invoice_page.dart — نفس المكتبة (part of) بلا أي تغيير سلوكي.
// المحتوى منقول حرفياً من الملف الأصلي.
part of 'invoice_page.dart';

class _InvoicePageDesignState extends State<InvoicePageDesign> {
  final List<String> paymentMethods = ['كاش', 'آجل', 'تقسيط'];
  late double netTotal = 0.0;
  InvoiceState get state => widget.state;

  @override
  void initState() {
    super.initState();
    // Initialize controllers with customer data if coming from customers list
    if (widget.isFromConstCustomers || widget.isFromStore) {
      state.nameController.text = widget.name;
      state.phoneController.text = widget.phone;
      state.addressController.text = widget.address;
    }
    // [إصلاح P0-1 — مراجعة Servexia] لا نعيد ضبط طريقة الدفع لـ"كاش"
    // عند فتح النموذج إذا كانت منسوخة من الفاتورة الأصلية (مرتجع) أو
    // من فاتورة قيد التعديل — كان هذا السطر يمسح النسخة فور تحميل
    // النموذج (لا يُركّب إلا بعد اختيار الأصل) فيُقيّد الاسترداد
    // دائماً على العملاء/الموردين بلا اعتبار لطريقة الدفع الأصلية.
    if ((state.originalInvoiceId ?? '').isEmpty) {
      state.selectedPaymentMethod = 'كاش';
    }
    state.taxController.text = !widget.state.showTax
        ? '0'
        : state.taxController.text;
    state.discountController.text = !widget.state.showDiscount
        ? '0'
        : state.discountController.text;

    // Trigger initial calculation
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _calculateTotals();
    });
  }

  @override
  void dispose() {
    state.installmentRateController.clear();
    state.downPaymentController.clear();
    state.numberOfInstallmentsController.clear();
    state.installmentPeriodController.clear();
    // Note: Global controllers are NOT disposed here to preserve state across rebuilds
    // They are reset in WillPopScope when leaving the page
    super.dispose();
  }

  /// Get current items list based on invoice type
  List<Map> get _currentItems {
    switch (widget.type) {
      case 'صيانة':
        return state.maintenanceItems;
      case 'شراء':
        return widget.itemsPurchase;
      case 'بيع':
        return widget.itemsSale;
      case 'مرتجع':
        return state.returnItems;
      case 'عرض سعر':
      default:
        return widget.itemsSale;
    }
  }

  int maxInvoicesPerMonth = 0;

  Future<void> getMaxInvoicesItems() async {
    final doc = await FirebaseFirestore.instance
        .collection('plans')
        .doc(planId)
        .get();

    final data = doc.data();

    if (!mounted) return;

    final rawLimit = data?['maxInvoicesPerMonth'] ?? data?['maxInvoices'];
    final limit = rawLimit is num ? rawLimit.toInt() : 0;
    setState(() => maxInvoicesPerMonth = limit);

    debugPrint('Max invoices: $maxInvoicesPerMonth');
  }

  int invoicesPerMonthCount = 0;
  Future<void> getInventoryItemsCount() async {
    try {
      final now = DateTime.now();

      // بداية الشهر الحالي
      final startOfMonth = DateTime(now.year, now.month, 1);

      // بداية الشهر التالي
      final startOfNextMonth = DateTime(now.year, now.month + 1, 1);

      final collection = FirebaseFirestore.instance
          .collection('invoices')
          .doc(widget.groupId)
          .collection('items');

      // دعم الفواتير القديمة التي خزّنت createdAt كنص والجديدة كـ Timestamp.
      final timestampCount = collection
          .where(
            'createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startOfMonth),
          )
          .where('createdAt', isLessThan: Timestamp.fromDate(startOfNextMonth))
          .count()
          .get();
      final stringCount = collection
          .where(
            'createdAt',
            isGreaterThanOrEqualTo: startOfMonth.toIso8601String(),
          )
          .where('createdAt', isLessThan: startOfNextMonth.toIso8601String())
          .count()
          .get();
      final results = await Future.wait([timestampCount, stringCount]);

      if (!mounted) return;

      setState(() {
        invoicesPerMonthCount =
            (results[0].count ?? 0) + (results[1].count ?? 0);
      });
      debugPrint('Invoices this month: $invoicesPerMonthCount');
    } catch (e) {
      debugPrint('Error counting monthly invoices: $e');
    }
  }

  Future<bool> _checkInvoicesLimit() async {
    try {
      // التعديل وعروض الأسعار لا ينشئان فاتورة شهرية جديدة.
      if (widget.isEditMode || widget.type == 'عرض سعر') return true;

      // انتظر تحميل الحد الأقصى والعدد الحالي
      await Future.wait([getMaxInvoicesItems(), getInventoryItemsCount()]);
      debugPrint('Checking invoice limit...');
      debugPrint('Maximum: $maxInvoicesPerMonth');
      debugPrint('Current: $invoicesPerMonthCount');
      if (!mounted) return false;

      // لو الحد الأقصى صفر أو أقل، امنع الإنشاء
      // إذا كان الصفر يعني عدم السماح بأي فواتير في نظامك
      if (maxInvoicesPerMonth <= 0 ||
          invoicesPerMonthCount >= maxInvoicesPerMonth) {
        AwesomeDialog(
          context: context,
          dismissOnTouchOutside: false,
          dialogType: DialogType.warning,
          title: tr('حد أقصى لعدد الفواتير'),
          desc: uid == creatorId
              ? tr(
                  'لقد وصلت إلى الحد الأقصى لعدد الفواتير في هذا الشهر. يرجى ترقية الخطة للمتابعة.',
                )
              : tr('لقد وصلت إلى الحد الأقصى لعدد الفواتير في هذا الشهر.'),
          btnOkText: uid == creatorId ? tr('ترقية الباقة') : tr('حسنا'),
          btnOkOnPress: uid == creatorId
              ? () async {
                  if (!mounted) return;
                  //  Navigator.pop(context);
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const FirestoreDynamicPlansPage(),
                    ),
                  );
                }
              : () {},
        ).show();

        return false;
      }

      return true;
    } catch (e) {
      debugPrint('Invoice limit check error: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('تعذر التحقق من حد الفواتير. حاول مرة أخرى.')),
          ),
        );
      }

      return false;
    }
  }

  /// Calculate all financial totals
  void _calculateTotals() {
    if (!mounted) return;

    setState(() {
      double sum = 0.0;

      switch (widget.type) {
        case 'صيانة':
          sum = state.maintenanceItems.fold(
            0.0,
            (sum, item) =>
                sum + ((item['price'] ?? 0) * (item['quantity'] ?? 1)),
          );
          break;
        case 'شراء':
          sum = widget.itemsPurchase.fold(
            0.0,
            (sum, item) =>
                sum + ((item['price'] ?? 0) * (item['quantity'] ?? 1)),
          );
          break;
        case 'عرض سعر':
        case 'بيع':
          sum = widget.itemsSale.fold(
            0.0,
            (sum, item) =>
                sum + ((item['price'] ?? 0) * (item['quantity'] ?? 1).abs()),
          );
          break;
        case 'مرتجع':
          sum = state.returnItems.fold(
            0.0,
            (sum, item) =>
                sum + ((item['price'] ?? 0) * (item['quantity'] ?? 0).abs()),
          );

          break;
      }

      widget.state.priceSumItems = sum;

      final discountPercent =
          double.tryParse(state.discountController.text) ?? 0;
      widget.state.discountValue =
          widget.state.priceSumItems * discountPercent / 100;

      final taxPercent = double.tryParse(state.taxController.text) ?? 0;
      widget.state.taxValue =
          (widget.state.priceSumItems - widget.state.discountValue) *
          taxPercent /
          100;

      final baseTotal = double.parse(
        (widget.state.priceSumItems +
                widget.state.taxValue -
                widget.state.discountValue)
            .toStringAsFixed(2),
      );
      final installmentRate = state.selectedPaymentMethod == 'كاش'
          ? 0.0
          : (double.tryParse(state.installmentRateController.text) ?? 0.0)
                .clamp(0.0, 200.0)
                .toDouble();
      final downPaymentAmount = state.selectedPaymentMethod == 'تقسيط'
          ? (double.tryParse(state.downPaymentController.text) ?? 0.0)
                .clamp(0.0, baseTotal)
                .toDouble()
          : 0.0;
      // الزيادة تُطبق على الجزء الذي سيتم تقسيطه فقط، وليس على الدفعة المقدمة.
      final installmentPrincipal = double.parse(
        (baseTotal - downPaymentAmount).toStringAsFixed(2),
      );
      final installmentFee = state.selectedPaymentMethod == 'كاش'
          ? 0.0
          : double.parse(
              (installmentPrincipal * installmentRate / 100).toStringAsFixed(2),
            );
      final finalTotal = double.parse(
        (baseTotal + installmentFee).toStringAsFixed(2),
      );
      widget.state.baseTotal = baseTotal;
      widget.state.installmentRate = installmentRate;
      widget.state.installmentFee = installmentFee;
      widget.state.downPaymentAmount = downPaymentAmount;
      widget.state.downPaymentPercent = baseTotal > 0
          ? (downPaymentAmount / baseTotal) * 100
          : 0.0;
      widget.state.finalTotal = finalTotal;
      widget.state.total = finalTotal;
      setState(() {
        netTotal = double.parse(
          (widget.totalBeforeReturn -
                  widget.totalPaidInstallments -
                  widget.state.total)
              .toStringAsFixed(2),
        );
      });
      widget.state.reCalculate = false;
    });
  }

  /// Show edit dialog for numeric fields
  void _showEditDialog({
    required String title,
    required String label,
    required TextEditingController controller,
    required TextInputType keyboardType,
    required VoidCallback onSave,
    String? suffix,
  }) {
    final tempController = TextEditingController(text: controller.text);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: tempController,
              keyboardType: keyboardType,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: label,
                suffixText: suffix,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onTap: () {
                tempController.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: tempController.text.length,
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              tr('إلغاء'),
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              controller.text = tempController.text;
              onSave();
              Navigator.pop(context);
            },
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );
  }

  /// Reset all invoice data
  void _resetInvoice() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.danger),
            SizedBox(width: 8),
            Text(tr('تأكيد')),
          ],
        ),
        content: Text(tr('هل أنت متأكد من إعادة تعيين جميع بيانات الفاتورة؟')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                widget.state.resetPaymentSchedule();
                state.maintenanceItems.clear();
              });
              state.nameController.clear();
              state.addressController.clear();
              state.phoneController.clear();
              state.notesController.clear();
              state.taxController.text = widget.state.showTax ? '0' : '0';
              state.discountController.text = '0';
              widget.itemsSale.clear();
              widget.itemsPurchase.clear();
              state.selectedPaymentMethod = 'كاش';
              _resetInstallmentInputs();
              state.returnItems.clear();
              _calculateTotals();
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: Text(tr('موافق'), style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  /// Get English title for invoice number generation
  String _getTitleEnglish(String type) {
    switch (type) {
      case 'بيع':
        return 'sale';
      case 'شراء':
        return 'purchase';
      case 'صيانة':
        return 'maintenance';
      case 'مرتجع':
        return 'return';
      case 'عرض سعر':
        return 'quote';
      default:
        return 'invoice';
    }
  }

  /// Build invoice data map for Firestore
  Map<String, dynamic> buildInvoiceData(
    String? reInvoiceId, {
    required String invoiceNumber,
  }) {
    final List<Map<String, dynamic>> items = [];

    switch (widget.type) {
      case 'صيانة':
        items.addAll(
          state.maintenanceItems.map(
            (item) => {
              "name": item['name'],
              "quantity": double.tryParse(item['quantity'].toString()) ?? 1,
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1) * (item['price'] ?? 0),
              "isManual": true,
              'itemId': item['id'] ?? '',
            },
          ),
        );
        break;
      case 'شراء':
        items.addAll(
          widget.itemsPurchase.map(
            (item) => {
              "name": item['name'],
              "quantity": double.tryParse(item['quantity'].toString()) ?? 1,
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1) * (item['price'] ?? 0),
              // [إصلاح M1] تكلفة الشراء على السطر — أساس المتوسط المرجّح
              // وتثبيت unitCost على الفاتورة وقت الحفظ
              "cost": item['cost'] ?? item['coast'] ?? 0.0,
              'itemId': item['id'] ?? '',
            },
          ),
        );
        break;
      case 'عرض سعر':
        items.addAll(
          widget.itemsSale.map(
            (item) => {
              "name": item['name'],
              "quantity": double.tryParse(item['quantity'].toString()) ?? 1,
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1) * (item['price'] ?? 0),
              "isManual": item['isManual'] ?? false,
              'itemId': item['id'] ?? '',
            },
          ),
        );
        break;
      case 'مرتجع':
        items.addAll(
          state.returnItems.map(
            (item) => {
              "name": item['name'],
              "quantity": double.tryParse(item['quantity'].toString()) ?? 1,
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1).abs() * (item['price'] ?? 0),
              "isReturn": true,
              'itemId':
                  item['id'] ?? '', // FIX: Include itemId for stock restoration
            },
          ),
        );
        break;
      default: // 'بيع'
        items.addAll(
          widget.itemsSale.map(
            (item) => {
              "name": item['name'],
              "quantity": (num.tryParse(item['quantity'].toString()) ?? 1.0)
                  .toDouble(),
              "price": item['price'] ?? 0,
              "total": (item['quantity'] ?? 1.0).abs() * (item['price'] ?? 0),
              'itemId': item['id'] ?? '',
            },
          ),
        );
        AppLog.d('Items for invoice: $items');
    }

    return {
      'reInvoiceId': reInvoiceId ?? '', // Include ID for edit mode
      "type": widget.type,
      'companyName': widget.state.companyName,
      'companyAddress': widget.state.companyAddress,
      'companyPhone': widget.state.companyPhone,
      'companyEmail': widget.state.companyEmail,
      'showLogo': widget.state.showLogo,
      'showAddress': widget.state.showAddress,
      'showPhone': widget.state.showPhone,
      'showEmail': widget.state.showEmail,
      'showNotes': widget.state.showNotes,
      'showTax': widget.state.showTax,
      'showDiscount': widget.state.showDiscount,
      "customer": {
        "id": widget.customerId,
        "name": state.nameController.text.isNotEmpty
            ? state.nameController.text
            : null,
        "phone": state.phoneController.text.isNotEmpty
            ? state.phoneController.text
            : null,
        "address": state.addressController.text.isNotEmpty
            ? state.addressController.text
            : null,
      },
      "items": items,
      "summary": {
        "subTotal": widget.state.priceSumItems,
        "discountPercent": double.tryParse(state.discountController.text) ?? 0,
        "discountValue": widget.state.discountValue,
        "taxPercent": double.tryParse(state.taxController.text) ?? 0,
        "taxValue": widget.state.taxValue,
        // الإجمالي المحاسبي قبل زيادة التقسيط؛ تستخدمه تقارير الأرباح.
        "total": widget.state.baseTotal,
      },
      "notes": state.notesController.text.isNotEmpty
          ? state.notesController.text
          : null,
      "date": widget.state.selectedDate.toIso8601String(),
      "invoiceNumber": invoiceNumber,
      "createdAt": Timestamp.fromDate(DateTime.now()),
      'paymentMethod': state.selectedPaymentMethod,
      'baseTotal': widget.state.baseTotal,
      'installmentRate': widget.state.installmentRate,
      'installmentFee': widget.state.installmentFee,
      'finalTotal': widget.state.finalTotal,
      'downPaymentPercent': widget.state.downPaymentPercent,
      'downPaymentAmount': widget.state.downPaymentAmount,
      'downPaymentValue': widget.state.downPaymentValue,
      'remainingAmount': widget.state.remainingAmount,
      'numberOfInstallments': widget.state.numberOfInstallments,
      'installmentPeriodDays': widget.state.installmentPeriodDays,
      'isPaid': state.selectedPaymentMethod == 'كاش' ? true : false,
      'isPending': state.selectedPaymentMethod == 'كاش' ? false : true,
      'isDelayed': false,
      'thereIsReturn': false,
      if (widget.type == 'مرتجع') ...{
        'originalInvoiceId': widget.state.originalInvoiceId,
        'originalInvoiceNumber': widget.state.originalInvoiceNumber,
        'type': 'مرتجع ${state.returnType}',
        'returnSummary': {
          'totalBeforeReturn': widget.totalBeforeReturn,
          'totalPaidInstallments': widget.totalPaidInstallments,
          // قيمة المرتجع المحاسبية قبل أي زيادة تمويلية.
          "total": widget.state.baseTotal,
          'netTotal': netTotal,
        },
      },
      if (widget.type == 'عرض سعر') 'isQuote': true,
    };
  }

  late String reInvoiceId = '';

  /// Saves the invoice, counter, stock, movements and return link atomically.
  /// The transaction prevents duplicate invoice numbers and concurrent returns.
  Future<void> saveInvoice() async {
    final firestore = FirebaseFirestore.instance;
    final invoicesRef = firestore.collection('invoices').doc(widget.groupId);
    final itemsCollection = invoicesRef.collection('items');
    final isEditing = widget.isEditMode && widget.invoice?.id != null;
    final invoiceDocRef = isEditing
        ? itemsCollection.doc(widget.invoice!.id)
        : itemsCollection.doc();
    reInvoiceId = invoiceDocRef.id;

    // [إصلاح M2 — تقرير المراجعة الثالثة] منع تعديل الكميات/البنود في
    // فاتورة بيع/شراء محفوظة: عمليات المخزون تُنفّذ عند الإنشاء فقط،
    // بينما يُعاد كتابة القيد عند التعديل — فأي تعديل كميات يخلق فرقاً
    // بين المخزون الفعلي وقيمة المخزون في الدفاتر. التعديل المقصود
    // للكميات: مرتجع، أو إلغاء الفاتورة وإعادة إصدارها. التعديل المسموح
    // للفاتورة المحفوظة: البيانات النصية (العميل/التاريخ/الملاحظات/طريقة الدفع).
    if (isEditing && (widget.type == 'بيع' || widget.type == 'شراء')) {
      final originalQty = <String, double>{};
      for (final it in widget.invoice!.items) {
        final id = (it.itemId ?? '').toString();
        if (id.isEmpty) continue;
        originalQty[id] = (originalQty[id] ?? 0) + it.quantity.abs();
      }
      final currentRows = widget.type == 'شراء'
          ? widget.itemsPurchase
          : widget.itemsSale;
      final currentQty = <String, double>{};
      for (final it in currentRows) {
        final id = (it['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final qty = ((it['quantity'] as num?)?.toDouble() ?? 0).abs();
        currentQty[id] = (currentQty[id] ?? 0) + qty;
      }
      final sameItems =
          originalQty.length == currentQty.length &&
          originalQty.entries.every(
            (e) => (currentQty[e.key] ?? -1) == e.value,
          );
      if (!sameItems) {
        throw StateError(
          tr(
            'لا يمكن تعديل كميات أو بنود فاتورة محفوظة — المخزون وقيدُها الأصلي مرتبطان بالكميات وقت الإصدار. '
            'استخدم مرتجعاً للإصلاح، أو ألغِ الفاتورة وأعد إصدارها بالكميات الصحيحة.',
          ),
        );
      }
    }

    // النظام المحاسبي: التحقق من التفعيل وجلب تكلفة الأصناف (COGS)
    // قبل المعاملة حتى لا تتأخر كتابة الفاتورة.
    // [إصلاح P0-1]: أي فشل في جلب التكلفة يُفشل الحفظ — لا يُبتلع —
    // لأن الفاتورة يجب أن تُرحّل بتكلفة صحيحة أو لا تُحفظ أصلاً.
    // [إصلاح P1 — تقرير المراجعة الثانية]: منع ترحيل فاتورة بيع فيها
    // أصناف مخزنية بتكلفة رسمية ناقصة (تُفشل الحفظ برسالة أسماء الأصناف)
    // — لا COGS ناقصة بعد اليوم.
    final accountingActive = await AccountingService.isInitializedSafe(
      widget.groupId,
    );
    // [إصلاح M3 — تقرير المراجعة الشاملة] الفاتورة المرحّلة مقفلة
    // مالياً (تفرضه القواعد): التعديل يُمنع هنا برسالة واضحة قبل أن
    // ترفضه القواعد — التصحيح بمرتجع أو إلغاء بقيد عكسي وإعادة إصدار.
    if (isEditing) {
      final posted = await AccountingService.isInvoicePosted(
        widget.groupId,
        widget.invoice!.id ?? '',
      );
      if (posted) {
        throw StateError(
          tr(
            'لا يمكن تعديل فاتورة مرحّلة إلى النظام المحاسبي — قيدها مرتبط '
            'بالتاريخ المالي. أصدِر مرتجعاً للتصحيح، أو ألغِ الفاتورة بقيد '
            'عكسي وأعد إصدارها.',
          ),
        );
      }
    }
    Map<String, double> itemCosts = const {};
    ItemCostDetails? itemCostDetails;
    if (accountingActive) {
      final draftData = buildInvoiceData(reInvoiceId, invoiceNumber: '');
      final details = await AccountingService.fetchItemCostDetails(
        widget.groupId,
        draftData,
      );
      // منع صريح لترحيل بضاعة بتكلفة ناقصة (فشل مبكر برسالة واضحة)
      AccountingService.assertAllInventoryItemsHaveCosts(draftData, details);
      itemCosts = details.costs;
      itemCostDetails = details;
    }

    await firestore.runTransaction((transaction) async {
      final mainSnapshot = await transaction.get(invoicesRef);
      final currentNumber =
          (mainSnapshot.data()?['lastInvoiceNumber'] as num?)?.toInt() ??
          widget.state.lastInvoiceNumber;
      final nextNumber = currentNumber + 1;
      final generatedNumber = isEditing
          ? widget.invoice!.invoiceNumber
          : widget.type != 'مرتجع'
          ? '${_getTitleEnglish(widget.type)}-${DateTime.now().year}-$nextNumber'
          : 'return-${widget.state.originalInvoiceNumber ?? ''}';
      widget.state.generatedInvoiceNumber = generatedNumber;

      DocumentSnapshot<Map<String, dynamic>>? originalSnapshot;
      Map<String, dynamic>? originalData;
      final returnedById = <String, double>{};
      // [إصلاح P0-1 — مراجعة Servexia] تكلفة الوحدة كما ثُبّتت على
      // أسطر الفاتورة الأصلية وقت البيع — يعتمد عليها قيد المرتجع
      // لعكس COGS بتكلفة البيع الأصلية لا بتكلفة المخزون الحالية.
      final originalUnitCosts = <String, double>{};
      final originalRef =
          widget.type == 'مرتجع' &&
              widget.state.originalInvoiceId != null &&
              widget.state.originalInvoiceId!.isNotEmpty
          ? itemsCollection.doc(widget.state.originalInvoiceId)
          : null;
      if (originalRef != null) {
        originalSnapshot = await transaction.get(originalRef);
        if (!originalSnapshot.exists) {
          throw StateError('الفاتورة الأصلية غير موجودة.');
        }
        originalData = originalSnapshot.data();
        // يسمح بمرتجع جزئي؛ يتم التحقق من المتبقي لكل itemId
        // [حالة قبول 4] عبر دالة نقية مشتركة مع الاختبارات
        // (validateReturnQuantities في AccountingService).

        final originalItems = (originalData?['items'] as List<dynamic>? ?? [])
            .whereType<Map>()
            .map((raw) => Map<String, dynamic>.from(raw))
            .toList();
        final previousReturned =
            originalData?['returnedQuantities'] as Map<String, dynamic>? ?? {};
        final returnedBefore = <String, double>{};
        for (final entry in previousReturned.entries) {
          returnedBefore[entry.key] = (entry.value as num?)?.toDouble() ?? 0.0;
        }
        // استدعاء الدالة النقية: ترمي عند تجاوز الكمية المتبقية
        returnedById.addAll(
          AccountingService.validateReturnQuantities(
            originalItems: originalItems,
            previouslyReturned: returnedBefore,
            requestedReturns: state.returnItems
                .map((raw) => Map<String, dynamic>.from(raw))
                .toList(),
          ),
        );
        // [إصلاح P0-1] وراثة unitCost من أسطر الفاتورة الأصلية
        for (final raw in originalItems) {
          final oid = (raw['itemId'] ?? '').toString();
          final ouc = (raw['unitCost'] as num?)?.toDouble() ?? 0;
          if (oid.isNotEmpty && ouc > 0) {
            originalUnitCosts[oid] = ouc;
          }
        }
      }

      // All reads must happen before any transaction.set/update.
      // [إصلاح M1 — تقرير المراجعة الثالثة] لقطات المخزون تُحفظ هنا
      // (قراءة داخل المعاملة) وتُمرر لحركة المخزون لحساب المتوسط
      // المرجّح وتفحص الكميات السالبة عند إلغاء الشراء [إصلاح L1].
      final stockSnapshots = <String, Map<String, dynamic>>{};
      if (!isEditing && (widget.type == 'بيع' || widget.type == 'شراء')) {
        final stockItems = widget.type == 'شراء'
            ? widget.itemsPurchase
            : widget.itemsSale;
        for (final item in stockItems) {
          final itemId = (item['id'] ?? '').toString();
          final isNewPurchase =
              widget.type == 'شراء' && item['isNewlyAdded'] == true;
          if (itemId.isEmpty && !isNewPurchase) {
            throw StateError(
              trParams('الصنف {name} لا يحتوي على معرف مخزون.', {
                'name': item['name'] ?? '',
              }),
            );
          }
          if (itemId.isEmpty) continue;
          final stockRef = firestore
              .collection('inventory')
              .doc(widget.groupId)
              .collection('items')
              .doc(itemId);
          final stockSnapshot = await transaction.get(stockRef);
          if (!stockSnapshot.exists && !isNewPurchase) {
            throw StateError(
              trParams('الصنف {name} غير موجود في المخزون.', {
                'name': item['name'] ?? '',
              }),
            );
          }
          if (stockSnapshot.exists) {
            stockSnapshots[itemId] = stockSnapshot.data()!;
          }
          final requested = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
          final available =
              (stockSnapshot.data()?['quantity'] as num?)?.toDouble() ?? 0;
          if (widget.type == 'بيع' && available < requested) {
            throw StateError(
              trParams('الكمية المتاحة من {name} هي {qty} فقط.', {
                'name': item['name'] ?? '',
                'qty': available.toStringAsFixed(2),
              }),
            );
          }
        }
      }
      if (!isEditing && widget.type == 'مرتجع') {
        for (final item in state.returnItems) {
          final itemId = (item['id'] ?? '').toString();
          if (itemId.isEmpty) {
            throw StateError('لا يمكن تنفيذ المرتجع بدون itemId للصنف.');
          }
          final stockRef = firestore
              .collection('inventory')
              .doc(widget.groupId)
              .collection('items')
              .doc(itemId);
          final stockSnapshot = await transaction.get(stockRef);
          if (!stockSnapshot.exists) {
            throw StateError('صنف المرتجع غير موجود في المخزون.');
          }
          final requested = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
          final available =
              (stockSnapshot.data()?['quantity'] as num?)?.toDouble() ?? 0;
          if (state.returnType == 'شراء' && available < requested) {
            throw StateError('لا يمكن إرجاع كمية أكبر من المخزون المتاح.');
          }
        }
      }

      final dataFinal = buildInvoiceData(
        reInvoiceId,
        invoiceNumber: generatedNumber,
      );
      // [إصلاح P0-1 — مراجعة Servexia] المرتجع لا يحمل جدول أقساط —
      // الأقساط تخص الفاتورة الأصلية فقط (انظر _selectOriginalInvoice).
      if (state.selectedPaymentMethod != 'كاش' &&
          widget.type != 'مرتجع') {
        for (int i = 0; i < widget.state.paymentScheduleData.length; i++) {
          final payment = widget.state.paymentScheduleData[i];
          dataFinal['payment${i + 1}'] = {
            'type': payment['type'],
            'value': payment['value'],
            'date': (payment['date'] as DateTime).toIso8601String(),
            'status': payment['status'],
          };
        }
      }

      // [إصلاح M1 — تقرير المراجعة الثالثة] تثبيت تكلفة الوحدة على
      // سطر الفاتورة وقت الحفظ (unitCost): فاتورة البيع/المرتجع تخزن
      // تكلفة الصنف الرسمية الحالية، وفاتورة الشراء تخزن تكلفة الشراء
      // المدخلة — فلا يتغير COGS التاريخي لاحقاً عند تغير تكلفة الصنف
      // بالمتوسط المرجح، وتُقرأ computeCogs من السطر أولاً.
      if (widget.type == 'بيع' ||
          widget.type == 'مرتجع' ||
          widget.type == 'شراء') {
        final invoiceItems = (dataFinal['items'] as List<dynamic>? ?? [])
            .toList();
        final itemsWithCost = <Map<String, dynamic>>[];
        for (final raw in invoiceItems) {
          final item = Map<String, dynamic>.from(raw as Map);
          final lineId = (item['itemId'] ?? '').toString();
          if (widget.type == 'شراء') {
            final purchaseCost = AccountingService.round2(
              ((item['cost'] as num?)?.toDouble() ??
                  (item['coast'] as num?)?.toDouble() ??
                  0.0),
            );
            if (purchaseCost > 0) item['unitCost'] = purchaseCost;
          } else if (widget.type == 'مرتجع') {
            // [إصلاح P0-1 — مراجعة Servexia] سطر المرتجع يورّث تكلفة
            // الوحدة من سطر الفاتورة الأصلية أولاً (عكس COGS بتكلفة
            // البيع الأصلية) — وإن غابت (فواتير قديمة قبل تثبيت
            // unitCost) نرجع لتكلفة المخزون الحالية كما كان.
            final inherited = originalUnitCosts[lineId];
            final unitCost = (inherited != null && inherited > 0)
                ? inherited
                : itemCosts[lineId];
            if (unitCost != null && unitCost > 0) {
              item['unitCost'] = AccountingService.round2(unitCost);
            }
          } else {
            final unitCost = itemCosts[lineId];
            if (unitCost != null && unitCost > 0) {
              item['unitCost'] = AccountingService.round2(unitCost);
            }
          }
          itemsWithCost.add(item);
        }
        dataFinal['items'] = itemsWithCost;
      }

      // النظام المحاسبي: ترحيل القيد داخل نفس معاملة الفاتورة.
      // [إصلاح P0-1 — ذرية كاملة]: فشل بناء/كتابة القيد أو كون تاريخ
      // الفاتورة على فترة مقفلة يُفشل معاملة الفاتورة وحركة المخزون
      // بالكامل — لا فاتورة بلا قيد بعد اليوم. الفواتير بلا قيد تُكتشف
      // فقط للبيانات التاريخية القديمة عبر شاشة "فحص الاتساق".
      //
      // [إصلاح N2 — تقرير v3 Update]: يجب استدعاء الترحيل **قبل أول
      // كتابة في المعاملة** — الدالة تقرأ القيد القديم (عند التعديل)
      // وسجل الإقفالات، والقراءة بعد أي كتابة تُرفض على الويب.
      if (accountingActive) {
        await AccountingService.postInvoiceEntryInTransaction(
          transaction,
          groupId: widget.groupId,
          invoiceId: reInvoiceId,
          invoiceData: dataFinal,
          itemCosts: itemCosts,
          itemCostDetails: itemCostDetails,
        );
      }

      transaction.set(invoiceDocRef, dataFinal);
      if (!isEditing) {
        transaction.set(invoicesRef, {
          'lastInvoiceNumber': nextNumber,
        }, SetOptions(merge: true));
      }

      if (originalRef != null && !isEditing) {
        transaction.update(originalRef, {
          'thereIsReturn': true,
          'returnedQuantities': returnedById,
          'returnIds': FieldValue.arrayUnion([reInvoiceId]),
        });
      }
      if (widget.orderId != '' && !isEditing) {
        final orderRef = firestore
            .collection('store_orders')
            .doc(widget.groupId)
            .collection('items')
            .doc(widget.orderId);
        transaction.update(orderRef, {'linkedInvoiceId': reInvoiceId});
      }

      if (!isEditing && (widget.type == 'بيع' || widget.type == 'شراء')) {
        _queueStockOperations(
          transaction,
          firestore,
          generatedNumber,
          stockSnapshots,
        );
      } else if (!isEditing && widget.type == 'مرتجع') {
        _queueReturnStockOperations(transaction, firestore, generatedNumber);
      }
      if (!isEditing) widget.state.lastInvoiceNumber = nextNumber;
    });
  }

  /// حركة المخزون داخل معاملة الفاتورة.
  ///
  /// [إصلاح M1 — تقرير المراجعة الثالثة] فاتورة الشراء لصنف موجود
  /// **تُحدّث تكلفة الصنف بمتوسط مرجح متحرك** داخل المعاملة نفسها:
  ///   التكلفة الجديدة = (الكمية القديمة × التكلفة القديمة + كمية الشراء × تكلفة الشراء) ÷ الكمية الكلية
  /// — بدل ترك التكلفة ثابتة مهما تغيرت أسعار الشراء، فتنحرف تكلفة
  /// المبيعات وهامش الربح. الأصناف الجديدة تُنشأ بتكلفة الشراء المدخلة.
  /// [stockSnapshots] بيانات الصنف المقروءة داخل المعاملة في خطوة
  /// التحقق أعلاه (لا قراءات جديدة بعد الكتابات).
  void _queueStockOperations(
    Transaction transaction,
    FirebaseFirestore firestore,
    String invoiceNumber,
    Map<String, Map<String, dynamic>> stockSnapshots,
  ) {
    final items = widget.type == 'شراء'
        ? widget.itemsPurchase
        : widget.itemsSale;
    for (final item in items) {
      final itemId = (item['id'] ?? '').toString();
      if (itemId.isEmpty) continue;
      final ref = firestore
          .collection('inventory')
          .doc(widget.groupId)
          .collection('items')
          .doc(itemId);
      final quantity = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
      if (widget.type == 'شراء' && item['isNewlyAdded'] == true) {
        transaction.set(ref, {
          'name': item['name'] ?? '',
          'sku': item['sku'] ?? '',
          'unit': item['unit'] ?? '',
          'location': item['location'] ?? '',
          'notes': item['notes'] ?? '',
          'createdAt': FieldValue.serverTimestamp(),
          'deleted': false,
          'price': item['price'] ?? 0.0,
          'cost':
              item['cost'] ??
              item['coast'] ??
              0.0, // [إصلاح P1-7] التكلفة الرسمية
          'coast':
              item['coast'] ?? item['cost'] ?? 0.0, // توافق مع الحقل القديم
          'isInStore': false,
          'quantity': FieldValue.increment(quantity),
          'isNewlyAdded': false,
        }, SetOptions(merge: true));
      } else if (widget.type == 'شراء') {
        // [إصلاح M1] متوسط مرجح متحرك لتكلفة الصنف بعد الشراء
        final snapshot = stockSnapshots[itemId] ?? const {};
        final oldQty = (snapshot['quantity'] as num?)?.toDouble() ?? 0.0;
        final oldCost =
            (snapshot['cost'] as num?)?.toDouble() ??
            (snapshot['coast'] as num?)?.toDouble() ??
            0.0;
        final purchaseCost =
            (item['cost'] as num?)?.toDouble() ??
            (item['coast'] as num?)?.toDouble() ??
            0.0;
        final totalQty = oldQty + quantity;
        if (totalQty > 0 && purchaseCost > 0) {
          final weightedCost = AccountingService.round2(
            ((oldQty * oldCost) + (quantity * purchaseCost)) / totalQty,
          );
          transaction.update(ref, {
            'quantity': FieldValue.increment(quantity),
            'cost': weightedCost, // المتوسط المرجح الجديد
            'coast': weightedCost, // توافق مع الحقل القديم
          });
        } else {
          transaction.update(ref, {'quantity': FieldValue.increment(quantity)});
        }
      } else {
        transaction.update(ref, {'quantity': FieldValue.increment(-quantity)});
      }
      transaction.set(ref.collection('movements').doc(), {
        'type': widget.type == 'شراء' ? 'in' : 'out',
        'qty': quantity,
        'unit': item['unit'] ?? 'unit',
        'note': widget.type == 'شراء'
            ? trParams('تمت الإضافة عن طريق فاتورة الشراء رقم {p1}', {
                'p1': invoiceNumber,
              })
            : 'تم الصرف عن طريق فاتورة البيع رقم $invoiceNumber',
        'createdBy': widget.invoiceCreatorName,
        'createdAt': FieldValue.serverTimestamp(),
        'invoiceId': reInvoiceId,
      });
    }
  }

  void _queueReturnStockOperations(
    Transaction transaction,
    FirebaseFirestore firestore,
    String invoiceNumber,
  ) {
    for (final item in state.returnItems) {
      final itemId = (item['id'] ?? '').toString();
      if (itemId.isEmpty) continue;
      final ref = firestore
          .collection('inventory')
          .doc(widget.groupId)
          .collection('items')
          .doc(itemId);
      final quantity = ((item['quantity'] as num?)?.toDouble() ?? 0).abs();
      final delta = state.returnType == 'شراء' ? -quantity : quantity;
      transaction.update(ref, {'quantity': FieldValue.increment(delta)});
      transaction.set(ref.collection('movements').doc(), {
        'type': state.returnType == 'شراء' ? 'out' : 'in',
        'qty': quantity,
        'unit': item['unit'] ?? 'unit',
        'note': 'تم تنفيذ المرتجع رقم $invoiceNumber',
        'createdBy': widget.invoiceCreatorName,
        'createdAt': FieldValue.serverTimestamp(),
        'invoiceId': reInvoiceId,
      });
    }
  }

  /// Get customer label based on invoice type
  String _getCustomerLabel() {
    switch (widget.type) {
      case 'شراء':
        return tr('اسم المورد');
      case 'صيانة':
        return tr('اسم العميل');
      default:
        return tr('اسم العميل');
    }
  }

  /// Add maintenance item dialog
  void _addMaintenanceItem() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          tr('إضافة بند صيانة'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: state.maintenanceDescController,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('وصف البند'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: state.maintenancePriceController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('السعر'),
                // suffixText: 'ج.م',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () {
              if (state.maintenanceDescController.text.isNotEmpty &&
                  state.maintenancePriceController.text.isNotEmpty) {
                setState(() {
                  state.maintenanceItems.add({
                    'name': state.maintenanceDescController.text,
                    'price':
                        double.tryParse(
                          state.maintenancePriceController.text,
                        ) ??
                        0,
                    'quantity': 1,
                  });
                  state.maintenanceDescController.clear();
                  state.maintenancePriceController.clear();
                  _calculateTotals();
                });
                Navigator.pop(context);
              }
            },
            child: Text(tr('إضافة')),
          ),
        ],
      ),
    );
  }

  /// Show dialog for manual item entry
  void _showManualItemDialog() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          tr('إضافة صنف يدوي'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('اسم الصنف'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('السعر'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                labelText: tr('الكمية'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () {
              if (nameCtrl.text.isNotEmpty && priceCtrl.text.isNotEmpty) {
                setState(() {
                  widget.itemsSale.add({
                    'name': nameCtrl.text,
                    'price': double.tryParse(priceCtrl.text) ?? 0,
                    'quantity': double.tryParse(qtyCtrl.text) ?? 1.0,
                    'isManual': true,
                  });
                  _calculateTotals();
                });
                Navigator.pop(context);
              }
            },
            child: Text(tr('إضافة')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.state.loading
        ? const Center(
            child: CircularProgressIndicator(
              strokeWidth: 4,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
            ),
          )
        : Directionality(
            textDirection: LocaleController.instance.direction,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHeader(),
                          const SizedBox(height: 20),
                          _buildInvoiceInfo(),
                          const Divider(height: 32),
                          _buildCustomerSection(),
                          const Divider(height: 32),
                          _buildItemsSection(),
                          const Divider(height: 32),
                          _buildTotalsSection(),
                          const Divider(height: 32),
                          if (widget.type == 'مرتجع') _buildTable(),
                          const Divider(height: 32),
                          if (widget.type == 'بيع' ||
                              widget.type == 'شراء' ||
                              widget.type == 'مرتجع')
                            _buildPaymentMethod(),

                          if ((state.selectedPaymentMethod == 'آجل' ||
                                  state.selectedPaymentMethod == 'تقسيط') &&
                              widget.type != 'عرض سعر' &&
                              widget.type != 'مرتجع') ...[
                            _buildDuePaymentsSection(),
                            const SizedBox(height: 20),
                          ],

                          _buildNotesSection(),
                          const SizedBox(height: 24),
                          _buildSaveButton(),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          );
  }

  // ─── UI BUILDERS ───

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: widget.invoiceType.color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            widget.invoiceType.icon,
            color: widget.invoiceType.color,
            size: 28,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.type != 'مرتجع'
                    ? widget.invoiceType.title
                    : 'return-${widget.state.originalInvoiceNumber ?? ''}',
                style: const TextStyle(
                  // fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                widget.type != 'مرتجع'
                    ? '${_getTitleEnglish(widget.type)}-${DateTime.now().year}-${widget.state.lastInvoiceNumber + 1}'
                    : '',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: _resetInvoice,
          icon: const Icon(Icons.refresh, color: AppColors.danger),
          tooltip: tr('إعادة تعيين'),
        ),
      ],
    );
  }

  Widget _buildInvoiceInfo() {
    final formattedDate =
        '${widget.state.selectedDate.year}-'
        '${widget.state.selectedDate.month.toString().padLeft(2, '0')}-'
        '${widget.state.selectedDate.day.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildInfoItem(
              icon: Icons.calendar_today_outlined,
              label: tr('التاريخ'),
              value: formattedDate,
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: widget.state.selectedDate,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                  builder: (context, child) => Theme(
                    data: Theme.of(context).copyWith(
                      colorScheme: const ColorScheme.light(
                        primary: AppColors.primary,
                      ),
                    ),
                    child: child!,
                  ),
                );
                if (picked != null) {
                  setState(() => widget.state.selectedDate = picked);
                }
              },
            ),
          ),
          Container(
            height: 40,
            width: 1,
            color: AppColors.divider,
            margin: const EdgeInsets.symmetric(horizontal: 16),
          ),
          Expanded(
            child: _buildInfoItem(
              icon: Icons.numbers_outlined,
              label: tr('رقم الفاتورة'),
              value: '${widget.state.lastInvoiceNumber + 1}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem({
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentMethod() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('طريقة الدفع'),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: paymentMethods.map((method) {
              final isSelected = state.selectedPaymentMethod == method;
              return Expanded(
                child: InkWell(
                  onTap: () => setState(() {
                    widget.state.resetPaymentSchedule();
                    _resetInstallmentInputs();
                    state.selectedPaymentMethod = method;
                    // Reset payment schedule for new method
                    widget.state.paymentScheduleData = [
                      {
                        "type": "مدفوع",
                        "value": 0.0,
                        'valuePicked': false,
                        "date": DateTime.now(),
                        'datePicked': false,
                        "status": "تم",
                      },
                      {
                        "type": state.selectedPaymentMethod == 'آجل'
                            ? tr('مستحق')
                            : tr('قسط 1'),
                        "value": 0.0,
                        "valuePicked": false,
                        "date": DateTime.now().add(const Duration(days: 30)),
                        'datePicked': false,
                        "status": "!",
                      },
                    ];
                  }),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      method,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : AppColors.textPrimary,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildCustomerSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _getCustomerLabel(),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            if (widget.type != 'مرتجع')
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => CustomersSuppliers(
                        groupId: widget.groupId,
                        itemsSale: widget.itemsSale.isEmpty
                            ? []
                            : widget.itemsSale,
                        itemsPruchase: widget.itemsPurchase.isEmpty
                            ? []
                            : widget.itemsPurchase,
                        isFromInvoice: true,
                        invoiceType: widget.type,
                        isEditMode: widget.isEditMode,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.people_outline, size: 18),
                label: Text(tr('اختيار من القائمة')),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _buildTextField(
          controller: state.nameController,
          label: tr('الاسم'),
          icon: Icons.person_outline,
        ),
        const SizedBox(height: 12),
        _buildTextField(
          controller: state.phoneController,
          label: tr('رقم الهاتف'),
          icon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 12),
        _buildTextField(
          controller: state.addressController,
          label: tr('العنوان'),
          icon: Icons.location_on_outlined,
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      enabled: widget.type != 'مرتجع',
      keyboardType: keyboardType,
      textAlign: TextAlign.right,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppColors.textSecondary, size: 20),
      ),
    );
  }

  Widget _buildItemsSection() {
    final items = _currentItems;
    final bool isMaintenance = widget.type == 'صيانة';
    final bool isQuote = widget.type == 'عرض سعر';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isMaintenance
                  ? tr('بنود الصيانة')
                  : widget.type == 'مرتجع'
                  ? tr('الأصناف المرتجعة')
                  : tr('الأصناف'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: widget.type == 'مرتجع'
                    ? Colors.red
                    : AppColors.textPrimary,
              ),
            ),
            if (items.isNotEmpty)
              Text(
                '${items.length} ${isMaintenance ? 'بند' : 'صنف'}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
        if (items.isNotEmpty)
          Text(
            tr('اسحب لليمين لحذف البند'),
            style: const TextStyle(
              color: Color.fromARGB(255, 129, 36, 52),
              fontSize: 12,
            ),
          ),
        const SizedBox(height: 12),

        if (items.isEmpty)
          _buildEmptyItemsState(isMaintenance)
        else
          _buildItemsList(items, isMaintenance),

        const SizedBox(height: 12),
        if (widget.type != 'مرتجع') _buildAddItemButton(isMaintenance, isQuote),
      ],
    );
  }

  Widget _buildEmptyItemsState(bool isMaintenance) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border, style: BorderStyle.solid),
        ),
        child: Column(
          children: [
            Icon(
              isMaintenance ? Icons.build_outlined : Icons.inventory_2_outlined,
              size: 48,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              isMaintenance ? tr('لا توجد بنود صيانة') : tr('لا توجد أصناف'),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              isMaintenance
                  ? tr('أضف بنود الصيانة')
                  : tr('أضف أصناف من المخزن'),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemsList(List<Map> items, bool isMaintenance) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = items[index];
        final quantity = (item['quantity'] ?? 0).abs();
        final price = item['price'] ?? 0;
        final total = quantity * price;
        final bool isReturn =
            item['isReturn'] == true || (item['quantity'] ?? 0) < 0;
        // [إصلاح M2] بنود فاتورة بيع/شراء محفوظة لا تُحذف ولا تُعدّل —
        // كمياتها مرتبطة بحركة المخزون وقيودها الأصلي
        final bool lockItemRows =
            widget.isEditMode &&
            widget.invoice?.id != null &&
            !isMaintenance &&
            (widget.type == 'بيع' || widget.type == 'شراء') &&
            (item['id'] ?? '').toString().isNotEmpty;

        return Dismissible(
          key: ValueKey(
            '${widget.type}_${item['id'] ?? 'manual'}_${index}_${item.hashCode}',
          ),
          direction: lockItemRows
              ? DismissDirection.none
              : DismissDirection.endToStart,
          background: Container(
            color: AppColors.danger,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 16),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          onDismissed: (_) {
            setState(() {
              if (isMaintenance) {
                state.maintenanceItems.removeAt(index);
              } else if (widget.type == 'شراء') {
                widget.itemsPurchase.removeAt(index);
              } else if (widget.type == 'مرتجع') {
                state.returnItems.removeAt(index);
              } else {
                widget.itemsSale.removeAt(index);
              }
              _calculateTotals();
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isReturn
                        ? AppColors.danger.withValues(alpha: 0.1)
                        : AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isMaintenance
                        ? Icons.build_outlined
                        : Icons.inventory_2_outlined,
                    color: isReturn ? AppColors.danger : AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['name'] ?? tr('بند غير معروف'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      if (!isMaintenance)
                        Text(
                          '$quantity × ${price.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  total.toStringAsFixed(2),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: isReturn ? AppColors.danger : AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAddItemButton(bool isMaintenance, bool isQuote) {
    // [إصلاح M2 — تقرير المراجعة الثالثة] لا إضافة بنود جديدة لفاتورة
    // بيع/شراء محفوظة — إضافة/حذف بنود يغيّر الكميات المرتبطة بالمخزون
    // والقيد الأصلي. التصحيح بمرتجع أو إلغاء وإعادة إصدار.
    if (widget.isEditMode &&
        widget.invoice?.id != null &&
        !isMaintenance &&
        (widget.type == 'بيع' || widget.type == 'شراء')) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFF59E0B)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              color: Color(0xFFB45309),
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr(
                  'بنود الفاتورة المحفوظة مُقفلة — لتصحيح الكميات استخدم مرتجعاً أو ألغِ الفاتورة وأعد إصدارها',
                ),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF92400E),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (isMaintenance) {
      return OutlinedButton.icon(
        onPressed: _addMaintenanceItem,
        icon: const Icon(Icons.add_circle_outline),
        label: Text(tr('إضافة بند صيانة')),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 48),
        ),
      );
    }

    if (isQuote) {
      return Column(
        children: [
          OutlinedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StoreScreen(
                    groupId: widget.groupId,
                    isFromInvoice: true,
                    deletedItems: widget.state.total == 0.0,
                    invoiceType: widget.type,
                    customerId: widget.customerId,
                    isEditMode: widget.isEditMode,
                    customerName: widget.name,
                    customerPhone: widget.phone,
                    customerAddress: widget.address,
                    isFromConstCustomers: widget.isFromConstCustomers,
                    isFromWorkSpace: widget.isFromWorkSpace,
                    itemsPurchase: widget.itemsPurchase,
                    itemsSale: widget.itemsSale,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.warehouse_outlined),
            label: Text(tr('اختيار من المخزن')),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _showManualItemDialog,
            icon: const Icon(Icons.edit_note),
            label: Text(tr('إضافة صنف يدوي')),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
          ),
        ],
      );
    }

    return OutlinedButton.icon(
      onPressed: widget.type == 'بيع'
          ? () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StoreScreen(
                    groupId: widget.groupId,
                    isFromInvoice: true,
                    deletedItems: widget.state.total == 0.0,
                    invoiceType: widget.type,
                    customerId: widget.customerId,
                    isEditMode: widget.isEditMode,
                    customerName: widget.name,
                    customerPhone: widget.phone,
                    customerAddress: widget.address,
                    isFromConstCustomers: widget.isFromConstCustomers,
                    isFromWorkSpace: widget.isFromWorkSpace,
                    itemsPurchase: widget.itemsPurchase,
                    itemsSale: widget.itemsSale,
                  ),
                ),
              );
            }
          : () async {
              await AwesomeDialog(
                dialogType: DialogType.question,
                context: context,
                title: tr('إضـــافة صنف'),
                btnOkText: tr('صنف مخزني'),
                btnCancelText: tr('صنف جديد'),
                btnOkColor: Colors.blueGrey,
                btnCancelColor: const Color.fromARGB(255, 8, 73, 126),
                btnOkOnPress: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StoreScreen(
                        groupId: widget.groupId,
                        isFromInvoice: true,
                        deletedItems: widget.state.total == 0.0,
                        invoiceType: widget.type,
                        customerId: widget.customerId,
                        isEditMode: widget.isEditMode,
                        customerName: widget.name,
                        customerPhone: widget.phone,
                        customerAddress: widget.address,
                        isFromConstCustomers: widget.isFromConstCustomers,
                        isFromWorkSpace: widget.isFromWorkSpace,
                        itemsPurchase: widget.itemsPurchase,
                        itemsSale: widget.itemsSale,
                      ),
                    ),
                  );
                },
                btnCancelOnPress: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AddInventoryItemScreen(
                        groupId: widget.groupId,
                        invoiceType: widget.type,
                        isFromInvoice: true,
                        customerId: widget.customerId,
                        isEditMode: widget.isEditMode,
                        itemsPurchase: widget.itemsPurchase,
                        itemsSale: widget.itemsSale,
                        customerName: widget.name,
                        customerPhone: widget.phone,
                        customerAddress: widget.address,
                        isFromConstCustomers: widget.isFromConstCustomers,
                        isFromWorkSpace: widget.isFromWorkSpace,
                        isFromWarehouseScreen: false,
                      ),
                    ),
                  );
                },
              ).show();
            },
      icon: const Icon(Icons.add_circle_outline),
      label: Text(
        widget.type == 'بيع'
            ? tr('إختيـــار صنف من المخزن')
            : tr('إضـــافة صنف'),
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 48),
      ),
    );
  }

  Widget _buildTotalsSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          if (widget.state.showDiscount || widget.state.showTax)
            _buildTotalRow(tr('المجموع الفرعي'), widget.state.priceSumItems),
          const SizedBox(height: 8),
          if (widget.state.showDiscount)
            _buildEditableTotalRow(
              label: tr('الخصم'),
              controller: state.discountController,
              suffix: '%',
              calculatedValue: widget.state.discountValue,
              color: Colors.redAccent,
              onEdit: () => widget.type != 'مرتجع'
                  ? _showEditDialog(
                      title: tr('تعديل نسبة الخصم'),
                      label: tr('نسبة الخصم'),
                      controller: state.discountController,
                      keyboardType: TextInputType.number,
                      suffix: '%',
                      onSave: _calculateTotals,
                    )
                  : null,
            ),
          const SizedBox(height: 8),
          if (widget.state.showTax)
            _buildEditableTotalRow(
              label: tr('الضريبة'),
              controller: state.taxController,
              suffix: '%',
              calculatedValue: widget.state.taxValue,
              color: Colors.black,
              onEdit: () => widget.type != 'مرتجع'
                  ? _showEditDialog(
                      title: tr('تعديل نسبة الضريبة'),
                      label: tr('نسبة الضريبة'),
                      controller: state.taxController,
                      keyboardType: TextInputType.number,
                      suffix: '%',
                      onSave: _calculateTotals,
                    )
                  : null,
            ),
          if (widget.state.showDiscount || widget.state.showTax)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(),
            ),
          _buildTotalRow(
            tr('الإجمالي الكلي'),
            widget.state.total,
            isTotal: true,
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildTotalRow(
    String label,
    double value, {
    bool isTotal = false,
    Color? color,
  }) {
    // FIX: Use post-frame callback safely with mounted check
    if (widget.state.reCalculate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _calculateTotals());
        }
      });
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isTotal ? 16 : 14,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
            color: isTotal
                ? (color ?? AppColors.textPrimary)
                : AppColors.textSecondary,
          ),
        ),
        Text(
          value.toStringAsFixed(2),
          style: TextStyle(
            fontSize: isTotal ? 20 : 15,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
            color: isTotal
                ? (color ?? AppColors.textPrimary)
                : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildTable() {
    return Table(
      border: TableBorder.all(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(12),
      ),
      columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(1.5)},
      children: [
        // عنوان الجدول
        TableRow(
          decoration: BoxDecoration(color: Colors.blue.shade50),
          children: [
            _tableCell(tr('البيان'), isHeader: true),
            _tableCell(tr('القيمة'), isHeader: true),
          ],
        ),

        // الإجمالي الأصلي
        TableRow(
          children: [
            _tableCell(tr('إجمالي الفاتورة الأصلية')),
            _tableCell('${widget.totalBeforeReturn} ', color: Colors.green),
          ],
        ),
        // إجمالي المدفوع في الفاتورة الأصلية
        TableRow(
          children: [
            _tableCell(tr('إجمالي المدفوع في الفاتورة الأصلية')),
            _tableCell('${widget.totalPaidInstallments} ', color: Colors.red),
          ],
        ),
        // إجمالي المرتجع
        TableRow(
          children: [
            _tableCell(tr('إجمالي المرتجع')),
            _tableCell('${widget.state.total} ', color: Colors.red),
          ],
        ),

        // الصافي بعد المرتجع
        TableRow(
          decoration: BoxDecoration(color: Colors.green.shade50),
          children: [
            _tableCell(tr('الصافي بعد المرتجع'), isBold: true),
            _tableCell(
              '$netTotal ',
              isBold: true,
              color: netTotal < 0.0
                  ? const Color.fromARGB(255, 175, 28, 112)
                  : const Color.fromARGB(255, 6, 88, 9),
            ),
          ],
        ),
      ],
    );
  }

  Widget _tableCell(
    String text, {
    bool isHeader = false,
    bool isBold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: isHeader ? 16 : 14,
          fontWeight: isHeader || isBold ? FontWeight.bold : FontWeight.w500,
          color: color ?? Colors.black87,
        ),
      ),
    );
  }

  Widget _buildEditableTotalRow({
    required String label,
    required TextEditingController controller,
    required String suffix,
    required double calculatedValue,
    required VoidCallback? onEdit,
    required Color color,
  }) {
    return InkWell(
      onTap: onEdit,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${controller.text}%',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              calculatedValue.toStringAsFixed(2),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _resetInstallmentInputs() {
    state.installmentRateController.text = '0';
    state.downPaymentController.text = '0';
    state.numberOfInstallmentsController.text = '1';
    state.installmentPeriodController.text = '30';
    widget.state.installmentRate = 0.0;
    widget.state.downPaymentPercent = 0.0;
    widget.state.downPaymentAmount = 0.0;
    widget.state.numberOfInstallments = 1;
    widget.state.installmentPeriodDays = 30;
  }

  void _applyPaymentSchedule() {
    final rate = (double.tryParse(state.installmentRateController.text) ?? 0.0)
        .clamp(0.0, 200.0)
        .toDouble();
    final downAmount =
        (double.tryParse(state.downPaymentController.text) ?? 0.0)
            .clamp(0.0, widget.state.baseTotal)
            .toDouble();
    final count = (int.tryParse(state.numberOfInstallmentsController.text) ?? 1)
        .clamp(1, 120)
        .toInt();
    final period = (int.tryParse(state.installmentPeriodController.text) ?? 30)
        .clamp(1, 365)
        .toInt();

    state.installmentRateController.text = rate.toStringAsFixed(2);
    state.downPaymentController.text = downAmount.toStringAsFixed(2);
    state.numberOfInstallmentsController.text = count.toString();
    state.installmentPeriodController.text = period.toString();

    widget.state.installmentRate = rate.toDouble();
    widget.state.downPaymentAmount = downAmount;
    widget.state.downPaymentPercent = widget.state.baseTotal > 0
        ? (downAmount / widget.state.baseTotal) * 100
        : 0.0;
    widget.state.numberOfInstallments = count;
    widget.state.installmentPeriodDays = period;

    _calculateTotals();

    // الدفع الآجل = دفعة مستحقة واحدة، بينما التقسيط فقط ينشئ عدة أقساط.
    if (state.selectedPaymentMethod == 'آجل') {
      widget.state.downPaymentPercent = 0.0;
      widget.state.downPaymentValue = 0.0;
      widget.state.remainingAmount = widget.state.total;
      widget.state.numberOfInstallments = 1;
      widget.state.paymentScheduleData = [
        {
          "type": "مدفوع",
          "value": 0.0,
          "valuePicked": true,
          "date": widget.state.selectedDate,
          "datePicked": true,
          "status": "تم",
        },
        {
          "type": "مستحق",
          "value": widget.state.total,
          "valuePicked": true,
          "date": widget.state.selectedDate.add(
            Duration(days: widget.state.installmentPeriodDays),
          ),
          "datePicked": true,
          "status": "!",
        },
      ];
      widget.state.paymentIndexes = [0, 1];
      setState(() {});
      return;
    }

    final total = widget.state.total;
    // الدفعة المقدمة تُحسب من الإجمالي الأساسي، ثم تُضاف الزيادة
    // إلى الرصيد المتبقي فقط.
    final downValue = downAmount;
    final remaining = double.parse((total - downValue).toStringAsFixed(2));
    final each = double.parse((remaining / count).toStringAsFixed(2));

    widget.state.downPaymentValue = downValue;
    widget.state.remainingAmount = remaining;
    widget.state.paymentScheduleData = [
      {
        "type": "مدفوع",
        "value": downValue,
        "valuePicked": true,
        "date": widget.state.selectedDate,
        "datePicked": true,
        "status": "تم",
      },
      ...List.generate(count, (index) {
        final value = index == count - 1
            ? double.parse((remaining - each * (count - 1)).toStringAsFixed(2))
            : each;
        return {
          "type": "قسط ${index + 1}",
          "value": value,
          "valuePicked": true,
          "date": widget.state.selectedDate.add(
            Duration(days: period * (index + 1)),
          ),
          "datePicked": true,
          "status": "!",
        };
      }),
    ];
    widget.state.paymentIndexes = List<int>.generate(
      widget.state.paymentScheduleData.length,
      (i) => i,
    );
    setState(() {});
  }

  Widget _buildInstallmentField({
    required String label,
    required TextEditingController controller,
    required String suffix,
    required TextInputType keyboardType,
  }) {
    return Expanded(
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        textAlign: TextAlign.right,
        decoration: InputDecoration(labelText: label, suffixText: suffix),
        onTap: () {
          controller.selection = TextSelection(
            baseOffset: 0,
            extentOffset: controller.text.length,
          );
        },
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _buildPaymentCalculationSummary() {
    final base = widget.state.baseTotal;
    final fee = widget.state.installmentFee;
    final total = widget.state.total;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          _paymentSummaryRow(tr('الإجمالي الأساسي'), base),
          if (widget.state.downPaymentAmount > 0)
            _paymentSummaryRow(
              tr('الدفعة المقدمة'),
              widget.state.downPaymentAmount,
            ),
          if (fee > 0) _paymentSummaryRow(tr('قيمة الزيادة'), fee),
          const Divider(),
          _paymentSummaryRow(
            tr('الإجمالي النهائي المطلوب'),
            total,
            emphasize: true,
          ),
        ],
      ),
    );
  }

  Widget _paymentSummaryRow(
    String label,
    double value, {
    bool emphasize = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: emphasize ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            trParams('{p1} جنيه', {'p1': value.toStringAsFixed(2)}),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: emphasize ? AppColors.primary : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDuePaymentsSection() {
    final isInstallment = state.selectedPaymentMethod == 'تقسيط';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('جدولة المدفوعات'),
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        if (state.selectedPaymentMethod != 'كاش') ...[
          Row(
            children: [
              _buildInstallmentField(
                label: tr('نسبة الزيادة'),
                controller: state.installmentRateController,
                suffix: '%',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              if (isInstallment) ...[
                const SizedBox(width: 8),
                _buildInstallmentField(
                  label: tr('الدفعة المقدمة'),
                  controller: state.downPaymentController,
                  suffix: '',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (isInstallment)
            Row(
              children: [
                _buildInstallmentField(
                  label: tr('عدد الأقساط'),
                  controller: state.numberOfInstallmentsController,
                  suffix: tr('قسط'),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(width: 8),
                _buildInstallmentField(
                  label: tr('مدة القسط'),
                  controller: state.installmentPeriodController,
                  suffix: tr('يوم'),
                  keyboardType: TextInputType.number,
                ),
              ],
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _applyPaymentSchedule,
              icon: const Icon(Icons.autorenew_rounded, size: 21),
              label: Text(tr('تطبيق الإعدادات وإعادة حساب الأقساط')),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 2,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _buildPaymentCalculationSummary(),
          const SizedBox(height: 12),
        ],
        CustomPaymentsTable(
          total: widget.type == 'مرتجع' ? netTotal : widget.state.total,
          paymentScheduleData: widget.state.paymentScheduleData,
          paymentIndexes: widget.state.paymentIndexes,
          paymentMethod: state.selectedPaymentMethod,
          onDataChanged: () => setState(() {}),
        ),
      ],
    );
  }

  Widget _buildNotesSection() {
    return TextField(
      controller: state.notesController,
      maxLines: 3,
      textAlign: TextAlign.right,
      decoration: InputDecoration(
        labelText: tr('ملاحظات'),
        alignLabelWithHint: true,
        prefixIcon: Padding(
          padding: EdgeInsets.only(bottom: 48),
          child: Icon(Icons.notes_outlined),
        ),
      ),
    );
  }

  Widget _buildSaveButton() {
    final bool hasItems = widget.type == 'صيانة'
        ? state.maintenanceItems.isNotEmpty
        : (widget.itemsSale.isNotEmpty ||
              widget.itemsPurchase.isNotEmpty ||
              state.returnItems.isNotEmpty);

    final bool isValid =
        hasItems &&
        (widget.type != 'مرتجع' || widget.state.originalInvoiceId != null);

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: isValid
            ? () async {
                try {
                  setState(() => widget.state.loading = true);
                  final canProceed = await _checkInvoicesLimit();
                  if (!canProceed) {
                    setState(() => widget.state.loading = false);
                    return;
                  }
                  int toCents(double value) => (value * 100).round();

                  // Recalculate the total only. Do not rebuild the schedule here,
                  // because the user may have edited one or more installments manually.
                  if (state.selectedPaymentMethod != 'كاش') {
                    _calculateTotals();
                  }

                  // Validate payment schedule sums
                  // [إصلاح P0-1] المرتجع مستثنى: لا يحمل جدول أقساط
                  // (الجدول ملك الفاتورة الأصلية) — كان هذا التحقق يمنع
                  // حفظ المرتجع الآجل بعد إلغاء نسخ الجدول.
                  if (state.selectedPaymentMethod != 'كاش' &&
                      widget.type != 'عرض سعر' &&
                      widget.type != 'مرتجع') {
                    final sum = widget.state.paymentScheduleData.fold<double>(
                      0.0,
                      (sum, item) {
                        final value = item['value'];
                        return sum + (value is num ? value.toDouble() : 0.0);
                      },
                    );

                    final sumInCents = toCents(sum);
                    final totalInCents = toCents(widget.state.total);

                    if (sumInCents != totalInCents) {
                      final difference = (sum - widget.state.total).abs();
                      final isOver = sumInCents > totalInCents;
                      AwesomeDialog(
                        context: context,
                        dialogType: DialogType.error,
                        title: isOver
                            ? tr('مجموع الدفعات أكبر من الإجمالي')
                            : tr('مجموع الدفعات أقل من الإجمالي'),
                        desc: isOver
                            ? trParams(
                                'قم بتخفيض قيمة الدفعات بمقدار {p1} جنيه حتى يساوي المجموع الإجمالي النهائي.',
                                {'p1': difference.toStringAsFixed(2)},
                              )
                            : 'قم بزيادة قيمة الدفعات بمقدار ${difference.toStringAsFixed(2)} جنيه حتى يساوي المجموع الإجمالي النهائي.',
                        btnOkText: tr('حسنًا'),
                        btnOkOnPress: () {},
                      ).show();
                      setState(() => widget.state.loading = false);
                      return;
                    }
                  }
                  await saveInvoice();
                  setState(() => widget.state.loading = false);
                  if (!mounted) return;

                  await showCustomDialog(
                    context: context,
                    title: tr('تم الحفظ بنجاح'),
                    message: tr('اختر نوع طباعة الفاتورة'),
                  );

                  if (!mounted) return;

                  /*  Navigator.popUntil(
                    context,
                    ModalRoute.withName(WorkspaceHomeScreen.screenroute),
                  ); */
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          e is StateError
                              ? e.message.toString()
                              : '${tr('خطأ:')} $e',
                        ),
                        backgroundColor: AppColors.danger,
                      ),
                    );
                  }
                  setState(() => widget.state.loading = false);
                }
              }
            : null,
        icon: const Icon(Icons.save_outlined, color: Colors.white),
        label: Text(
          widget.type == 'عرض سعر'
              ? tr('حفظ عرض السعر')
              : tr('حفظ وطباعة الفاتورة'),
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.success,
          disabledBackgroundColor: AppColors.border,
        ),
      ),
    );
  }

  Future<void> showCustomDialog({
    required BuildContext context,
    required String title,
    required String message,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        Future<void> finish({bool? thermal}) async {
          if (thermal == null) {
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            if (mounted) {
              context.go('/workspace/${Uri.encodeComponent(widget.groupId)}');
            }
            return;
          }

          try {
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            await _printMode(thermal);
            if (mounted) {
              context.go('/workspace/${Uri.encodeComponent(widget.groupId)}');
            }
          } catch (e) {
            if (mounted) {
              setState(() => widget.state.loading = false);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    trParams('حدث خطأ أثناء الطباعة: {p1}', {'p1': e}),
                  ),
                ),
              );
            }
          }
        }

        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              ElevatedButton(
                onPressed: () => finish(thermal: true),
                child: Text(tr('حرارية')),
              ),
              ElevatedButton(
                onPressed: () => finish(thermal: false),
                child: const Text('A4'),
              ),
              TextButton(
                onPressed: () => finish(),
                child: Text(tr('بدون طباعة')),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _printMode(bool thermalInvoice) async {
    try {
      setState(() => widget.state.loading = true);
      // Prepare items for PDF
      List<Map<String, dynamic>> pdfItems = [];
      if (widget.type == 'صيانة') {
        pdfItems = state.maintenanceItems
            .map(
              (item) => {
                'name': item['name'],
                'quantity': item['quantity'] ?? 1,
                'price': item['price'] ?? 0,
                'total': (item['quantity'] ?? 1) * (item['price'] ?? 0),
              },
            )
            .toList();
      } else if (widget.type == 'شراء') {
        pdfItems = widget.itemsPurchase
            .map(
              (item) => {
                'name': item['name'] ?? '',
                'quantity': item['quantity'] ?? 0,
                'price': item['price'] ?? 0,
                'total': (item['quantity'] ?? 0) * (item['price'] ?? 0),
              },
            )
            .toList();
      } else if (widget.type == 'مرتجع') {
        // FIX: Use state.returnItems for PDF generation
        pdfItems = state.returnItems
            .map(
              (item) => {
                'name': item['name'] ?? '',
                'quantity': (item['quantity'] ?? 0).abs(),
                'price': item['price'] ?? 0,
                'total': (item['quantity'] ?? 0).abs() * (item['price'] ?? 0),
              },
            )
            .toList();
      } else {
        pdfItems = widget.itemsSale
            .map(
              (item) => {
                'name': item['name'] ?? '',
                'quantity': (item['quantity'] ?? 0).abs(),
                'price': item['price'] ?? 0,
                'total': (item['quantity'] ?? 0).abs() * (item['price'] ?? 0),
              },
            )
            .toList();
      }
      if (thermalInvoice == true) {
        final pdfBytes = await ThermalPrinterService.generateThermalPdf(
          invoiceType: widget.type,
          invoiceNumber:
              widget.state.generatedInvoiceNumber ??
              "${_getTitleEnglish(widget.type)}-${DateTime.now().year}-${widget.state.lastInvoiceNumber}",
          invoiceDate: widget.state.selectedDate,
          clientName: state.nameController.text,
          items: pdfItems,
          subtotal: widget.state.priceSumItems,
          discount: widget.state.discountValue,
          tax: widget.state.taxValue,
          total: widget.state.total,
          installmentRate: widget.state.installmentRate,
          installmentFee: widget.state.installmentFee,
          downPaymentAmount: widget.state.downPaymentAmount,
          notes: state.notesController.text.isNotEmpty
              ? state.notesController.text
              : null,
          companyName: widget.state.companyName,
          isQuote: widget.type == 'عرض سعر',
        );
        await ThermalPrinterService.printThermalPdf(pdfBytes);

        // المشاركة أصبحت إجراءً منفصلًا، ولا تتم تلقائيًا بعد الطباعة.
      } else {
        await InvoiceGenerator.generateProfessionalInvoice(
          invoiceType: widget.type,
          invoiceNumber:
              widget.state.generatedInvoiceNumber ??
              "${_getTitleEnglish(widget.type)}-${DateTime.now().year}-${widget.state.lastInvoiceNumber}",
          invoiceDate: widget.state.selectedDate,
          clientName: state.nameController.text,
          clientAddress: state.addressController.text,
          clientPhone: state.phoneController.text,
          items: pdfItems,
          subtotal: widget.state.priceSumItems,
          discount: widget.state.discountValue,
          tax: widget.state.taxValue,
          total: widget.state.total,
          installmentRate: widget.state.installmentRate,
          installmentFee: widget.state.installmentFee,
          downPaymentAmount: widget.state.downPaymentAmount,
          notes: state.notesController.text.isNotEmpty
              ? state.notesController.text
              : null,
          companyName: widget.state.companyName,
          companyAddress: widget.state.companyAddress,
          companyPhone: widget.state.companyPhone,
          companyEmail: widget.state.companyEmail,
          companyLogoPath: widget.state.companyLogoPath,
          isDue: state.selectedPaymentMethod == 'آجل',
          isInstallment: state.selectedPaymentMethod == 'تقسيط',
          dueDates: widget.state.paymentScheduleData,
          showAddress: widget.state.showAddress,
          showEmail: widget.state.showEmail,
          showDiscount: widget.state.showDiscount,
          showLogo: widget.state.showLogo,
          showNotes: widget.state.showNotes,
          showPhone: widget.state.showPhone,
          showTax: widget.state.showTax,
          isQuote: widget.type == 'عرض سعر',
          originalInvoiceNumber: widget.state.originalInvoiceNumber,
        );
      }

      setState(() => widget.state.loading = false);

      // Reset controllers
      state.nameController.clear();
      state.addressController.clear();
      state.phoneController.clear();
      state.notesController.clear();
      state.taxController.text = '0';
      state.discountController.text = '0';
      widget.itemsSale.clear();
      widget.itemsPurchase.clear();
      state.selectedPaymentMethod = 'كاش';
      _resetInstallmentInputs();
      state.returnItems.clear();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  widget.type == 'عرض سعر'
                      ? tr('تم حفظ عرض السعر')
                      : tr('تم حفظ الفاتورة بنجاح'),
                ),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(trParams('خطأ: {p1}', {'p1': e})),
            backgroundColor: AppColors.danger,
          ),
        );
      }
      setState(() => widget.state.loading = false);
    }
  }
}
