/// نظام تعدد اللغات لسيرفيكسيا — اللغات والقاموس الشامل.
///
/// فكرة التصميم:
/// - المفتاح داخل القاموس هو النص العربي الأصلي نفسه، مما يجعل الترجمة
///   تدريجية وآمنة: أي نص غير موجود في القاموس يظهر بالعربية كما هو،
///   ولا يتعطل أي جزء من التطبيق.
/// - [LocaleController] (في locale_controller.dart) يحدد اللغة الحالية،
///   ودالة [tr] تترجم المفتاح حسب اللغة المختارة.
/// - النصوص ذات المتغيرات تستخدم قوالب {p1} {p2} ... مع دالة [trParams].
///
/// لإضافة لغة جديدة:
/// 1. أضف قيمة جديدة في [AppLanguage].
/// 2. أضف عموداً جديداً في [AppStrings.all] لنفس المفاتيح.
/// 3. أضف اللغة في قائمة اللغات داخل language_selector.dart.

import 'dart:ui';

import 'package:flutter/material.dart';

/// اللغات المدعومة حالياً
enum AppLanguage { arabic, english, french }

extension AppLanguageX on AppLanguage {
  /// رمز اللغة القياسي ISO
  String get code {
    switch (this) {
      case AppLanguage.arabic:
        return 'ar';
      case AppLanguage.english:
        return 'en';
      case AppLanguage.french:
        return 'fr';
    }
  }

  /// Locale المرتبط باللغة
  Locale get locale {
    switch (this) {
      case AppLanguage.arabic:
        return const Locale('ar', 'EG');
      case AppLanguage.english:
        return const Locale('en', 'US');
      case AppLanguage.french:
        return const Locale('fr', 'FR');
    }
  }

  /// اسم اللغة بصورتها الأصلية (لا يتغير مع لغة الواجهة)
  String get nativeName {
    switch (this) {
      case AppLanguage.arabic:
        return 'العربية';
      case AppLanguage.english:
        return 'English';
      case AppLanguage.french:
        return 'Français';
    }
  }

  /// اسم اللغة مترجماً بلغة الواجهة الحالية
  String displayName(AppLanguage interfaceLanguage) {
    switch (this) {
      case AppLanguage.arabic:
        return interfaceLanguage == AppLanguage.arabic
            ? 'العربية'
            : interfaceLanguage == AppLanguage.english
            ? 'Arabic'
            : 'Arabe';
      case AppLanguage.english:
        return interfaceLanguage == AppLanguage.arabic
            ? 'الإنجليزية'
            : interfaceLanguage == AppLanguage.english
            ? 'English'
            : 'Anglais';
      case AppLanguage.french:
        return interfaceLanguage == AppLanguage.arabic
            ? 'الفرنسية'
            : interfaceLanguage == AppLanguage.english
            ? 'French'
            : 'Français';
    }
  }

  /// اتجاه النص لهذه اللغة
  TextDirection get direction {
    return this == AppLanguage.arabic ? TextDirection.rtl : TextDirection.ltr;
  }

  /// تحويل رمز اللغة المخزن إلى قيمة enum
  static AppLanguage fromCode(String? code) {
    switch (code) {
      case 'en':
        return AppLanguage.english;
      case 'fr':
        return AppLanguage.french;
      case 'ar':
      default:
        return AppLanguage.arabic;
    }
  }
}

/// كل الترجمات: المفتاح هو النص العربي، والقيمة ترجمة لكل لغة.
///
/// القاموس يغطي كامل صفحات التطبيق: الرئيسية، مساحة العمل، المخازن،
/// الأصول، المهام، الفواتير، العملاء والموردين، الحضور والانصراف،
/// الفريق، المتجر الإلكتروني، الاشتراكات، الإدارة، والتقارير.
class AppStrings {
  AppStrings._();

  static const Map<String, Map<String, String>> all = {
    'إلغاء': {'en': 'Cancel', 'fr': 'Annuler'},
    'حفظ': {'en': 'Save', 'fr': 'Enregistrer'},
    'إضافة': {'en': 'Add', 'fr': 'Ajouter'},
    'تعديل': {'en': 'Edit', 'fr': 'Modifier'},
    'حذف': {'en': 'Delete', 'fr': 'Supprimer'},
    'الكل': {'en': 'All', 'fr': 'Tous'},
    'البحث': {'en': 'Search', 'fr': 'Recherche'},
    'مستخدم Servexia': {'en': 'Servexia User', 'fr': 'Utilisateur Servexia'},
    'اللغة / Language': {'en': 'Language', 'fr': 'Langue'},
    'اللغة الحالية': {'en': 'Current language', 'fr': 'Langue actuelle'},
    'الاشتراكات والباقات': {
      'en': 'Subscriptions & Plans',
      'fr': 'Abonnements & Forfaits',
    },
    'الاقتراحات والشكاوى': {
      'en': 'Suggestions & complaints',
      'fr': 'Suggestions et réclamations',
    },
    'مشاركة الموقع': {'en': 'Share the website', 'fr': 'Partager le site web'},
    'فتح الموقع': {'en': 'Open the website', 'fr': 'Ouvrir le site web'},
    'تواصل واتـــــس اب': {'en': 'WhatsApp contact', 'fr': 'Contact WhatsApp'},
    'سياسة الخصوصية': {
      'en': 'Privacy policy',
      'fr': 'Politique de confidentialité',
    },
    'تسجيل الخروج': {'en': 'Log out', 'fr': 'Se déconnecter'},
    'تأكيد تسجيل الخروج': {
      'en': 'Confirm log out',
      'fr': 'Confirmer la déconnexion',
    },
    'هل أنت متأكد أنك تريد تسجيل الخروج؟': {
      'en': 'Are you sure you want to log out?',
      'fr': 'Voulez-vous vraiment vous déconnecter ?',
    },
    'نسخ إلى فرع آخر': {
      'en': 'Copy to another branch',
      'fr': 'Copier vers une autre branche',
    },
    'نسخ البيانات إلى فرع آخر': {
      'en': 'Copy data to another branch',
      'fr': 'Copier les données vers une autre branche',
    },
    'جارٍ البحث عن فروعك الأخرى...': {
      'en': 'Searching for your other branches...',
      'fr': 'Recherche de vos autres branches...',
    },
    'لا توجد فروع أخرى': {
      'en': 'No other branches',
      'fr': 'Aucune autre branche',
    },
    'ابحث باسم الفرع أو المنطقة...': {
      'en': 'Search by branch name or area...',
      'fr': 'Rechercher par nom de branche ou zone...',
    },
    'لا توجد نتائج مطابقة للبحث.': {
      'en': 'No matching results.',
      'fr': 'Aucun résultat correspondant.',
    },
    'تأكيد النسخ': {'en': 'Confirm copying', 'fr': 'Confirmer la copie'},
    'نسخ': {'en': 'Copy', 'fr': 'Copier'},
    'جارٍ تجهيز عملية النسخ...': {
      'en': 'Preparing the copy operation...',
      'fr': 'Préparation de la copie...',
    },
    'تم النسخ بنجاح': {'en': 'Copied successfully', 'fr': 'Copie réussie'},
    'اكتملت العملية جزئياً': {
      'en': 'Completed partially',
      'fr': 'Terminé partiellement',
    },
    'الأصناف المخزنية': {'en': 'Inventory items', 'fr': 'Articles en stock'},
    'الأصول والمعدات': {
      'en': 'Assets & equipment',
      'fr': 'Actifs & équipements',
    },
    'المهام': {'en': 'Tasks', 'fr': 'Tâches'},
    'الأعضاء': {'en': 'Members', 'fr': 'Membres'},
    'العملاء والموردين': {
      'en': 'Customers & suppliers',
      'fr': 'Clients et fournisseurs',
    },
    'الفواتير': {'en': 'Invoices', 'fr': 'Factures'},
    'كل الأصناف المخزنية': {
      'en': 'All inventory items',
      'fr': 'Tous les articles en stock',
    },
    'كل العملاء والموردين': {
      'en': 'All customers & suppliers',
      'fr': 'Tous les clients & fournisseurs',
    },
    'كل الفواتير': {'en': 'All invoices', 'fr': 'Toutes les factures'},
    'كل الأصول والمعدات': {
      'en': 'All assets & equipment',
      'fr': 'Tous les actifs & équipements',
    },
    'كل الأعضاء المعتمدين': {
      'en': 'All confirmed members',
      'fr': 'Tous les membres confirmés',
    },
    'نسخ الأصناف إلى فرع آخر': {
      'en': 'Copy items to another branch',
      'fr': 'Copier les articles vers une autre branche',
    },
    'نسخ كل الأصول إلى فرع آخر': {
      'en': 'Copy all assets to another branch',
      'fr': 'Copier tous les actifs vers une autre branche',
    },
    'نسخ الأعضاء إلى فرع آخر': {
      'en': 'Copy members to another branch',
      'fr': 'Copier les membres vers une autre branche',
    },
    'إدارة جهات التعامل': {
      'en': 'Manage business contacts',
      'fr': 'Gérer les contacts',
    },
    'تابع بيانات العملاء والموردين بسهولة': {
      'en': 'Track your customers and suppliers with ease',
      'fr': 'Suivez facilement vos clients et fournisseurs',
    },
    'ابحث بالاسم أو الهاتف أو العنوان': {
      'en': 'Search by name, phone or address',
      'fr': 'Rechercher par nom, téléphone ou adresse',
    },
    'عملاء': {'en': 'Customers', 'fr': 'Clients'},
    'موردين': {'en': 'Suppliers', 'fr': 'Fournisseurs'},
    'لا توجد بيانات مطابقة': {
      'en': 'No matching data',
      'fr': 'Aucune donnée correspondante',
    },
    'إضافة عميل / مورد': {
      'en': 'Add customer / supplier',
      'fr': 'Ajouter client / fournisseur',
    },
    'تعديل البيانات': {'en': 'Edit details', 'fr': 'Modifier les informations'},
    'إضافة جديد': {'en': 'Add new', 'fr': 'Ajouter nouveau'},
    'الاسم': {'en': 'Name', 'fr': 'Nom'},
    'رقم الموبايل': {'en': 'Mobile number', 'fr': 'Numéro de mobile'},
    'العنوان': {'en': 'Address', 'fr': 'Adresse'},
    'ملاحظات': {'en': 'Notes', 'fr': 'Notes'},
    'النوع': {'en': 'Type', 'fr': 'Type'},
    'عميل': {'en': 'Customer', 'fr': 'Client'},
    'مورد': {'en': 'Supplier', 'fr': 'Fournisseur'},
    'حفظ التعديلات': {
      'en': 'Save changes',
      'fr': 'Enregistrer les modifications',
    },
    'حفظ البيانات': {
      'en': 'Save details',
      'fr': 'Enregistrer les informations',
    },
    'اتصال': {'en': 'Call', 'fr': 'Appeler'},
    'واتساب': {'en': 'WhatsApp', 'fr': 'WhatsApp'},
    'لا يوجد رقم هاتف': {
      'en': 'No phone number',
      'fr': 'Aucun numéro de téléphone',
    },
    'إضافة رقم / تعديل البيانات': {
      'en': 'Add number / edit details',
      'fr': 'Ajouter un numéro / modifier',
    },
    'تأكيد الحذف': {'en': 'Confirm deletion', 'fr': 'Confirmer la suppression'},
    'فواتيري': {'en': 'My invoices', 'fr': 'Mes factures'},
    'اختر فاتورة للإرتجاع': {
      'en': 'Choose an invoice to return',
      'fr': 'Choisir une facture à retourner',
    },
    'عرض الإحصائيات': {'en': 'View statistics', 'fr': 'Voir les statistiques'},
    'ابحث برقم الفاتوره او اسم العميل': {
      'en': 'Search by invoice number or customer name',
      'fr': 'Rechercher par numéro de facture ou nom du client',
    },
    'لا توجد فواتير': {'en': 'No invoices', 'fr': 'Aucune facture'},
    'نسخ الفواتير إلى فرع آخر': {
      'en': 'Copy invoices to another branch',
      'fr': 'Copier les factures vers une autre branche',
    },
    'نسخ الفاتورة إلى فرع آخر': {
      'en': 'Copy invoice to another branch',
      'fr': 'Copier la facture vers une autre branche',
    },
    'طباعة': {'en': 'Print', 'fr': 'Imprimer'},
    'مشاركة': {'en': 'Share', 'fr': 'Partager'},
    'مسح': {'en': 'Delete', 'fr': 'Supprimer'},
    'العميل': {'en': 'Customer', 'fr': 'Client'},
    'الإجمالي': {'en': 'Total', 'fr': 'Total'},
    'الأقساط': {'en': 'Installments', 'fr': 'Échéances'},
    'AI — جهّز الصور والوصف الاحترافي': {
      'en': 'AI — Get professional images and description ready',
      'fr': 'IA — Préparez les images et la description professionnelles',
    },
    'Google Play Billing غير متاح حاليًا.': {
      'en': 'Google Play Billing is currently unavailable.',
      'fr': 'Google Play Billing est actuellement indisponible.',
    },
    'QR غير صالح': {'en': 'Invalid QR code', 'fr': 'Code QR invalide'},
    'QR منتهي الصلاحية': {'en': 'QR code expired', 'fr': 'Code QR expiré'},
    'Servexia • إدارة مخزونك بسهولة': {
      'en': 'Servexia • Manage your inventory with ease',
      'fr': 'Servexia • Gérez votre stock en toute simplicité',
    },
    '{p1} أقساط': {'en': '{p1} installments', 'fr': '{p1} échéances'},
    '{p1} جنيه': {'en': '{p1} pounds', 'fr': '{p1} livres'},
    '{p1} سجل': {'en': '{p1} records', 'fr': '{p1} enregistrements'},
    '{p1} صنف': {'en': '{p1} items', 'fr': '{p1} articles'},
    '{p1} صورة': {'en': '{p1} photos', 'fr': '{p1} photos'},
    '{p1} لون · {p2} مقاس': {
      'en': '{p1} color · {p2} size',
      'fr': '{p1} couleur · {p2} taille',
    },
    '{p1} مجموعة': {'en': '{p1} groups', 'fr': '{p1} groupes'},
    'آجل': {'en': 'Deferred', 'fr': 'Différé'},
    'أدخل الاسم': {'en': 'Enter the name', 'fr': 'Saisissez le nom'},
    'أدخل الرقم السري المكوّن من 6 أرقام': {
      'en': 'Enter the 6-digit secret code',
      'fr': 'Saisissez le code secret à 6 chiffres',
    },
    'أدخل الكمية': {'en': 'Enter the quantity', 'fr': 'Saisissez la quantité'},
    'أدخل الموقع': {'en': 'Enter the site', 'fr': 'Saisissez le site'},
    'أدخل الوظيفة': {'en': 'Enter the job title', 'fr': 'Saisissez le poste'},
    'أدخل رسوم الشحن': {
      'en': 'Enter shipping fees',
      'fr': 'Saisissez les frais de livraison',
    },
    'أدخل رقمًا سريًا مكوّنًا من 6 أرقام': {
      'en': 'Enter a 6-digit secret code',
      'fr': 'Saisissez un code secret à 6 chiffres',
    },
    'أدخل رقمًا صحيحًا': {
      'en': 'Enter a valid number',
      'fr': 'Saisissez un nombre valide',
    },
    'أدخل قيمة رقمية صحيحة': {
      'en': 'Enter a valid numeric value',
      'fr': 'Saisissez une valeur numérique valide',
    },
    'أدخل كمية رقمية صحيحة': {
      'en': 'Enter a valid numeric quantity',
      'fr': 'Saisissez une quantité numérique valide',
    },
    'أرقام فقط': {'en': 'Numbers only', 'fr': 'Chiffres uniquement'},
    'أصناف المخزون / مجموعة': {
      'en': 'Inventory items / group',
      'fr': 'Articles en stock / groupe',
    },
    'أصول {p1}': {'en': 'Assets {p1}', 'fr': 'Actifs {p1}'},
    'أضف بنود الصيانة': {
      'en': 'Add maintenance lines',
      'fr': 'Ajouter des lignes de maintenance',
    },
    'أضف تعليق': {'en': 'Add a comment', 'fr': 'Ajouter un commentaire'},
    'أكمل بياناتك للانضمام إلى مجموعة العمل بسهولة وأمان': {
      'en': 'Complete your details to join the work group easily and securely',
      'fr':
          'Complétez vos informations pour rejoindre le groupe de travail facilement et en toute sécurité',
    },
    'أهلاً {p1} أود التواصل معك بخصوص طلبك رقم{p2}.\n': {
      'en':
          'Hello {p1}, I would like to contact you regarding your order No. {p2}.\n',
      'fr':
          'Bonjour {p1}, je souhaite vous contacter au sujet de votre commande n° {p2}.\n',
    },
    'أي تفاصيل تحتاج الرجوع إليها لاحقًا': {
      'en': 'Any details you may need to refer to later',
      'fr': 'Tous détails dont vous pourriez avoir besoin plus tard',
    },
    'إتمام الطلب': {'en': 'Place the order', 'fr': 'Passer la commande'},
    'إجراءات': {'en': 'Actions', 'fr': 'Actions'},
    'إجمالي الأصناف: {p1}': {
      'en': 'Total items: {p1}',
      'fr': 'Total des articles : {p1}',
    },
    'إجمالي الأعضاء: {p1}': {
      'en': 'Total members: {p1}',
      'fr': 'Total des membres : {p1}',
    },
    'إجمالي الأقساط': {'en': 'Total installments', 'fr': 'Total des échéances'},
    'إجمالي التكلفة (كل الأعمال)': {
      'en': 'Total cost (all works)',
      'fr': 'Coût total (tous les travaux)',
    },
    'إجمالي التكلفة: {p1}': {
      'en': 'Total cost: {p1}',
      'fr': 'Coût total : {p1}',
    },
    'إجمالي التكلفة: {p1} ': {
      'en': 'Total cost: {p1} ',
      'fr': 'Coût total : {p1} ',
    },
    'إجمالي الفاتورة الأصلية': {
      'en': 'Original invoice total',
      'fr': 'Total de la facture originale',
    },
    'إجمالي الفواتير': {'en': 'Total invoices', 'fr': 'Total des factures'},
    'إجمالي المبيعات': {'en': 'Total sales', 'fr': 'Total des ventes'},
    'إجمالي المدفوع في الفاتورة الأصلية': {
      'en': 'Total paid in the original invoice',
      'fr': 'Total payé dans la facture originale',
    },
    'إجمالي المرتجع': {'en': 'Return total', 'fr': 'Total du retour'},
    'إجمالي المشتريات': {'en': 'Total purchases', 'fr': 'Total des achats'},
    'إجمالي تكلفة الشهر': {
      'en': 'Total monthly cost',
      'fr': 'Coût total du mois',
    },
    'إخلاء المسؤولية': {
      'en': 'Disclaimer',
      'fr': 'Clause de non-responsabilité',
    },
    'إدارة الباقات': {'en': 'Manage plans', 'fr': 'Gérer les forfaits'},
    'إدارة الصيانة والموارد البشرية': {
      'en': 'Maintenance & HR management',
      'fr': 'Gestion de la maintenance et des RH',
    },
    'إدارة المتجر': {'en': 'Store management', 'fr': 'Gestion de la boutique'},
    'إدارة المخازن والمبيعات': {
      'en': 'Inventory & sales management',
      'fr': 'Gestion des stocks et des ventes',
    },
    'إدارة المهام الثابتة': {
      'en': 'Recurring tasks management',
      'fr': 'Gestion des tâches récurrentes',
    },
    'إدارة حركة المخزون': {
      'en': 'Inventory movement management',
      'fr': 'Gestion des mouvements de stock',
    },
    'إدارة طلبات العملاء': {
      'en': 'Manage customer orders',
      'fr': 'Gérer les commandes clients',
    },
    'إرسال': {'en': 'Send', 'fr': 'Envoyer'},
    'إرسال إشعارات': {
      'en': 'Send notifications',
      'fr': 'Envoyer des notifications',
    },
    'إرسال الآن': {'en': 'Send now', 'fr': 'Envoyer maintenant'},
    'إرسال البلاغ': {'en': 'Send the report', 'fr': 'Envoyer le signalement'},
    'إزالة': {'en': 'Remove', 'fr': 'Retirer'},
    'إزالة من المتجر': {
      'en': 'Remove from store',
      'fr': 'Retirer de la boutique',
    },
    'إشعار جديد': {'en': 'New notification', 'fr': 'Nouvelle notification'},
    'إشعار محدد من القائمة': {
      'en': 'Selected list notification',
      'fr': 'Notification sélectionnée de la liste',
    },
    'إضافة أصل أو معدة': {
      'en': 'Add an asset or equipment',
      'fr': 'Ajouter un actif ou un équipement',
    },
    'إضافة أصل جديد': {
      'en': 'Add a new asset',
      'fr': 'Ajouter un nouvel actif',
    },
    'إضافة إشعار إلى القائمة': {
      'en': 'Add a notification to the list',
      'fr': 'Ajouter une notification à la liste',
    },
    'إضافة باقة': {'en': 'Add a plan', 'fr': 'Ajouter un forfait'},
    'إضافة بند صيانة': {
      'en': 'Add a maintenance line',
      'fr': 'Ajouter une ligne de maintenance',
    },
    'إضافة بنود الصيانة يدوياً': {
      'en': 'Add maintenance lines manually',
      'fr': 'Ajouter des lignes de maintenance manuellement',
    },
    'إضافة تعليق': {'en': 'Add a comment', 'fr': 'Ajouter un commentaire'},
    'إضافة صنف للفاتورة': {
      'en': 'Add an item to the invoice',
      'fr': 'Ajouter un article à la facture',
    },
    'إضافة صنف مخزني': {
      'en': 'Add inventory item',
      'fr': 'Ajouter un article en stock',
    },
    'إضافة صنف يدوي': {
      'en': 'Add item manually',
      'fr': 'Ajouter un article manuellement',
    },
    'إضافة صور': {'en': 'Add photos', 'fr': 'Ajouter des photos'},
    'إضافة قسط': {'en': 'Add an installment', 'fr': 'Ajouter une échéance'},
    'إضافة قيمة جديدة': {
      'en': 'Add a new value',
      'fr': 'Ajouter une nouvelle valeur',
    },
    'إضافة كمية': {'en': 'Add quantity', 'fr': 'Ajouter une quantité'},
    'إضافة للفاتورة': {'en': 'Add to invoice', 'fr': 'Ajouter à la facture'},
    'إضافة مهمة': {'en': 'Add a task', 'fr': 'Ajouter une tâche'},
    'إضافة مهمة ثابتة جديدة': {
      'en': 'Add a new recurring task',
      'fr': 'Ajouter une nouvelle tâche récurrente',
    },
    'إضافة مهمة جديدة': {
      'en': 'Add a new task',
      'fr': 'Ajouter une nouvelle tâche',
    },
    'إضـــافة صنف': {'en': 'Add item', 'fr': 'Ajouter un article'},
    'إظهار الخصم': {'en': 'Show discount', 'fr': 'Afficher la remise'},
    'إظهار الشعار': {'en': 'Show logo', 'fr': 'Afficher le logo'},
    'إظهار الضريبة': {'en': 'Show tax', 'fr': 'Afficher la taxe'},
    'إظهار الملاحظات': {'en': 'Show notes', 'fr': 'Afficher les notes'},
    'إظهار الهاتف': {'en': 'Show phone', 'fr': 'Afficher le téléphone'},
    'إعادة اقتراح الرقم': {
      'en': 'Suggest number again',
      'fr': 'Proposer le numéro à nouveau',
    },
    'إعادة الاستعلام': {'en': 'Query again', 'fr': 'Interroger à nouveau'},
    'إعادة المحاولة': {'en': 'Try again', 'fr': 'Réessayer'},
    'إعادة تعيين': {'en': 'Reset', 'fr': 'Réinitialiser'},
    'إعادة محاولة': {'en': 'Retry', 'fr': 'Réessayer'},
    'إعدادات الفاتورة': {
      'en': 'Invoice settings',
      'fr': 'Paramètres de facture',
    },
    'إعدادات المتجر': {
      'en': 'Store settings',
      'fr': 'Paramètres de la boutique',
    },
    'إغلاق': {'en': 'Close', 'fr': 'Fermer'},
    'إلغاء التحديد': {'en': 'Clear selection', 'fr': 'Effacer la sélection'},
    'إلغاء الطلب': {'en': 'Cancel the order', 'fr': 'Annuler la commande'},
    'إلغاء من العميل: {p1}': {
      'en': 'Cancelled by customer: {p1}',
      'fr': 'Annulé par le client : {p1}',
    },
    'إلى': {'en': 'To', 'fr': 'À'},
    'إنشاء QR': {'en': 'Generate QR', 'fr': 'Générer un QR'},
    'إنشاء QR Code': {'en': 'Generate QR code', 'fr': 'Générer un code QR'},
    'إنشاء فاتورة بيع على الطلب': {
      'en': 'Create a sales invoice for the order',
      'fr': 'Créer une facture de vente pour la commande',
    },
    'إنشاء متجر جديد': {
      'en': 'Create a new store',
      'fr': 'Créer une nouvelle boutique',
    },
    'إنشاء مجموعة جديدة': {
      'en': 'Create a new group',
      'fr': 'Créer un nouveau groupe',
    },
    'إنشاء مجموعة/فرع': {
      'en': 'Create a group / branch',
      'fr': 'Créer un groupe / une branche',
    },
    'إنضمام لمجموعة/فرع': {
      'en': 'Join a group / branch',
      'fr': 'Rejoindre un groupe / une branche',
    },
    'ابحث بالاسم أو الكود...': {
      'en': 'Search by name or code...',
      'fr': 'Rechercher par nom ou code...',
    },
    'ابدأ التسوق واطلب الآن!': {
      'en': 'Start shopping and order now!',
      'fr': 'Commencez vos achats et commandez maintenant !',
    },
    'اختر أصل لعرض الأعمال': {
      'en': 'Choose an asset to view its works',
      'fr': 'Choisissez un actif pour voir ses travaux',
    },
    'اختر أصنافاً': {'en': 'Choose items', 'fr': 'Choisir des articles'},
    'اختر أعضاء المهمة': {
      'en': 'Choose task members',
      'fr': 'Choisir les membres de la tâche',
    },
    'اختر الأصناف التي تريد عرضها في المتجر': {
      'en': 'Choose the items to display in the store',
      'fr': 'Choisissez les articles à afficher dans la boutique',
    },
    'اختر الأعضاء': {'en': 'Choose members', 'fr': 'Choisir les membres'},
    'اختر الخطة المناسبة لنشاطك': {
      'en': 'Choose the plan that fits your business',
      'fr': 'Choisissez le forfait adapté à votre activité',
    },
    'اختر اللون': {'en': 'Choose a color', 'fr': 'Choisir une couleur'},
    'اختر المقاس': {'en': 'Choose a size', 'fr': 'Choisir une taille'},
    'اختر المنصة التي تريد استخدام البرومبت معها:': {
      'en': 'Choose the platform to use the prompt with:',
      'fr': 'Choisissez la plateforme avec laquelle utiliser le prompt :',
    },
    'اختر الموقع': {'en': 'Choose the site', 'fr': 'Choisir le site'},
    'اختر الموقع لعرض الأصول': {
      'en': 'Choose the site to display assets',
      'fr': 'Choisir le site pour afficher les actifs',
    },
    'اختر تنسيق الفاتورة المراد مشاركتها.': {
      'en': 'Choose the invoice format to share.',
      'fr': 'Choisissez le format de facture à partager.',
    },
    'اختر شهر': {'en': 'Choose a month', 'fr': 'Choisir un mois'},
    'اختر منطقة العمل': {
      'en': 'Choose the work area',
      'fr': 'Choisir la zone de travail',
    },
    'اختر موديلًا سابقًا أو اكتب موديلًا جديدًا': {
      'en': 'Choose a previous model or type a new one',
      'fr': 'Choisissez un modèle existant ou saisissez-en un nouveau',
    },
    'اختر موقعًا سابقًا أو اكتب موقعًا جديدًا': {
      'en': 'Choose a previous site or type a new one',
      'fr': 'Choisissez un site existant ou saisissez-en un nouveau',
    },
    'اختيار الألوان': {'en': 'Color selection', 'fr': 'Sélection des couleurs'},
    'اختيار الألوان المتاحة': {
      'en': 'Select available colors',
      'fr': 'Sélectionner les couleurs disponibles',
    },
    'اختيار المقاسات': {'en': 'Size selection', 'fr': 'Sélection des tailles'},
    'اختيار المقاسات المتاحة': {
      'en': 'Select available sizes',
      'fr': 'Sélectionner les tailles disponibles',
    },
    'اختيار المنتجات من المخزون': {
      'en': 'Select products from inventory',
      'fr': 'Sélectionner des produits dans le stock',
    },
    'اختيار الموقع': {'en': 'Site selection', 'fr': 'Sélection du site'},
    'اختيار صيغة PDF': {
      'en': 'Choose PDF format',
      'fr': 'Choisir le format PDF',
    },
    'اختيار فاتورة': {
      'en': 'Select an invoice',
      'fr': 'Sélectionner une facture',
    },
    'اختيار معرّف مقترح': {
      'en': 'Choose a suggested ID',
      'fr': 'Choisir un identifiant suggéré',
    },
    'اختيار من القائمة': {
      'en': 'Choose from the list',
      'fr': 'Choisir dans la liste',
    },
    'اختيار منتجات المتجر': {
      'en': 'Select store products',
      'fr': 'Sélectionner les produits de la boutique',
    },
    'اختيار موقع': {'en': 'Choose a site', 'fr': 'Choisir un site'},
    'اختيار وحدة': {'en': 'Choose a unit', 'fr': 'Choisir une unité'},
    'ارسال اشعار الى المستخدمين': {
      'en': 'Send a notification to users',
      'fr': 'Envoyer une notification aux utilisateurs',
    },
    'استخدام "{p1}"': {'en': 'Use "{p1}"', 'fr': 'Utiliser « {p1} »'},
    'استخدم الاقتراحات لتعبئة البيانات بسرعة ودقة': {
      'en': 'Use suggestions to fill in data quickly and accurately',
      'fr':
          'Utilisez les suggestions pour remplir les données rapidement et avec précision',
    },
    'استخدم النقطة للفصل بين الأعداد العشرية': {
      'en': 'Use a dot to separate decimals',
      'fr': 'Utilisez un point pour séparer les décimales',
    },
    'استعادة المشتريات': {
      'en': 'Restore purchases',
      'fr': 'Restaurer les achats',
    },
    'استعلام': {'en': 'Query', 'fr': 'Requête'},
    'استفسر عن المنتج والسعر': {
      'en': 'Ask about the product and price',
      'fr': 'Se renseigner sur le produit et le prix',
    },
    'اسحب لليمين لحذف البند': {
      'en': 'Swipe right to delete the line',
      'fr': 'Balayez vers la droite pour supprimer la ligne',
    },
    'اسم العميل': {'en': 'Customer name', 'fr': 'Nom du client'},
    'اسم المتجر': {'en': 'Store name', 'fr': 'Nom de la boutique'},
    'اسم المجموعة': {'en': 'Group name', 'fr': 'Nom du groupe'},
    'اسم المهمة': {'en': 'Task name', 'fr': 'Nom de la tâche'},
    'اسم المورد': {'en': 'Supplier name', 'fr': 'Nom du fournisseur'},
    'اشتراكك الحالي فعال': {
      'en': 'Your current subscription is active',
      'fr': 'Votre abonnement actuel est actif',
    },
    'اضافة {p1} عنصر': {'en': 'Add {p1} items', 'fr': 'Ajouter {p1} éléments'},
    'اضافة صنف جديد': {
      'en': 'Add a new item',
      'fr': 'Ajouter un nouvel article',
    },
    'اضافة مهمة ثابتة': {
      'en': 'Add a recurring task',
      'fr': 'Ajouter une tâche récurrente',
    },
    'اضغط استعلام لتحميل الأعمال حسب النطاق والشهر المحدد.': {
      'en': 'Tap Query to load works for the selected range and month.',
      'fr':
          'Appuyez sur Requête pour charger les travaux selon la plage et le mois choisis.',
    },
    'اضغط على "إشعار جديد" لإضافة أول إشعار': {
      'en': 'Tap "New notification" to add your first notification',
      'fr':
          'Appuyez sur « Nouvelle notification » pour ajouter votre première notification',
    },
    'اضغط لإضافة شعار المتجر': {
      'en': 'Tap to add the store logo',
      'fr': 'Appuyez pour ajouter le logo de la boutique',
    },
    'افتح الآن': {'en': 'Open now', 'fr': 'Ouvrir maintenant'},
    'اكتب اسم المجموعة': {
      'en': 'Type the group name',
      'fr': 'Saisissez le nom du groupe',
    },
    'اكتب اقتراحك أو شكواك هنا...': {
      'en': 'Type your suggestion or complaint here...',
      'fr': 'Écrivez votre suggestion ou réclamation ici...',
    },
    'اكتب تعليقك هنا...': {
      'en': 'Write your comment here...',
      'fr': 'Écrivez votre commentaire ici...',
    },
    'اكتب معرّفًا أو اختر من القائمة': {
      'en': 'Type an ID or choose from the list',
      'fr': 'Saisissez un identifiant ou choisissez dans la liste',
    },
    'الأصل: {p1}': {'en': 'Asset: {p1}', 'fr': 'Actif : {p1}'},
    'الأصناف': {'en': 'Items', 'fr': 'Articles'},
    'الأصناف المرتجعة': {'en': 'Returned items', 'fr': 'Articles retournés'},
    'الأصول': {'en': 'Assets', 'fr': 'Actifs'},
    'الأصول / مجموعة': {'en': 'Assets / group', 'fr': 'Actifs / groupe'},
    'الأعضاء / مجموعة': {'en': 'Members / group', 'fr': 'Membres / groupe'},
    'الألوان والمظهر': {
      'en': 'Colors & appearance',
      'fr': 'Couleurs et apparence',
    },
    'الإجمالي الأساسي': {'en': 'Base total', 'fr': 'Total de base'},
    'الإجمالي الفرعي': {'en': 'Subtotal', 'fr': 'Sous-total'},
    'الإجمالي النهائي': {'en': 'Final total', 'fr': 'Total final'},
    'الإجمالي النهائي:': {'en': 'Final total:', 'fr': 'Total final :'},
    'الإجمالي:': {'en': 'Total:', 'fr': 'Total :'},
    'الإحصائيات': {'en': 'Statistics', 'fr': 'Statistiques'},
    'الإشعارات الجاهزة': {
      'en': 'Ready notifications',
      'fr': 'Notifications prêtes',
    },
    'الإعدادات': {'en': 'Settings', 'fr': 'Paramètres'},
    'الابلاغ عن الاعطال': {
      'en': 'Report malfunctions',
      'fr': 'Signaler les pannes',
    },
    'الاسم والكود والأسعار': {
      'en': 'Name, code and prices',
      'fr': 'Nom, code et prix',
    },
    'الاقتراحات\nوالشكاوى': {
      'en': 'Suggestions\n& complaints',
      'fr': 'Suggestions\net réclamations',
    },
    'الباقات والاشتراكات': {
      'en': 'Plans & subscriptions',
      'fr': 'Forfaits et abonnements',
    },
    'البحث المتقدم': {'en': 'Advanced search', 'fr': 'Recherche avancée'},
    'البريد الإلكتروني': {'en': 'Email', 'fr': 'E-mail'},
    'البيان': {'en': 'Description', 'fr': 'Libellé'},
    'البيانات الأساسية': {
      'en': 'Basic information',
      'fr': 'Informations de base',
    },
    'البيانات والمحتوى': {'en': 'Data & content', 'fr': 'Données et contenu'},
    'التاريخ': {'en': 'Date', 'fr': 'Date'},
    'التاريخ المطلوب للبدء في المهمة:': {
      'en': 'Required date to start the task:',
      'fr': 'Date requise pour commencer la tâche :',
    },
    'التاريخ: {p1}': {'en': 'Date: {p1}', 'fr': 'Date : {p1}'},
    'التحقق بالوجه': {
      'en': 'Face verification',
      'fr': 'Vérification par visage',
    },
    'التعديلات': {'en': 'Edits', 'fr': 'Modifications'},
    'التعليقات': {'en': 'Comments', 'fr': 'Commentaires'},
    'التفاصيل': {'en': 'Details', 'fr': 'Détails'},
    'التقدم': {'en': 'Progress', 'fr': 'Progression'},
    'التكلفة': {'en': 'Cost', 'fr': 'Coût'},
    'التوفر': {'en': 'Availability', 'fr': 'Disponibilité'},
    'الحالة': {'en': 'Status', 'fr': 'Statut'},
    'الحسابات والعضوية': {
      'en': 'Accounts & membership',
      'fr': 'Comptes et adhésion',
    },
    'الحســـــــــــــابات': {'en': 'Accounts', 'fr': 'Comptes'},
    'الحضور والانصراف': {
      'en': 'Attendance & check-out',
      'fr': 'Présence et départ',
    },
    'الخصم': {'en': 'Discount', 'fr': 'Remise'},
    'الخصم ({p1}%)': {'en': 'Discount ({p1}%)', 'fr': 'Remise ({p1} %)'},
    'الخصم {p1}': {'en': 'Discount {p1}', 'fr': 'Remise {p1}'},
    'الخصم:': {'en': 'Discount:', 'fr': 'Remise :'},
    'الخصوصية': {'en': 'Privacy', 'fr': 'Confidentialité'},
    'الدفع عند الاستلام': {
      'en': 'Cash on delivery',
      'fr': 'Paiement à la livraison',
    },
    'الدفعة المقدمة': {'en': 'Down payment', 'fr': 'Acompte'},
    'الدفعة المقدمة:': {'en': 'Down payment:', 'fr': 'Acompte :'},
    'الدور الأول - غرفة المولدات': {
      'en': 'First floor - generator room',
      'fr': 'Premier étage - salle des générateurs',
    },
    'الربح/الخسارة': {'en': 'Profit/Loss', 'fr': 'Profit/Perte'},
    'الرجاء وصف العطل الذي واجهته هنا...': {
      'en': 'Please describe the malfunction you encountered here...',
      'fr': 'Veuillez décrire ici la panne rencontrée...',
    },
    'الرجوع للمتجر': {'en': 'Back to the store', 'fr': 'Retour à la boutique'},
    'الرقم التسلسلي': {'en': 'Serial number', 'fr': 'Numéro de série'},
    'الرقم السري المؤقت': {
      'en': 'Temporary secret code',
      'fr': 'Code secret temporaire',
    },
    'الرقم السري غير صالح': {
      'en': 'Invalid secret code',
      'fr': 'Code secret invalide',
    },
    'الرقم السري غير صحيح أو منتهي': {
      'en': 'The secret code is incorrect or expired',
      'fr': 'Le code secret est incorrect ou expiré',
    },
    'السعر': {'en': 'Price', 'fr': 'Prix'},
    'السعر غير صالح للمنتج: {p1}': {
      'en': 'Invalid price for product: {p1}',
      'fr': 'Prix invalide pour le produit : {p1}',
    },
    'السعر غير متاح': {'en': 'Price unavailable', 'fr': 'Prix indisponible'},
    'السعر غير متاح حاليًا من Google Play': {
      'en': 'Price currently unavailable from Google Play',
      'fr': 'Prix actuellement indisponible sur Google Play',
    },
    'السعر لا يمكن أن يكون سالبًا.': {
      'en': 'The price cannot be negative.',
      'fr': 'Le prix ne peut pas être négatif.',
    },
    'السعر مطلوب': {'en': 'Price is required', 'fr': 'Le prix est requis'},
    'السلة': {'en': 'Cart', 'fr': 'Panier'},
    'السلة فارغة': {'en': 'The cart is empty', 'fr': 'Le panier est vide'},
    'الشركة المصنعة': {'en': 'Manufacturer', 'fr': 'Fabricant'},
    'الشروط والأحكام': {
      'en': 'Terms & Conditions',
      'fr': 'Conditions générales',
    },
    'الصافي بعد المرتجع': {'en': 'Net after return', 'fr': 'Net après retour'},
    'الصفحة غير موجودة': {'en': 'Page not found', 'fr': 'Page introuvable'},
    'الصنف غير موجود.': {'en': 'Item not found.', 'fr': 'Article introuvable.'},
    'الضريبة': {'en': 'Tax', 'fr': 'Taxe'},
    'الضريبة ({p1}%)': {'en': 'Tax ({p1}%)', 'fr': 'Taxe ({p1} %)'},
    'الضريبة:': {'en': 'Tax:', 'fr': 'Taxe :'},
    'الطلبات': {'en': 'Orders', 'fr': 'Commandes'},
    'العميل: {p1}': {'en': 'Customer: {p1}', 'fr': 'Client : {p1}'},
    'العودة للمتجر': {
      'en': 'Return to the store',
      'fr': 'Retour à la boutique',
    },
    'الغاء': {'en': 'Cancel', 'fr': 'Annuler'},
    'الغرض (اختياري)': {'en': 'Purpose (optional)', 'fr': 'Objet (facultatif)'},
    'الفاتورة الأصلية': {'en': 'Original invoice', 'fr': 'Facture originale'},
    'الفاتورة الأصليــــة': {
      'en': 'Original invoice',
      'fr': 'Facture originale',
    },
    'الفاتورة المرتبطة': {'en': 'Linked invoice', 'fr': 'Facture liée'},
    'الفترة: {p1}': {'en': 'Period: {p1}', 'fr': 'Période : {p1}'},
    'الفريق': {'en': 'Team', 'fr': 'Équipe'},
    'الفواتير شهريًا / مجموعة': {
      'en': 'Invoices monthly / group',
      'fr': 'Factures par mois / groupe',
    },
    'الفواتير والمشتريات': {
      'en': 'Invoices & purchases',
      'fr': 'Factures et achats',
    },
    'الفواتير/شهر': {'en': 'Invoices/month', 'fr': 'Factures/mois'},
    'القيمة': {'en': 'Value', 'fr': 'Valeur'},
    'الكمية': {'en': 'Quantity', 'fr': 'Quantité'},
    'الكمية الافتتاحية': {'en': 'Opening quantity', 'fr': 'Quantité initiale'},
    'الكمية المراد إضافتها': {
      'en': 'Quantity to add',
      'fr': 'Quantité à ajouter',
    },
    'الكمية المراد بيعها': {
      'en': 'Quantity to sell',
      'fr': 'Quantité à vendre',
    },
    'الكمية لا يمكن أن تكون سالبة': {
      'en': 'Quantity cannot be negative',
      'fr': 'La quantité ne peut pas être négative',
    },
    'الكمية مطلوبة': {
      'en': 'Quantity is required',
      'fr': 'La quantité est requise',
    },
    'الكمية ووحدة القياس ومكان التخزين': {
      'en': 'Quantity, unit of measure and storage location',
      'fr': 'Quantité, unité de mesure et lieu de stockage',
    },
    'الكود مطلوب': {'en': 'Code is required', 'fr': 'Le code est requis'},
    'اللون: {p1} | ': {'en': 'Color: {p1} | ', 'fr': 'Couleur : {p1} | '},
    'المبلغ': {'en': 'Amount', 'fr': 'Montant'},
    'المبلغ لا يمكن أن يكون سالبًا': {
      'en': 'The amount cannot be negative',
      'fr': 'Le montant ne peut pas être négatif',
    },
    'المبلغ يجب ألا يتجاوز الإجمالي': {
      'en': 'The amount must not exceed the total',
      'fr': 'Le montant ne doit pas dépasser le total',
    },
    'المبلغ: {p1}': {'en': 'Amount: {p1}', 'fr': 'Montant : {p1}'},
    'المبيعات': {'en': 'Sales', 'fr': 'Ventes'},
    'المتبقي للتقسيط': {
      'en': 'Remaining to finance',
      'fr': 'Restant à financer',
    },
    'المتجـــر الإليكتروني': {'en': 'Online store', 'fr': 'Boutique en ligne'},
    'المتوفر: {p1} {p2}': {
      'en': 'Available: {p1} {p2}',
      'fr': 'Disponible : {p1} {p2}',
    },
    'المجموع الأساسي:': {'en': 'Base total:', 'fr': 'Total de base :'},
    'المجموع الفرعي': {'en': 'Subtotal', 'fr': 'Sous-total'},
    'المجموعات': {'en': 'Groups', 'fr': 'Groupes'},
    'المجموعات أو الفروع': {
      'en': 'Groups or branches',
      'fr': 'Groupes ou branches',
    },
    'المحتوى المرتبط': {'en': 'Related content', 'fr': 'Contenu associé'},
    'المخازن': {'en': 'Warehouses', 'fr': 'Entrepôts'},
    'المخزون': {'en': 'Inventory', 'fr': 'Stock'},
    'المخزون والموقع': {
      'en': 'Inventory & location',
      'fr': 'Stock et emplacement',
    },
    'المخـــــازن': {'en': 'Warehouses', 'fr': 'Entrepôts'},
    'المدة': {'en': 'Duration', 'fr': 'Durée'},
    'المدفوعات': {'en': 'Payments', 'fr': 'Paiements'},
    'المسؤول': {'en': 'Assignee', 'fr': 'Responsable'},
    'المسؤول: {p1}': {'en': 'Assignee: {p1}', 'fr': 'Responsable : {p1}'},
    'المستودع الرئيسي': {'en': 'Main warehouse', 'fr': 'Entrepôt principal'},
    'المشتريات': {'en': 'Purchases', 'fr': 'Achats'},
    'المعرّف: {p1}': {'en': 'ID: {p1}', 'fr': 'Identifiant : {p1}'},
    'المعلومات الأساسية': {
      'en': 'Basic information',
      'fr': 'Informations de base',
    },
    'المكان': {'en': 'Place', 'fr': 'Emplacement'},
    'المكان داخل الموقع': {
      'en': 'Place within the site',
      'fr': 'Emplacement dans le site',
    },
    'المكان:': {'en': 'Place:', 'fr': 'Emplacement :'},
    'المكان: {p1}': {'en': 'Place: {p1}', 'fr': 'Emplacement : {p1}'},
    'المكلفون بأنهاء المهمة:': {
      'en': 'Assigned to complete the task:',
      'fr': 'Chargés de terminer la tâche :',
    },
    'الملخص': {'en': 'Summary', 'fr': 'Résumé'},
    'الملخص العام': {'en': 'General summary', 'fr': 'Résumé général'},
    'الملخص المالي': {'en': 'Financial summary', 'fr': 'Résumé financier'},
    'الملخص المالي للمرتجع': {
      'en': 'Return financial summary',
      'fr': 'Résumé financier du retour',
    },
    'المنتج غير موجود': {
      'en': 'Product not found',
      'fr': 'Produit introuvable',
    },
    'المنتج غير موجود في القائمة': {
      'en': 'Product not in the list',
      'fr': 'Produit absent de la liste',
    },
    'المهام الثابتة': {'en': 'Recurring tasks', 'fr': 'Tâches récurrentes'},
    'المهام والأعطال': {'en': 'Tasks & malfunctions', 'fr': 'Tâches et pannes'},
    'الموديل': {'en': 'Model', 'fr': 'Modèle'},
    'الموظف غير مؤكد': {
      'en': 'Employee not confirmed',
      'fr': 'Employé non confirmé',
    },
    'الموقع': {'en': 'Site', 'fr': 'Site'},
    'الموقع / المخزن': {'en': 'Site / warehouse', 'fr': 'Site / entrepôt'},
    'الموقع الجغرافي': {'en': 'Location', 'fr': 'Localisation'},
    'الموقع مطلوب': {'en': 'Site is required', 'fr': 'Le site est requis'},
    'الموقع:': {'en': 'Site:', 'fr': 'Site :'},
    'الموقع: {p1}': {'en': 'Site: {p1}', 'fr': 'Site : {p1}'},
    'النطاق: {p1}': {'en': 'Range: {p1}', 'fr': 'Plage : {p1}'},
    'الهاتف': {'en': 'Phone', 'fr': 'Téléphone'},
    'الوحدة': {'en': 'Unit', 'fr': 'Unité'},
    'الوصف': {'en': 'Description', 'fr': 'Description'},
    'الوصف: {p1}': {'en': 'Description: {p1}', 'fr': 'Description : {p1}'},
    'الوضع الداكن': {'en': 'Dark mode', 'fr': 'Mode sombre'},
    'الوظيفة': {'en': 'Job title', 'fr': 'Poste'},
    'امسح الباركود': {'en': 'Scan the barcode', 'fr': 'Scanner le code-barres'},
    'املأ الحقول المطلوبة ثم احفظ البيانات': {
      'en': 'Fill in the required fields, then save',
      'fr': 'Remplissez les champs requis puis enregistrez',
    },
    'انت موجود بالفعل في هذه المجموعه.': {
      'en': 'You are already in this group.',
      'fr': 'Vous êtes déjà dans ce groupe.',
    },
    'انتهت صلاحية اشتراكك': {
      'en': 'Your subscription has expired',
      'fr': 'Votre abonnement a expiré',
    },
    'انسخ البرومبت أو اختر الأداة': {
      'en': 'Copy the prompt or choose a tool',
      'fr': 'Copiez le prompt ou choisissez un outil',
    },
    'انضم إلى فريقك': {'en': 'Join your team', 'fr': 'Rejoignez votre équipe'},
    'اهلا {p1} اريد الاستفسار عن منتج': {
      'en': 'Hello {p1}, I would like to ask about a product',
      'fr': 'Bonjour {p1}, je souhaite me renseigner sur un produit',
    },
    'بحث': {'en': 'Search', 'fr': 'Recherche'},
    'بحث...': {'en': 'Search...', 'fr': 'Rechercher...'},
    'بدون اسم': {'en': 'No name', 'fr': 'Sans nom'},
    'بدون رقم': {'en': 'No number', 'fr': 'Sans numéro'},
    'بدون طباعة': {'en': 'No printing', 'fr': 'Sans impression'},
    'بدون عنوان': {'en': 'No address', 'fr': 'Sans adresse'},
    'بدون مسؤول': {'en': 'No assignee', 'fr': 'Sans responsable'},
    'بطاقات في شبكة': {'en': 'Cards in a grid', 'fr': 'Cartes en grille'},
    'بطاقات ممتدة لسهولة القراءة': {
      'en': 'Expanded cards for easy reading',
      'fr': 'Cartes étendues pour une lecture facile',
    },
    'بطاقة ائتمان': {'en': 'Credit card', 'fr': 'Carte de crédit'},
    'بطاقة عضوية': {'en': 'Membership card', 'fr': 'Carte de membre'},
    'بلاغ عطل جديد': {
      'en': 'New malfunction report',
      'fr': 'Nouveau signalement de panne',
    },
    'بند غير معروف': {'en': 'Unknown line', 'fr': 'Ligne inconnue'},
    'بنود الصيانة': {'en': 'Maintenance lines', 'fr': 'Lignes de maintenance'},
    'بواسطة: {p1}': {'en': 'By: {p1}', 'fr': 'Par : {p1}'},
    'بيانات العميل': {'en': 'Customer details', 'fr': 'Informations du client'},
    'بيانات المجموعة': {'en': 'Group details', 'fr': 'Informations du groupe'},
    'بيانات المجموعة غير صالحة': {
      'en': 'Invalid group data',
      'fr': 'Données de groupe invalides',
    },
    'بيانات صنف جديد': {
      'en': 'New item details',
      'fr': 'Détails du nouvel article',
    },
    'بيع': {'en': 'Sale', 'fr': 'Vente'},
    'تأكيد': {'en': 'Confirm', 'fr': 'Confirmer'},
    'تأكيد الإنشاء': {'en': 'Confirm creation', 'fr': 'Confirmer la création'},
    'تأكيد الرقم والانضمام': {
      'en': 'Confirm the code and join',
      'fr': 'Confirmer le code et rejoindre',
    },
    'تأكيد الطلب • {p1}': {
      'en': 'Order confirmation • {p1}',
      'fr': 'Confirmation de commande • {p1}',
    },
    'تأكيد المغادرة': {'en': 'Confirm leaving', 'fr': 'Confirmer le départ'},
    'تاريخ التقرير: {p1}': {
      'en': 'Report date: {p1}',
      'fr': 'Date du rapport : {p1}',
    },
    'تاريخ الطلب: {p1}': {
      'en': 'Order date: {p1}',
      'fr': 'Date de commande : {p1}',
    },
    'تحت الصيانة': {'en': 'Under maintenance', 'fr': 'En maintenance'},
    'تحديث': {'en': 'Update', 'fr': 'Mettre à jour'},
    'تحديث الآن': {'en': 'Update now', 'fr': 'Mettre à jour maintenant'},
    'تحديث البيانات': {
      'en': 'Update details',
      'fr': 'Mettre à jour les informations',
    },
    'تحديث متوفر': {'en': 'Update available', 'fr': 'Mise à jour disponible'},
    'تحميل': {'en': 'Download', 'fr': 'Télécharger'},
    'تحميل الشعار': {'en': 'Upload the logo', 'fr': 'Téléverser le logo'},
    'تحويل بنكي': {'en': 'Bank transfer', 'fr': 'Virement bancaire'},
    'تراجع': {'en': 'Undo', 'fr': 'Annuler'},
    'ترقية الباقة': {'en': 'Upgrade plan', 'fr': 'Améliorer le forfait'},
    'تسجيل': {'en': 'Sign in', 'fr': 'Se connecter'},
    'تسجيل الخروج الآن': {
      'en': 'Log out now',
      'fr': 'Se déconnecter maintenant',
    },
    'تسجيل الدخول الآن': {'en': 'Log in now', 'fr': 'Se connecter maintenant'},
    'تسجيل الدخول باستخدام     ': {
      'en': 'Sign in with     ',
      'fr': 'Se connecter avec     ',
    },
    'تسجيل فاتورة جديدة': {
      'en': 'Register a new invoice',
      'fr': 'Enregistrer une nouvelle facture',
    },
    'تشغيل / إيقاف الفلاش': {
      'en': 'Toggle the flash',
      'fr': 'Activer / désactiver le flash',
    },
    'تصدير / مشاركة': {'en': 'Export / share', 'fr': 'Exporter / partager'},
    'تصدير إلى CSV': {'en': 'Export to CSV', 'fr': 'Exporter en CSV'},
    'تصدير إلى JSON': {'en': 'Export to JSON', 'fr': 'Exporter en JSON'},
    'تصدير الفواتير': {'en': 'Export invoices', 'fr': 'Exporter les factures'},
    'تصفح المتجر': {'en': 'Browse the store', 'fr': 'Parcourir la boutique'},
    'تصفية الفواتير': {'en': 'Filter invoices', 'fr': 'Filtrer les factures'},
    'تصل لجميع المستخدمين المشتركين': {
      'en': 'Reaches all subscribed users',
      'fr': 'Atteint tous les utilisateurs abonnés',
    },
    'تطبيق': {'en': 'Apply', 'fr': 'Appliquer'},
    'تطبيق إدارة الصيانة': {
      'en': 'Maintenance management app',
      'fr': 'Application de gestion de maintenance',
    },
    'تطبيق الإعدادات وإعادة حساب الأقساط': {
      'en': 'Apply settings and recalculate installments',
      'fr': 'Appliquer les paramètres et recalculer les échéances',
    },
    'تظهر الأماكن المرتبطة بالموقع المختار': {
      'en': 'Places linked to the selected site will appear',
      'fr': 'Les emplacements liés au site choisi apparaîtront',
    },
    'تعديل {p1}': {'en': 'Edit {p1}', 'fr': 'Modifier {p1}'},
    'تعديل الألوان': {'en': 'Edit colors', 'fr': 'Modifier les couleurs'},
    'تعديل القيمة': {'en': 'Edit the value', 'fr': 'Modifier la valeur'},
    'تعديل المقاسات': {'en': 'Edit sizes', 'fr': 'Modifier les tailles'},
    'تعديل المهمة': {'en': 'Edit the task', 'fr': 'Modifier la tâche'},
    'تعديل بيانات الباقة': {
      'en': 'Edit plan details',
      'fr': 'Modifier les informations du forfait',
    },
    'تعديل فاتورة': {'en': 'Edit invoice', 'fr': 'Modifier une facture'},
    'تعديل فترة السماح': {
      'en': 'Edit the grace period',
      'fr': 'Modifier le délai de grâce',
    },
    'تعديل نسبة الخصم': {
      'en': 'Edit the discount rate',
      'fr': 'Modifier le taux de remise',
    },
    'تعديل نسبة الضريبة': {
      'en': 'Edit the tax rate',
      'fr': 'Modifier le taux de taxe',
    },
    'تعذر إنشاء ملف PDF: {p1}': {
      'en': 'Could not create the PDF: {p1}',
      'fr': 'Impossible de créer le PDF : {p1}',
    },
    'تعذر استعادة المشتريات.': {
      'en': 'Could not restore purchases.',
      'fr': 'Impossible de restaurer les achats.',
    },
    'تعذر التحقق من حد الفواتير. حاول مرة أخرى.': {
      'en': 'Could not verify the invoice limit. Try again.',
      'fr': 'Impossible de vérifier la limite de factures. Réessayez.',
    },
    'تعذر تجهيز البرومبت: {p1}': {
      'en': 'Could not prepare the prompt: {p1}',
      'fr': 'Impossible de préparer le prompt : {p1}',
    },
    'تعذر تحديد خطتك الحالية. أعد تسجيل الدخول وحاول مرة أخرى.': {
      'en': 'Could not determine your current plan. Log in again and retry.',
      'fr':
          'Impossible de déterminer votre forfait actuel. Reconnectez-vous et réessayez.',
    },
    'تعذر تحميل أسعار الاشتراكات.': {
      'en': 'Could not load subscription prices.',
      'fr': 'Impossible de charger les prix des abonnements.',
    },
    'تعذر تحميل الأصول': {
      'en': 'Could not load assets',
      'fr': 'Impossible de charger les actifs',
    },
    'تعذر تحميل بيانات الخطة. حاول مرة أخرى.': {
      'en': 'Could not load plan data. Try again.',
      'fr': 'Impossible de charger les données du forfait. Réessayez.',
    },
    'تعذر تحميل بيانات المتجر': {
      'en': 'Could not load store data',
      'fr': 'Impossible de charger les données de la boutique',
    },
    'تعذر تحميل بيانات المجموعة': {
      'en': 'Could not load group data',
      'fr': 'Impossible de charger les données du groupe',
    },
    'تعذر تغيير الحالة: {p1}': {
      'en': 'Could not change the status: {p1}',
      'fr': 'Impossible de changer le statut : {p1}',
    },
    'تعذر تنفيذ الطلب. حاول مرة أخرى.': {
      'en': 'Could not place the order. Try again.',
      'fr': 'Impossible de passer la commande. Réessayez.',
    },
    'تعذر تهيئة الباقات: {p1}': {
      'en': 'Could not set up plans: {p1}',
      'fr': 'Impossible de configurer les forfaits : {p1}',
    },
    'تعذر حذف الإشعار محلياً: {p1}': {
      'en': 'Could not delete the local notification: {p1}',
      'fr': 'Impossible de supprimer la notification locale : {p1}',
    },
    'تعذر حذف الباقة: {p1}': {
      'en': 'Could not delete the plan: {p1}',
      'fr': 'Impossible de supprimer le forfait : {p1}',
    },
    'تعذر نسخ البرومبت: {p1}': {
      'en': 'Could not copy the prompt: {p1}',
      'fr': 'Impossible de copier le prompt : {p1}',
    },
    'تعذرت استعادة المشتريات حاليًا.': {
      'en': 'Cannot restore purchases right now.',
      'fr': 'Impossible de restaurer les achats pour le moment.',
    },
    'تغيير': {'en': 'Change', 'fr': 'Changer'},
    'تغيير اسم المجموعة': {
      'en': 'Change the group name',
      'fr': 'Changer le nom du groupe',
    },
    'تفاصيل الفاتورة': {'en': 'Invoice details', 'fr': 'Détails de la facture'},
    'تفاصيل المجموعة': {'en': 'Group details', 'fr': 'Détails du groupe'},
    'تفاصيل المرتجع': {'en': 'Return details', 'fr': 'Détails du retour'},
    'تفعيل خيارات المقاسات والألوان': {
      'en': 'Enable size and color options',
      'fr': 'Activer les options de taille et de couleur',
    },
    'تقرير PDF': {'en': 'PDF report', 'fr': 'Rapport PDF'},
    'تقرير أصول الموقع: {p1}': {
      'en': 'Site assets report: {p1}',
      'fr': 'Rapport des actifs du site : {p1}',
    },
    'تقرير أعمال الموقع': {
      'en': 'Site works report',
      'fr': 'Rapport des travaux du site',
    },
    'تقرير الأصناف المخزنية': {
      'en': 'Inventory items report',
      'fr': 'Rapport des articles en stock',
    },
    'تقرير الحضور والانصراف اليومي': {
      'en': 'Daily attendance report',
      'fr': 'Rapport de présence quotidien',
    },
    'تقسيط': {'en': 'Installments', 'fr': 'Paiement échelonné'},
    'تكلفة: {p1}': {'en': 'Cost: {p1}', 'fr': 'Coût : {p1}'},
    'تم': {'en': 'Done', 'fr': 'Terminé'},
    'تم إرسال الإشعار، وما زال محفوظاً لإعادة إرساله': {
      'en': 'The notification was sent and is still saved for resending',
      'fr':
          'La notification a été envoyée et reste enregistrée pour un nouvel envoi',
    },
    'تم إرسال رسالتك بنجاح 🙏': {
      'en': 'Your message was sent successfully 🙏',
      'fr': 'Votre message a été envoyé avec succès 🙏',
    },
    'تم إضافة التعليق': {
      'en': 'The comment was added',
      'fr': 'Le commentaire a été ajouté',
    },
    'تم إلغاء الطلب': {
      'en': 'The order was cancelled',
      'fr': 'La commande a été annulée',
    },
    'تم إلغاء الطلب بنجاح': {
      'en': 'The order was cancelled successfully',
      'fr': 'La commande a été annulée avec succès',
    },
    'تم اختيار {p1} لون': {
      'en': '{p1} colors selected',
      'fr': '{p1} couleurs sélectionnées',
    },
    'تم اختيار {p1} مقاس': {
      'en': '{p1} sizes selected',
      'fr': '{p1} tailles sélectionnées',
    },
    'تم اختيار الفاتورة الأصلية: {p1}': {
      'en': 'Original invoice selected: {p1}',
      'fr': 'Facture originale sélectionnée : {p1}',
    },
    'تم استرداد المبلغ': {
      'en': 'The amount was refunded',
      'fr': 'Le montant a été remboursé',
    },
    'تم الإلغاء: {p1}': {'en': 'Cancelled: {p1}', 'fr': 'Annulé : {p1}'},
    'تم الإنشاء!': {'en': 'Created!', 'fr': 'Créé !'},
    'تم التأكيد': {'en': 'Confirmed', 'fr': 'Confirmé'},
    'تم التأكيد ✅': {'en': 'Confirmed ✅', 'fr': 'Confirmé ✅'},
    'تم التحديث بواسطة: {p1}': {
      'en': 'Updated by: {p1}',
      'fr': 'Mis à jour par : {p1}',
    },
    'تم التحديث!': {'en': 'Updated!', 'fr': 'Mis à jour !'},
    'تم التطوير بواسطة': {'en': 'Developed by', 'fr': 'Développé par'},
    'تم التوصيل': {'en': 'Delivered', 'fr': 'Livré'},
    'تم الحفظ بنجاح': {
      'en': 'Saved successfully',
      'fr': 'Enregistré avec succès',
    },
    'تم الدفع': {'en': 'Paid', 'fr': 'Payé'},
    'تم الشحن': {'en': 'Shipped', 'fr': 'Expédié'},
    'تم العثور على {p1} نتيجة': {
      'en': '{p1} results found',
      'fr': '{p1} résultats trouvés',
    },
    'تم النسخ ✅': {'en': 'Copied ✅', 'fr': 'Copié ✅'},
    'تم تأكيد المهمة بنجاح': {
      'en': 'The task was confirmed successfully',
      'fr': 'La tâche a été confirmée avec succès',
    },
    'تم تأكيد طلبك بنجاح! 🎉': {
      'en': 'Your order was confirmed successfully! 🎉',
      'fr': 'Votre commande a été confirmée avec succès ! 🎉',
    },
    'تم تحديث إعدادات متجرك بنجاح.': {
      'en': 'Your store settings were updated successfully.',
      'fr': 'Les paramètres de votre boutique ont été mis à jour avec succès.',
    },
    'تم تحديث الحالة بنجاح': {
      'en': 'The status was updated successfully',
      'fr': 'Le statut a été mis à jour avec succès',
    },
    'تم تحديث السعر بنجاح.': {
      'en': 'The price was updated successfully.',
      'fr': 'Le prix a été mis à jour avec succès.',
    },
    'تم تسجيل الخروج بالفعل': {
      'en': 'Already logged out',
      'fr': 'Déjà déconnecté',
    },
    'تم تسجيل الخروج بنجاح. مدة العمل: {p1} دقيقة': {
      'en': 'Logged out successfully. Working time: {p1} minutes',
      'fr': 'Déconnexion réussie. Temps de travail : {p1} minutes',
    },
    'تم تسجيل الدخول بنجاح': {
      'en': 'Logged in successfully',
      'fr': 'Connexion réussie',
    },
    'تم تسجيل بصمة الوجه بنجاح.': {
      'en': 'Face print registered successfully.',
      'fr': 'Empreinte faciale enregistrée avec succès.',
    },
    'تم تصدير الفواتير إلى CSV': {
      'en': 'Invoices exported to CSV',
      'fr': 'Factures exportées en CSV',
    },
    'تم تصدير الفواتير إلى JSON': {
      'en': 'Invoices exported to JSON',
      'fr': 'Factures exportées en JSON',
    },
    'تم تعليق المجموعة': {
      'en': 'The group has been suspended',
      'fr': 'Le groupe a été suspendu',
    },
    'تم حذف الباقة.': {
      'en': 'The plan was deleted.',
      'fr': 'Le forfait a été supprimé.',
    },
    'تم حذف البلاغ': {
      'en': 'The report was deleted',
      'fr': 'Le signalement a été supprimé',
    },
    'تم حذف التعليق': {
      'en': 'The comment was deleted',
      'fr': 'Le commentaire a été supprimé',
    },
    'تم حفظ الإعدادات بنجاح': {
      'en': 'The settings were saved successfully',
      'fr': 'Les paramètres ont été enregistrés avec succès',
    },
    'تم حفظ الباقة.': {
      'en': 'The plan was saved.',
      'fr': 'Le forfait a été enregistré.',
    },
    'تم حفظ الصلاحيات بنجاح ✅': {
      'en': 'Permissions saved successfully ✅',
      'fr': 'Autorisations enregistrées avec succès ✅',
    },
    'تم حفظ الفاتورة بنجاح': {
      'en': 'The invoice was saved successfully',
      'fr': 'La facture a été enregistrée avec succès',
    },
    'تم حفظ عرض السعر': {
      'en': 'The quotation was saved',
      'fr': 'Le devis a été enregistré',
    },
    'تم رفض إذن الموقع، لا يمكن تسجيل الحضور بدون الموقع': {
      'en':
          'Location permission denied; attendance cannot be recorded without location',
      'fr':
          'Autorisation de localisation refusée ; la présence ne peut être enregistrée sans localisation',
    },
    'تم مسح {p1} سجل حضور منتهي بنجاح': {
      'en': '{p1} expired attendance records cleared successfully',
      'fr': '{p1} enregistrements de présence expirés effacés avec succès',
    },
    'تم ملء الاسم من الكود، راجع البيانات': {
      'en': 'Name filled from the code; review the details',
      'fr': 'Nom rempli à partir du code ; vérifiez les informations',
    },
    'تم نسخ البرومبت وفتح {p1} — الصقه هناك.': {
      'en': 'Prompt copied and {p1} opened — paste it there.',
      'fr': 'Prompt copié et {p1} ouvert — collez-le là-bas.',
    },
    'تم نسخ البرومبت — الصقه في {p1}': {
      'en': 'Prompt copied — paste it in {p1}',
      'fr': 'Prompt copié — collez-le dans {p1}',
    },
    'تم نسخ البرومبت. الصقه في {p1}': {
      'en': 'Prompt copied. Paste it in {p1}',
      'fr': 'Prompt copié. Collez-le dans {p1}',
    },
    'تم نسخ برومبت المنتج والسعر': {
      'en': 'Product and price prompt copied',
      'fr': 'Prompt produit et prix copié',
    },
    'تمت تهيئة الباقات بنجاح.': {
      'en': 'Plans set up successfully.',
      'fr': 'Forfaits configurés avec succès.',
    },
    'تهيئة الباقات الافتراضية': {
      'en': 'Set up default plans',
      'fr': 'Configurer les forfaits par défaut',
    },
    'توقيت انشاء البلاغ': {
      'en': 'Report creation time',
      'fr': 'Heure de création du signalement',
    },
    'توقيت انشاء المهمة:': {
      'en': 'Task creation time:',
      'fr': 'Heure de création de la tâche :',
    },
    'توليد كود جديد': {
      'en': 'Generate a new code',
      'fr': 'Générer un nouveau code',
    },
    'جاري الحفظ...': {'en': 'Saving...', 'fr': 'Enregistrement...'},
    'جاري المعالجة...': {'en': 'Processing...', 'fr': 'Traitement...'},
    'جاري تحميل الباقات...': {
      'en': 'Loading plans...',
      'fr': 'Chargement des forfaits...',
    },
    'جاري تحميل السعر...': {
      'en': 'Loading price...',
      'fr': 'Chargement du prix...',
    },
    'جاري رفع الصور...': {
      'en': 'Uploading photos...',
      'fr': 'Téléversement des photos...',
    },
    'جارٍ الإرسال...': {'en': 'Sending...', 'fr': 'Envoi...'},
    'جارٍ التحقق من المنتجات وحد الخطة، حاول مرة أخرى بعد لحظة.': {
      'en': 'Verifying products and the plan limit; try again in a moment.',
      'fr':
          'Vérification des produits et de la limite du forfait ; réessayez dans un instant.',
    },
    'جارٍ الحفظ': {'en': 'Saving', 'fr': 'Enregistrement'},
    'جارٍ تجهيز PDF الحراري للمشاركة...': {
      'en': 'Preparing thermal PDF for sharing...',
      'fr': 'Préparation du PDF thermique pour le partage...',
    },
    'جارٍ تجهيز نسخة A4 للطباعة...': {
      'en': 'Preparing the A4 version for printing...',
      'fr': 'Préparation de la version A4 pour impression...',
    },
    'جارٍ تجهيز نسخة A4 للمشاركة...': {
      'en': 'Preparing the A4 version for sharing...',
      'fr': 'Préparation de la version A4 pour le partage...',
    },
    'جارٍ تحميل بيانات حد المنتجات...': {
      'en': 'Loading product limit data...',
      'fr': 'Chargement des données de limite de produits...',
    },
    'جارٍ تنفيذ الطلب...': {
      'en': 'Placing the order...',
      'fr': 'Passation de la commande...',
    },
    'جارٍ حذف الفاتورة...': {
      'en': 'Deleting the invoice...',
      'fr': 'Suppression de la facture...',
    },
    'جاهز للاستعلام عن {p1}': {
      'en': 'Ready to query {p1}',
      'fr': 'Prêt à interroger {p1}',
    },
    'جدولة المدفوعات': {
      'en': 'Payment schedule',
      'fr': 'Échéancier des paiements',
    },
    'جديد': {'en': 'New', 'fr': 'Nouveau'},
    'جرب لمدة شهر مجانًا': {
      'en': 'Try it free for a month',
      'fr': 'Essayez gratuitement pendant un mois',
    },
    'جزئي': {'en': 'Partial', 'fr': 'Partiel'},
    'حالة الأقساط': {'en': 'Installments status', 'fr': 'Statut des échéances'},
    'حالة التأكيد': {
      'en': 'Confirmation status',
      'fr': 'Statut de confirmation',
    },
    'حالة الطلب': {'en': 'Order status', 'fr': 'Statut de la commande'},
    'حالة العطل: ': {
      'en': 'Malfunction status: ',
      'fr': 'Statut de la panne : ',
    },
    'حد أقصى لعدد الفواتير': {
      'en': 'Maximum number of invoices',
      'fr': 'Nombre maximum de factures',
    },
    'حد الأعضاء': {'en': 'Members limit', 'fr': 'Limite de membres'},
    'حدث خطأ أثناء إعداد التقرير: {p1}': {
      'en': 'An error occurred while preparing the report: {p1}',
      'fr': 'Une erreur est survenue lors de la préparation du rapport : {p1}',
    },
    'حدث خطأ أثناء التعديل: {p1}': {
      'en': 'An error occurred while editing: {p1}',
      'fr': 'Une erreur est survenue lors de la modification : {p1}',
    },
    'حدث خطأ أثناء تجهيز البرومبت: {p1}': {
      'en': 'An error occurred while preparing the prompt: {p1}',
      'fr': 'Une erreur est survenue lors de la préparation du prompt : {p1}',
    },
    'حدث خطأ أثناء تسجيل الخروج: {p1}': {
      'en': 'An error occurred while logging out: {p1}',
      'fr': 'Une erreur est survenue lors de la déconnexion : {p1}',
    },
    'حدث خطأ أثناء تسجيل الدخول: {p1}': {
      'en': 'An error occurred while logging in: {p1}',
      'fr': 'Une erreur est survenue lors de la connexion : {p1}',
    },
    'حدث خطأ أثناء جلب البيانات: {p1}': {
      'en': 'An error occurred while fetching data: {p1}',
      'fr':
          'Une erreur est survenue lors de la récupération des données : {p1}',
    },
    'حدث خطأ أثناء قراءة الكود': {
      'en': 'An error occurred while reading the code',
      'fr': 'Une erreur est survenue lors de la lecture du code',
    },
    'حدث خطأ في خدمة الدفع.': {
      'en': 'An error occurred in the payment service.',
      'fr': 'Une erreur est survenue dans le service de paiement.',
    },
    'حدث خطأ: {p1}': {
      'en': 'An error occurred: {p1}',
      'fr': 'Une erreur est survenue : {p1}',
    },
    'حدث خطأ، حاول مرة أخرى': {
      'en': 'An error occurred, try again',
      'fr': 'Une erreur est survenue, réessayez',
    },
    'حذف الإشعار': {
      'en': 'Delete the notification',
      'fr': 'Supprimer la notification',
    },
    'حذف الباقة': {'en': 'Delete the plan', 'fr': 'Supprimer le forfait'},
    'حذف البلاغ': {'en': 'Delete the report', 'fr': 'Supprimer le signalement'},
    'حذف التعليق': {
      'en': 'Delete the comment',
      'fr': 'Supprimer le commentaire',
    },
    'حذف الشعار': {'en': 'Delete the logo', 'fr': 'Supprimer le logo'},
    'حذف الفاتورة': {'en': 'Delete the invoice', 'fr': 'Supprimer la facture'},
    'حذف المهمة': {'en': 'Delete the task', 'fr': 'Supprimer la tâche'},
    'حذف باقة {p1}؟': {
      'en': 'Delete plan {p1}?',
      'fr': 'Supprimer le forfait {p1} ?',
    },
    'حراري': {'en': 'Thermal', 'fr': 'Thermique'},
    'حرارية': {'en': 'Thermal', 'fr': 'Thermique'},
    'حفظ الباقة': {'en': 'Save the plan', 'fr': 'Enregistrer le forfait'},
    'حفظ التغييرات': {
      'en': 'Save changes',
      'fr': 'Enregistrer les modifications',
    },
    'حفظ التغييرات ({p1})': {
      'en': 'Save changes ({p1})',
      'fr': 'Enregistrer les modifications ({p1})',
    },
    'حفظ الصلاحيات': {
      'en': 'Save permissions',
      'fr': 'Enregistrer les autorisations',
    },
    'حفظ المهمة': {'en': 'Save the task', 'fr': 'Enregistrer la tâche'},
    'حفظ عرض السعر': {'en': 'Save the quotation', 'fr': 'Enregistrer le devis'},
    'حفظ كافة الإعدادات': {
      'en': 'Save all settings',
      'fr': 'Enregistrer tous les paramètres',
    },
    'حفظ وإنشاء المتجر': {
      'en': 'Save and create the store',
      'fr': 'Enregistrer et créer la boutique',
    },
    'حفظ وطباعة الفاتورة': {
      'en': 'Save and print the invoice',
      'fr': 'Enregistrer et imprimer la facture',
    },
    'حُذف محلياً، لكن تعذر حذفه من Firestore': {
      'en': 'Deleted locally, but could not delete from Firestore',
      'fr': 'Supprimé localement, mais impossible de supprimer dans Firestore',
    },
    'خروج (-)': {'en': 'Check-out (-)', 'fr': 'Départ (-)'},
    'خصم {p1}%': {'en': 'Discount {p1}%', 'fr': 'Remise {p1} %'},
    'خطأ': {'en': 'Error', 'fr': 'Erreur'},
    'خطأ في إنشاء التقرير: {p1}': {
      'en': 'Error creating the report: {p1}',
      'fr': 'Erreur lors de la création du rapport : {p1}',
    },
    'خطأ في إنشاء تقرير النطاق: {p1}': {
      'en': 'Error creating the range report: {p1}',
      'fr': 'Erreur lors de la création du rapport de plage : {p1}',
    },
    'خطأ في الحذف: {p1}': {
      'en': 'Deletion error: {p1}',
      'fr': 'Erreur de suppression : {p1}',
    },
    'خطأ في تحديث السعر: {p1}': {
      'en': 'Price update error: {p1}',
      'fr': 'Erreur de mise à jour du prix : {p1}',
    },
    'خطأ في تحميل الأعضاء: {p1}': {
      'en': 'Error loading members: {p1}',
      'fr': 'Erreur de chargement des membres : {p1}',
    },
    'خطأ في تحميل البيانات: {p1}': {
      'en': 'Error loading data: {p1}',
      'fr': 'Erreur de chargement des données : {p1}',
    },
    'خطأ في حذف الشعار: {p1}': {
      'en': 'Error deleting the logo: {p1}',
      'fr': 'Erreur de suppression du logo : {p1}',
    },
    'خطأ في رفع الشعار: {p1}': {
      'en': 'Error uploading the logo: {p1}',
      'fr': 'Erreur de téléversement du logo : {p1}',
    },
    'خطأ في رفع الصور: {p1}': {
      'en': 'Error uploading photos: {p1}',
      'fr': 'Erreur de téléversement des photos : {p1}',
    },
    'خطأ: {p1}': {'en': 'Error: {p1}', 'fr': 'Erreur : {p1}'},
    'خطوة اختيارية لزيادة أمان الحساب': {
      'en': 'An optional step to increase account security',
      'fr': 'Étape facultative pour renforcer la sécurité du compte',
    },
    'خيارات البحث': {'en': 'Search options', 'fr': 'Options de recherche'},
    'خيارات المنتج (اختياري)': {
      'en': 'Product options (optional)',
      'fr': 'Options du produit (facultatif)',
    },
    'دخول (+)': {'en': 'Check-in (+)', 'fr': 'Arrivée (+)'},
    'درجة الخطورة': {'en': 'Severity level', 'fr': 'Niveau de gravité'},
    'دعوة آمنة': {'en': 'Secure invitation', 'fr': 'Invitation sécurisée'},
    'دعوة المجموعة': {'en': 'Group invitation', 'fr': 'Invitation au groupe'},
    'دعوة انضمام للمجموعة': {
      'en': 'Group join invitation',
      'fr': 'Invitation à rejoindre le groupe',
    },
    'دفع سنوي': {'en': 'Annual payment', 'fr': 'Paiement annuel'},
    'دفع شهري': {'en': 'Monthly payment', 'fr': 'Paiement mensuel'},
    'رأيك يهمنا ❤️': {
      'en': 'Your opinion matters ❤️',
      'fr': 'Votre avis compte ❤️',
    },
    'رابط المتجر: {p1}': {
      'en': 'Store link: {p1}',
      'fr': 'Lien de la boutique : {p1}',
    },
    'رجوع': {'en': 'Back', 'fr': 'Retour'},
    'رسالة جديدة': {'en': 'New message', 'fr': 'Nouveau message'},
    'رسوم الشحن': {'en': 'Shipping fees', 'fr': 'Frais de livraison'},
    'رسوم الشحن لا يمكن أن تكون سالبة': {
      'en': 'Shipping fees cannot be negative',
      'fr': 'Les frais de livraison ne peuvent pas être négatifs',
    },
    'رسوم الشحن يجب أن تكون رقمًا صالحًا': {
      'en': 'Shipping fees must be a valid number',
      'fr': 'Les frais de livraison doivent être un nombre valide',
    },
    'رقم الطلب: #{p1}': {'en': 'Order No.: #{p1}', 'fr': 'Commande n° : {p1}'},
    'رقم العضو': {'en': 'Member number', 'fr': 'Numéro de membre'},
    'رقم الفاتورة': {'en': 'Invoice number', 'fr': 'Numéro de facture'},
    'رقم المنتج (SKU)': {
      'en': 'Product number (SKU)',
      'fr': 'Numéro de produit (SKU)',
    },
    'رقم الهاتف': {'en': 'Phone number', 'fr': 'Numéro de téléphone'},
    'رقم الهاتف مطلوب': {
      'en': 'Phone number is required',
      'fr': 'Le numéro de téléphone est requis',
    },
    'رقم الواتساب': {'en': 'WhatsApp number', 'fr': 'Numéro WhatsApp'},
    'رقم الواتساب (اختياري)': {
      'en': 'WhatsApp number (optional)',
      'fr': 'Numéro WhatsApp (facultatif)',
    },
    'رقم غير صحيح': {'en': 'Invalid number', 'fr': 'Numéro invalide'},
    'رقم: {p1}': {'en': 'Number: {p1}', 'fr': 'Numéro : {p1}'},
    'زيادة التقسيط:': {
      'en': 'Increase installments:',
      'fr': 'Augmenter les échéances :',
    },
    'سجل الأعمال والصيانة': {
      'en': 'Works & maintenance log',
      'fr': 'Journal des travaux et de la maintenance',
    },
    'سجل التحديثات': {'en': 'Update log', 'fr': 'Journal des mises à jour'},
    'سجل الحركات': {'en': 'Movement log', 'fr': 'Journal des mouvements'},
    'سجل الحضور اليومي': {
      'en': 'Daily attendance log',
      'fr': 'Journal de présence quotidien',
    },
    'سجل الدخول للمتابعة': {
      'en': 'Log in to continue',
      'fr': 'Connectez-vous pour continuer',
    },
    'سجّل أصلًا جديدًا': {
      'en': 'Register a new asset',
      'fr': 'Enregistrer un nouvel actif',
    },
    'سعر إقليمي من Google Play • عرض فقط على الويب': {
      'en': 'Regional price from Google Play • web display only',
      'fr': 'Prix régional Google Play • affichage web uniquement',
    },
    'سعر البيع': {'en': 'Sale price', 'fr': 'Prix de vente'},
    'سعر البيع:': {'en': 'Sale price:', 'fr': 'Prix de vente :'},
    'سعر المتجر: {p1} ': {
      'en': 'Store price: {p1} ',
      'fr': 'Prix boutique : {p1} ',
    },
    'سعر الوحدة': {'en': 'Unit price', 'fr': 'Prix unitaire'},
    'سنقوم بالتواصل معك قريباً لتأكيد الطلب وترتيب التوصيل.': {
      'en':
          'We will contact you soon to confirm the order and arrange delivery.',
      'fr':
          'Nous vous contacterons bientôt pour confirmer la commande et organiser la livraison.',
    },
    'سنوي': {'en': 'Yearly', 'fr': 'Annuel'},
    'سيؤدي ذلك إلى حذف إعدادات الباقة من قاعدة البيانات.': {
      'en': 'This will delete the plan settings from the database.',
      'fr': 'Cela supprimera les paramètres du forfait de la base de données.',
    },
    'سيُحفظ الإشعار ويمكنك إعادة إرساله في أي وقت': {
      'en': 'The notification will be saved and you can resend it anytime',
      'fr':
          'La notification sera enregistrée et vous pourrez la renvoyer à tout moment',
    },
    'شارك المتجر مع عملائك وأصدقائك': {
      'en': 'Share the store with your customers and friends',
      'fr': 'Partagez la boutique avec vos clients et amis',
    },
    'شحن: {p1}': {'en': 'Shipping: {p1}', 'fr': 'Livraison : {p1}'},
    'شراء': {'en': 'Purchase', 'fr': 'Acheter'},
    'شعار المتجر': {'en': 'Store logo', 'fr': 'Logo de la boutique'},
    'شكراً لتعاملكم معنا': {
      'en': 'Thank you for dealing with us',
      'fr': 'Merci de votre confiance',
    },
    'شهري': {'en': 'Monthly', 'fr': 'Mensuel'},
    'شوف متجرك زي ما العميل بيشوفه': {
      'en': 'See your store the way your customer sees it',
      'fr': 'Voyez votre boutique comme votre client la voit',
    },
    'صرف': {'en': 'Issue', 'fr': 'Sortie'},
    'صرف كمية': {'en': 'Issue quantity', 'fr': 'Sortir une quantité'},
    'صفحة {p1} من {p2}': {
      'en': 'Page {p1} of {p2}',
      'fr': 'Page {p1} sur {p2}',
    },
    'صنف غير مسمى': {'en': 'Unnamed item', 'fr': 'Article sans nom'},
    'صنف يباع بالوزن': {
      'en': 'Item sold by weight',
      'fr': 'Article vendu au poids',
    },
    'صور المنتج في المتجر': {
      'en': 'Product images in the store',
      'fr': 'Images du produit dans la boutique',
    },
    'طابعة A4': {'en': 'A4 printer', 'fr': 'Imprimante A4'},
    'طابعة حرارية': {'en': 'Thermal printer', 'fr': 'Imprimante thermique'},
    'طارئ': {'en': 'Emergency', 'fr': 'Urgence'},
    'طباعة PDF': {'en': 'Print PDF', 'fr': 'Imprimer le PDF'},
    'طباعة QR': {'en': 'Print QR', 'fr': 'Imprimer le QR'},
    'طريقة الدفع': {'en': 'Payment method', 'fr': 'Mode de paiement'},
    'طلب {p1}': {'en': 'Order {p1}', 'fr': 'Commande {p1}'},
    'طلبات المتجر': {'en': 'Store orders', 'fr': 'Commandes de la boutique'},
    'طلباتي': {'en': 'My orders', 'fr': 'Mes commandes'},
    'طوّر إدارة أعمالك واستفد من الأدوات والحدود التي تناسبك.': {
      'en':
          'Upgrade your business management and benefit from the tools and limits that suit you.',
      'fr':
          'Développez la gestion de votre entreprise et profitez des outils et limites adaptés à vos besoins.',
    },
    'عاجل': {'en': 'Urgent', 'fr': 'Urgent'},
    'عادي': {'en': 'Normal', 'fr': 'Normal'},
    'عدد فواتير البيع': {
      'en': 'Number of sales invoices',
      'fr': 'Nombre de factures de vente',
    },
    'عدد، قطعة، كيلو، متر...': {
      'en': 'Count, piece, kilo, meter...',
      'fr': 'Nombre, pièce, kilo, mètre...',
    },
    'عرض الأصول حسب الموقع': {
      'en': 'View assets by site',
      'fr': 'Voir les actifs par site',
    },
    'عرض التعليقات': {'en': 'View comments', 'fr': 'Voir les commentaires'},
    'عرض السلة': {'en': 'View the cart', 'fr': 'Voir le panier'},
    'عرض الكل': {'en': 'View all', 'fr': 'Voir tout'},
    'عرض سعر': {'en': 'Quotation', 'fr': 'Devis'},
    'عرض شبكي': {'en': 'Grid view', 'fr': 'Vue en grille'},
    'عرض قائمة': {'en': 'List view', 'fr': 'Vue en liste'},
    'عرض كل الأعمال': {'en': 'View all works', 'fr': 'Voir tous les travaux'},
    'عرض كل الأعمال — {p1}': {
      'en': 'View all works — {p1}',
      'fr': 'Voir tous les travaux — {p1}',
    },
    'عضو': {'en': 'Member', 'fr': 'Membre'},
    'عطل': {'en': 'Malfunction', 'fr': 'Panne'},
    'علامة مميزة: {p1}': {
      'en': 'Distinctive mark: {p1}',
      'fr': 'Marque distinctive : {p1}',
    },
    'عميل غير محدد': {
      'en': 'Unspecified customer',
      'fr': 'Client non spécifié',
    },
    'عناصر الطلب': {'en': 'Order items', 'fr': 'Éléments de la commande'},
    'عنوان التوصيل': {'en': 'Delivery address', 'fr': 'Adresse de livraison'},
    'غير متاح': {'en': 'Not available', 'fr': 'Non disponible'},
    'غير متوفر': {'en': 'Not available', 'fr': 'Indisponible'},
    'غير متوفر حالياً': {
      'en': 'Currently unavailable',
      'fr': 'Actuellement indisponible',
    },
    'غير محدد': {'en': 'Not specified', 'fr': 'Non spécifié'},
    'غير محدود': {'en': 'Unlimited', 'fr': 'Illimité'},
    'غير مسموح': {'en': 'Not allowed', 'fr': 'Non autorisé'},
    'غير معروف': {'en': 'Unknown', 'fr': 'Inconnu'},
    'غير نشط': {'en': 'Inactive', 'fr': 'Inactif'},
    'فاتورة بيع': {'en': 'Sales invoice', 'fr': 'Facture de vente'},
    'فاتورة صيانة': {
      'en': 'Maintenance invoice',
      'fr': 'Facture de maintenance',
    },
    'فترة السماح': {'en': 'Grace period', 'fr': 'Délai de grâce'},
    'فرع بدون اسم': {'en': 'Unnamed branch', 'fr': 'Branche sans nom'},
    'فريق العمل': {'en': 'Work team', 'fr': 'Équipe de travail'},
    'فشل': {'en': 'Failed', 'fr': 'Échec'},
    'فوري': {'en': 'Immediate', 'fr': 'Immédiat'},
    'في انتظار التأكيد ⏳': {
      'en': 'Awaiting confirmation ⏳',
      'fr': 'En attente de confirmation ⏳',
    },
    'قم بملء جميع الفلاتر لعرض سجل الأعمال': {
      'en': 'Fill in all filters to display the works log',
      'fr': 'Remplissez tous les filtres pour afficher le journal des travaux',
    },
    'قيد الانتظار': {'en': 'Pending', 'fr': 'En attente'},
    'قيد التجهيز': {'en': 'Being prepared', 'fr': 'En préparation'},
    'كاش': {'en': 'Cash', 'fr': 'Espèces'},
    'كل الأعمال': {'en': 'All works', 'fr': 'Tous les travaux'},
    'كود: {p1}': {'en': 'Code: {p1}', 'fr': 'Code : {p1}'},
    'لا': {'en': 'No', 'fr': 'Non'},
    'لا توجد': {'en': 'None', 'fr': 'Aucun'},
    'لا توجد أصناف': {'en': 'No items', 'fr': 'Aucun article'},
    'لا توجد أصناف في المخزون': {
      'en': 'No items in inventory',
      'fr': 'Aucun article en stock',
    },
    'لا توجد أصناف محذوفة': {
      'en': 'No deleted items',
      'fr': 'Aucun article supprimé',
    },
    'لا توجد أصول': {'en': 'No assets', 'fr': 'Aucun actif'},
    'لا توجد أصول لإنشاء ملف PDF': {
      'en': 'No assets to create a PDF',
      'fr': 'Aucun actif pour créer un PDF',
    },
    'لا توجد أصول مسجلة في موقع {p1}': {
      'en': 'No assets registered at site {p1}',
      'fr': 'Aucun actif enregistré sur le site {p1}',
    },
    'لا توجد أعمال في هذا الشهر': {
      'en': 'No works this month',
      'fr': 'Aucun travail ce mois-ci',
    },
    'لا توجد أعمال في هذه الفترة': {
      'en': 'No works in this period',
      'fr': 'Aucun travail sur cette période',
    },
    'لا توجد أعمال لهذا الأصل': {
      'en': 'No works for this asset',
      'fr': 'Aucun travail pour cet actif',
    },
    'لا توجد أعمال لهذا النطاق': {
      'en': 'No works for this range',
      'fr': 'Aucun travail pour cette plage',
    },
    'لا توجد أماكن متاحة': {
      'en': 'No places available',
      'fr': 'Aucun emplacement disponible',
    },
    'لا توجد إشعارات مضافة حالياً': {
      'en': 'No notifications added yet',
      'fr': 'Aucune notification ajoutée pour le moment',
    },
    'لا توجد اختيارات محفوظة بعد': {
      'en': 'No saved choices yet',
      'fr': 'Aucun choix enregistré pour le moment',
    },
    'لا توجد باقات نشطة حاليًا': {
      'en': 'No active plans currently',
      'fr': 'Aucun forfait actif actuellement',
    },
    'لا توجد بنود صيانة': {
      'en': 'No maintenance lines',
      'fr': 'Aucune ligne de maintenance',
    },
    'لا توجد بيانات لتصديرها': {
      'en': 'No data to export',
      'fr': 'Aucune donnée à exporter',
    },
    'لا توجد بيانات مرتبطة بهذه المجموعة': {
      'en': 'No data linked to this group',
      'fr': 'Aucune donnée liée à ce groupe',
    },
    'لا توجد تعليقات بعد': {
      'en': 'No comments yet',
      'fr': 'Aucun commentaire pour le moment',
    },
    'لا توجد حركات مسجلة': {
      'en': 'No movements recorded',
      'fr': 'Aucun mouvement enregistré',
    },
    'لا توجد حركات مسجلة لتصديرها': {
      'en': 'No recorded movements to export',
      'fr': 'Aucun mouvement enregistré à exporter',
    },
    'لا توجد رسائل حتى الآن': {
      'en': 'No messages yet',
      'fr': 'Aucun message pour le moment',
    },
    'لا توجد صور مرفوعة': {
      'en': 'No uploaded photos',
      'fr': 'Aucune photo téléversée',
    },
    'لا توجد طلبات حالياً': {
      'en': 'No orders currently',
      'fr': 'Aucune commande actuellement',
    },
    'لا توجد مجموعات حالياً': {
      'en': 'No groups currently',
      'fr': 'Aucun groupe actuellement',
    },
    'لا توجد معدات متاحة': {
      'en': 'No equipment available',
      'fr': 'Aucun équipement disponible',
    },
    'لا توجد منتجات متاحة': {
      'en': 'No products available',
      'fr': 'Aucun produit disponible',
    },
    'لا توجد مهام': {'en': 'No tasks', 'fr': 'Aucune tâche'},
    'لا توجد مهام ثابتة حالياً': {
      'en': 'No recurring tasks currently',
      'fr': 'Aucune tâche récurrente actuellement',
    },
    'لا توجد مواقع متاحة': {
      'en': 'No sites available',
      'fr': 'Aucun site disponible',
    },
    'لا توجد نتائج لـ "{p1}"': {
      'en': 'No results for "{p1}"',
      'fr': 'Aucun résultat pour « {p1} »',
    },
    'لا توجد نتائج مطابقة': {
      'en': 'No matching results',
      'fr': 'Aucun résultat correspondant',
    },
    'لا يمكن أن تكون سالبة': {
      'en': 'Cannot be negative',
      'fr': 'Ne peut pas être négatif',
    },
    'لا يمكن أن يكون سالبًا': {
      'en': 'Cannot be negative',
      'fr': 'Ne peut pas être négatif',
    },
    'لا يمكن بيع كمية أكبر من الكمية المخزنية': {
      'en': 'Cannot sell more than the stocked quantity',
      'fr': 'Impossible de vendre plus que la quantité en stock',
    },
    'لا يمكن حذف فاتورة بدون معرف.': {
      'en': 'Cannot delete an invoice without an ID.',
      'fr': 'Impossible de supprimer une facture sans identifiant.',
    },
    'لا يوجد': {'en': 'None', 'fr': 'Aucun'},
    'لا يوجد سجل تحديثات': {
      'en': 'No update log',
      'fr': 'Aucun journal de mise à jour',
    },
    'لاحقاً': {'en': 'Later', 'fr': 'Plus tard'},
    'لاحقًا': {'en': 'Later', 'fr': 'Plus tard'},
    'لتعديل اسم المجموعة اضغط هنا.': {
      'en': 'To rename the group, tap here.',
      'fr': 'Pour renommer le groupe, appuyez ici.',
    },
    'لقد وصلت إلى الحد الأقصى لعدد الفواتير في هذا الشهر. ': {
      'en': 'You have reached the maximum number of invoices this month. ',
      'fr': 'Vous avez atteint le nombre maximum de factures ce mois-ci. ',
    },
    'لقد وصلت إلى الحد الأقصى للمجموعات': {
      'en': 'You have reached the maximum number of groups',
      'fr': 'Vous avez atteint le nombre maximum de groupes',
    },
    'للتجربة الأفضل، افتح الموقع في المتصفح الخارجي': {
      'en': 'For the best experience, open the website in an external browser',
      'fr':
          'Pour une meilleure expérience, ouvrez le site dans un navigateur externe',
    },
    'للشهر': {'en': 'For the month', 'fr': 'Pour le mois'},
    'لم يتم اختيار ألوان': {
      'en': 'No colors selected',
      'fr': 'Aucune couleur sélectionnée',
    },
    'لم يتم اختيار أي صنف': {
      'en': 'No item selected',
      'fr': 'Aucun article sélectionné',
    },
    'لم يتم اختيار مقاسات': {
      'en': 'No sizes selected',
      'fr': 'Aucune taille sélectionnée',
    },
    'لم يتم اكتشاف أي وجه': {
      'en': 'No face detected',
      'fr': 'Aucun visage détecté',
    },
    'لم يتم العثور على بيانات الخطة الحالية.': {
      'en': 'Current plan data not found.',
      'fr': 'Données du forfait actuel introuvables.',
    },
    'لم يتم العثور على بيانات المجموعة': {
      'en': 'Group data not found',
      'fr': 'Données du groupe introuvables',
    },
    'لم يتم العثور على نتائج': {
      'en': 'No results found',
      'fr': 'Aucun résultat trouvé',
    },
    'لم يتم تسجيل الدخول بعد': {
      'en': 'Not logged in yet',
      'fr': 'Pas encore connecté',
    },
    'لم يتم قراءة أي بيانات': {
      'en': 'No data was read',
      'fr': 'Aucune donnée lue',
    },
    'لمسح المجموعة اضغط مطولاً': {
      'en': 'Long-press to clear the group',
      'fr': 'Appuyez longuement pour effacer le groupe',
    },
    'لمغادرة المجموعة اضغط مطولاً': {
      'en': 'Long-press to leave the group',
      'fr': 'Appuyez longuement pour quitter le groupe',
    },
    'لوحة تحكم الأدمن': {
      'en': 'Admin dashboard',
      'fr': 'Tableau de bord administrateur',
    },
    'لوحة تحكم المتجر': {
      'en': 'Store dashboard',
      'fr': 'Tableau de bord de la boutique',
    },
    'ليس الآن': {'en': 'Not now', 'fr': 'Pas maintenant'},
    'مؤكد': {'en': 'Confirmed', 'fr': 'Confirmé'},
    'متأخر': {'en': 'Overdue', 'fr': 'En retard'},
    'متأخر: {p1} أقساط': {
      'en': 'Overdue: {p1} installments',
      'fr': 'En retard : {p1} échéances',
    },
    'متابعة الإشتراكات': {
      'en': 'Manage subscriptions',
      'fr': 'Suivi des abonnements',
    },
    'متابعة المجموعات': {'en': 'Manage groups', 'fr': 'Suivi des groupes'},
    'متجر': {'en': 'Store', 'fr': 'Boutique'},
    'متجر المنتجات': {'en': 'Products store', 'fr': 'Boutique de produits'},
    'متجر عام': {'en': 'General store', 'fr': 'Boutique générale'},
    'متجر ملابس': {'en': 'Clothing store', 'fr': 'Boutique de vêtements'},
    'متجرك': {'en': 'Your store', 'fr': 'Votre boutique'},
    'متوسط فاتورة البيع': {
      'en': 'Average sales invoice',
      'fr': 'Facture de vente moyenne',
    },
    'متوقفة': {'en': 'Stopped', 'fr': 'Arrêtée'},
    'مثال: main': {'en': 'Example: main', 'fr': 'Exemple : main'},
    'مثال: الاحترافية': {
      'en': 'Example: Professional',
      'fr': 'Exemple : Professionnel',
    },
    'مثال: فحص يومي للمعدات': {
      'en': 'Example: daily equipment check',
      'fr': 'Exemple : vérification quotidienne des équipements',
    },
    'مثال: مصنع القاهرة': {
      'en': 'Example: Cairo factory',
      'fr': 'Exemple : usine du Caire',
    },
    'مثال: ملابس وأزياء': {
      'en': 'Example: clothing and fashion',
      'fr': 'Exemple : vêtements et mode',
    },
    'مثال: مولد كهرباء': {
      'en': 'Example: electric generator',
      'fr': 'Exemple : générateur électrique',
    },
    'مجموع الدفعات أكبر من الإجمالي': {
      'en': 'The sum of payments exceeds the total',
      'fr': 'La somme des paiements dépasse le total',
    },
    'مجموعاتك النشطة': {'en': 'Your active groups', 'fr': 'Vos groupes actifs'},
    'مجموعة': {'en': 'Group', 'fr': 'Groupe'},
    'محذوف': {'en': 'Deleted', 'fr': 'Supprimé'},
    'مدفوع': {'en': 'Paid', 'fr': 'Payé'},
    'مدفوع بالكامل': {'en': 'Fully paid', 'fr': 'Entièrement payé'},
    'مدفوع: {p1} ': {'en': 'Paid: {p1} ', 'fr': 'Payé : {p1} '},
    'مراجعة البيانات': {
      'en': 'Review details',
      'fr': 'Vérifier les informations',
    },
    'مرتجع': {'en': 'Return', 'fr': 'Retour'},
    'مرتجع من: {p1}': {'en': 'Return from: {p1}', 'fr': 'Retour de : {p1}'},
    'مساحة العمل': {'en': 'Workspace', 'fr': 'Espace de travail'},
    'مساعد AI للمنتج': {
      'en': 'AI assistant for the product',
      'fr': 'Assistant IA pour le produit',
    },
    'مساعد الذكاء الاصطناعي': {'en': 'AI assistant', 'fr': 'Assistant IA'},
    'مساعد المنتج الذكي': {
      'en': 'Smart product assistant',
      'fr': 'Assistant produit intelligent',
    },
    'مستحق': {'en': 'Due', 'fr': 'Dû'},
    'مستخدم مجهول': {'en': 'Anonymous user', 'fr': 'Utilisateur anonyme'},
    'مسترد': {'en': 'Refunded', 'fr': 'Remboursé'},
    'مسح QR': {'en': 'Scan QR', 'fr': 'Scanner le QR'},
    'مسح البحث': {'en': 'Clear search', 'fr': 'Effacer la recherche'},
    'مسح السجلات المنتهية': {
      'en': 'Clear expired records',
      'fr': 'Effacer les enregistrements expirés',
    },
    'مسح الكل': {'en': 'Clear all', 'fr': 'Tout effacer'},
    'مسح باركود': {'en': 'Scan barcode', 'fr': 'Scanner le code-barres'},
    'مسح باركود / QR': {
      'en': 'Scan barcode / QR',
      'fr': 'Scanner code-barres / QR',
    },
    'مسموح بالوصول': {'en': 'Access allowed', 'fr': 'Accès autorisé'},
    'مشاركة "{p1}"': {'en': 'Share "{p1}"', 'fr': 'Partager « {p1} »'},
    'مشاركة PDF': {'en': 'Share PDF', 'fr': 'Partager le PDF'},
    'مشاركة الطلب': {'en': 'Share the order', 'fr': 'Partager la commande'},
    'مشاركة اللينك': {'en': 'Share the link', 'fr': 'Partager le lien'},
    'مشاركة المتجر': {'en': 'Share the store', 'fr': 'Partager la boutique'},
    'مشاركة المنتج': {'en': 'Share the product', 'fr': 'Partager le produit'},
    'مشاركة عبر واتساب': {
      'en': 'Share via WhatsApp',
      'fr': 'Partager via WhatsApp',
    },
    'مظهر داكن مريح للعين': {
      'en': 'A comfortable dark theme',
      'fr': 'Un thème sombre confortable',
    },
    'مظهر فاتح وواضح': {
      'en': 'A light and clear theme',
      'fr': 'Un thème clair et net',
    },
    'معاينة PDF': {'en': 'PDF preview', 'fr': 'Aperçu PDF'},
    'معاينة المتجر': {'en': 'Store preview', 'fr': 'Aperçu de la boutique'},
    'معاينة وإنشاء': {'en': 'Preview and create', 'fr': 'Aperçu et création'},
    'معرّف المستند: {p1}': {
      'en': 'Document ID: {p1}',
      'fr': 'Identifiant du document : {p1}',
    },
    'معلق': {'en': 'Pending', 'fr': 'En attente'},
    'معلق: {p1} ': {'en': 'Pending: {p1} ', 'fr': 'En attente : {p1} '},
    'معلومات إضافية': {
      'en': 'Additional information',
      'fr': 'Informations supplémentaires',
    },
    'معلومات التواصل': {'en': 'Contact information', 'fr': 'Coordonnées'},
    'معلومات العميل': {
      'en': 'Customer information',
      'fr': 'Informations du client',
    },
    'معلومات المتجر الأساسية': {
      'en': 'Basic store information',
      'fr': 'Informations de base de la boutique',
    },
    'مغادرة': {'en': 'Leave', 'fr': 'Quitter'},
    'ملاحظات إضافية': {'en': 'Additional notes', 'fr': 'Notes supplémentaires'},
    'ملاحظات:': {'en': 'Notes:', 'fr': 'Notes :'},
    'ملاحظة': {'en': 'Note', 'fr': 'Remarque'},
    'ملاحظة (اختياري)': {
      'en': 'Note (optional)',
      'fr': 'Remarque (facultatif)',
    },
    'ملخص الطلب': {'en': 'Order summary', 'fr': 'Résumé de la commande'},
    'ملغي': {'en': 'Cancelled', 'fr': 'Annulé'},
    'من': {'en': 'From', 'fr': 'De'},
    'من فضلك أدخل اسم المجموعة': {
      'en': 'Please enter the group name',
      'fr': 'Veuillez saisir le nom du groupe',
    },
    'من فضلك أدخل الكمية': {
      'en': 'Please enter the quantity',
      'fr': 'Veuillez saisir la quantité',
    },
    'من فضلك فعّل خدمة الموقع GPS': {
      'en': 'Please enable GPS location services',
      'fr': 'Veuillez activer les services de localisation GPS',
    },
    'منتجات المتجر / مجموعة': {
      'en': 'Store products / group',
      'fr': 'Produits de la boutique / groupe',
    },
    'مهمة': {'en': 'Task', 'fr': 'Tâche'},
    'موصى بها': {'en': 'Recommended', 'fr': 'Recommandé'},
    'موظف': {'en': 'Employee', 'fr': 'Employé'},
    'نجاح': {'en': 'Success', 'fr': 'Succès'},
    'نسبة الخصم': {'en': 'Discount rate', 'fr': 'Taux de remise'},
    'نسبة الضريبة': {'en': 'Tax rate', 'fr': 'Taux de taxe'},
    'نسخ البرومبت': {'en': 'Copy the prompt', 'fr': 'Copier le prompt'},
    'نسخ البرومبت فقط': {
      'en': 'Copy the prompt only',
      'fr': 'Copier le prompt uniquement',
    },
    'نسخ المهمة إلى فرع آخر': {
      'en': 'Copy the task to another branch',
      'fr': 'Copier la tâche vers une autre branche',
    },
    'نسخ وفتح {p1}': {
      'en': 'Copy and open {p1}',
      'fr': 'Copier et ouvrir {p1}',
    },
    'نشط': {'en': 'Active', 'fr': 'Actif'},
    'نشطة': {'en': 'Active', 'fr': 'Active'},
    'نطاق التاريخ': {'en': 'Date range', 'fr': 'Plage de dates'},
    'نطاق المبلغ': {'en': 'Amount range', 'fr': 'Plage de montant'},
    'نعم ⭐': {'en': 'Yes ⭐', 'fr': 'Oui ⭐'},
    'نفذت الكمية': {'en': 'Out of stock', 'fr': 'Rupture de stock'},
    'نوع الفاتورة': {'en': 'Invoice type', 'fr': 'Type de facture'},
    'هذا الاشتراك غير متاح حاليًا.': {
      'en': 'This subscription is currently unavailable.',
      'fr': 'Cet abonnement est actuellement indisponible.',
    },
    'هذا التطبيق مخصص لإدارة فرق الصيانة بكفاءة عالية، متابعة الأصول والمعدات، تسجيل المهام والأنشطة، تتبع الحضور والانصراف، وتوثيق أعمال الصيانة والتكاليف بطريقة منظمة وسهلة الاستخدام.': {
      'en':
          'This app is designed to manage maintenance teams with high efficiency, track assets and equipment, record tasks and activities, monitor attendance, and document maintenance work and costs in an organized and easy-to-use way.',
      'fr':
          'Cette application est conçue pour gérer les équipes de maintenance avec une grande efficacité, suivre les actifs et équipements, enregistrer les tâches et activités, suivre la présence et documenter les travaux de maintenance et les coûts de manière organisée et facile à utiliser.',
    },
    'هذا الحقل مطلوب': {
      'en': 'This field is required',
      'fr': 'Ce champ est requis',
    },
    'هذه الفاتورة مرتبطة بفاتورة مرتجعة': {
      'en': 'This invoice is linked to a returned invoice',
      'fr': 'Cette facture est liée à une facture retournée',
    },
    'هل أنت متأكد أنك تريد حذف الفاتورة رقم {p1}؟': {
      'en': 'Are you sure you want to delete invoice No. {p1}?',
      'fr': 'Voulez-vous vraiment supprimer la facture n° {p1} ?',
    },
    'هل أنت متأكد أنك تريد حذف هذا البلاغ؟': {
      'en': 'Are you sure you want to delete this report?',
      'fr': 'Voulez-vous vraiment supprimer ce signalement ?',
    },
    'هل أنت متأكد أنك تريد حذف هذا التعليق؟': {
      'en': 'Are you sure you want to delete this comment?',
      'fr': 'Voulez-vous vraiment supprimer ce commentaire ?',
    },
    'هل أنت متأكد أنك تريد حذف هذا الصنف؟': {
      'en': 'Are you sure you want to delete this item?',
      'fr': 'Voulez-vous vraiment supprimer cet article ?',
    },
    'هل أنت متأكد أنك تريد حذف هذه المهمة؟': {
      'en': 'Are you sure you want to delete this task?',
      'fr': 'Voulez-vous vraiment supprimer cette tâche ?',
    },
    'هل أنت متأكد من إزالة "{p1}" من المتجر الإلكتروني؟\n\n': {
      'en': 'Are you sure you want to remove "{p1}" from the online store?\n\n',
      'fr':
          'Voulez-vous vraiment retirer « {p1} » de la boutique en ligne ?\n\n',
    },
    'هل أنت متأكد من إعادة تعيين جميع بيانات الفاتورة؟': {
      'en': 'Are you sure you want to reset all invoice data?',
      'fr':
          'Voulez-vous vraiment réinitialiser toutes les données de la facture ?',
    },
    'هل أنت متأكد من حذف شعار المتجر؟': {
      'en': 'Are you sure you want to delete the store logo?',
      'fr': 'Voulez-vous vraiment supprimer le logo de la boutique ?',
    },
    'هل أنت متأكد من حذف هذا الأصل نهائياً؟\nسيتم حذف جميع الأعمال المرتبطة به أيضاً.': {
      'en':
          'Are you sure you want to permanently delete this asset?\nAll related works will be deleted too.',
      'fr':
          'Voulez-vous vraiment supprimer définitivement cet actif ?\nTous les travaux associés seront également supprimés.',
    },
    'هل أنت متأكد من رغبتك في حذف المجموعة؟ سيؤدي ذلك الى مسح جميع البيانات داخل هذه المجموعة.': {
      'en':
          'Are you sure you want to delete the group? This will erase all data inside this group.',
      'fr':
          'Voulez-vous vraiment supprimer le groupe ? Toutes les données de ce groupe seront effacées.',
    },
    'هل ترغب في طباعة الفاتورة على طابعة حرارية أم طابعة A4؟': {
      'en':
          'Would you like to print the invoice on a thermal printer or an A4 printer?',
      'fr':
          'Voulez-vous imprimer la facture sur une imprimante thermique ou A4 ?',
    },
    'هل تريد {p1}؟': {'en': 'Do you want {p1}?', 'fr': 'Voulez-vous {p1} ?'},
    'هل تريد إلغاء الطلب {p1}؟': {
      'en': 'Do you want to cancel order {p1}?',
      'fr': 'Voulez-vous annuler la commande {p1} ?',
    },
    'هل تريد إلغاء هذا الطلب؟': {
      'en': 'Do you want to cancel this order?',
      'fr': 'Voulez-vous annuler cette commande ?',
    },
    'هل تريد إنشاء رمز QR لهذا الأصل أو طباعته؟': {
      'en': 'Do you want to generate or print a QR code for this asset?',
      'fr': 'Voulez-vous générer ou imprimer un code QR pour cet actif ?',
    },
    'هل تريد حذف هذا الإشعار من القائمة؟': {
      'en': 'Do you want to delete this notification from the list?',
      'fr': 'Voulez-vous supprimer cette notification de la liste ?',
    },
    'و {p1} منتجات أخرى': {
      'en': 'And {p1} other products',
      'fr': 'Et {p1} autres produits',
    },
    'وحدة': {'en': 'Unit', 'fr': 'Unité'},
    'وحدة القياس': {'en': 'Unit of measure', 'fr': 'Unité de mesure'},
    'وصف البلاغ ودرجة الخطورة': {
      'en': 'Report description and severity',
      'fr': 'Description du signalement et gravité',
    },
    'وصف البند': {'en': 'Line description', 'fr': 'Description de la ligne'},
    'وصف العطل بالتفصيل': {
      'en': 'Describe the malfunction in detail',
      'fr': 'Décrivez la panne en détail',
    },
    'وصف المتجر': {
      'en': 'Store description',
      'fr': 'Description de la boutique',
    },
    'وصف المهمة': {'en': 'Task description', 'fr': 'Description de la tâche'},
    'وصف تسويقي للمتجر (اختياري)...': {
      'en': 'Marketing description for the store (optional)...',
      'fr': 'Description marketing de la boutique (facultatif)...',
    },
    'وصف قصير يظهر للعملاء...': {
      'en': 'A short description shown to customers...',
      'fr': 'Une courte description visible par les clients...',
    },
    'وقت الخروج': {'en': 'Check-out time', 'fr': 'Heure de départ'},
    'يتم رفع الصور إلى التخزين السحابي، انتظر حتى يكتمل الرفع.': {
      'en':
          'Photos are being uploaded to cloud storage; wait for the upload to complete.',
      'fr':
          'Les photos sont téléversées vers le stockage cloud ; attendez la fin du téléversement.',
    },
    'يجب أن يكون هناك شخص واحد فقط أمام الكاميرا': {
      'en': 'Only one person should be in front of the camera',
      'fr': 'Une seule personne doit être devant la caméra',
    },
    'يرجى اختيار البلد والمحافظة والمدينة': {
      'en': 'Please select the country, governorate and city',
      'fr': 'Veuillez sélectionner le pays, le gouvernorat et la ville',
    },
    'يرجى التجديد للاستمرار': {
      'en': 'Please renew to continue',
      'fr': 'Veuillez renouveler pour continuer',
    },
    'يرجى تحديد نوع المتجر': {
      'en': 'Please select the store type',
      'fr': 'Veuillez sélectionner le type de boutique',
    },
    'يمكن الإلغاء فقط للطلبات قيد الانتظار': {
      'en': 'Only pending orders can be cancelled',
      'fr': 'Seules les commandes en attente peuvent être annulées',
    },
    'يمكنك اختيار قيمة سابقة أو إدخال قيمة جديدة': {
      'en': 'You can choose a previous value or enter a new one',
      'fr':
          'Vous pouvez choisir une valeur existante ou en saisir une nouvelle',
    },
    'يوجد صنف آخر بنفس الكود، الرجاء استخدام كود مختلف': {
      'en': 'Another item has the same code; please use a different code',
      'fr':
          'Un autre article a le même code ; veuillez utiliser un code différent',
    },
    '• تُنسخ الفاتورة ببياناتها الكاملة (الأصناف، الإجماليات، طريقة الدفع، الأقساط).\n': {
      'en':
          '• The invoice is copied with all its data (items, totals, payment method, installments).\n',
      'fr':
          '• La facture est copiée avec toutes ses données (articles, totaux, mode de paiement, échéances).\n',
    },
    '• تُنسخ المهمة كمهمة جديدة بحالة "قيد التنفيذ" في الفرع الهدف.\n': {
      'en':
          '• The task is copied as a new task with status "In progress" in the target branch.\n',
      'fr':
          '• La tâche est copiée comme nouvelle tâche au statut « En cours » dans la branche cible.\n',
    },
    '• تُنسخ بيانات جهة التعامل كاملة (الاسم، الهاتف، العنوان، النوع، الملاحظات).\n': {
      'en':
          '• The business contact data is copied in full (name, phone, address, type, notes).\n',
      'fr':
          '• Les données du contact sont copiées intégralement (nom, téléphone, adresse, type, notes).\n',
    },
    '• يُضاف العضو إلى الفرع الهدف كعضو معتمد مباشرة.\n': {
      'en':
          '• The member is added to the target branch directly as a confirmed member.\n',
      'fr':
          '• Le membre est ajouté à la branche cible directement comme membre confirmé.\n',
    },
    '⚠ حدث خطأ: {p1}': {
      'en': '⚠ An error occurred: {p1}',
      'fr': '⚠ Une erreur est survenue : {p1}',
    },
    '✅ تم: {p1} إضافة جديدة، {p2} تحديث': {
      'en': '✅ Done: {p1} added, {p2} updated',
      'fr': '✅ Terminé : {p1} ajoutés, {p2} mis à jour',
    },
    '✅ منتجات في المتجر': {
      'en': '✅ Products in the store',
      'fr': '✅ Produits dans la boutique',
    },
    '✓ تم نسخ رابط المتجر': {
      'en': '✓ Store link copied',
      'fr': '✓ Lien de la boutique copié',
    },
    '✓ تم نسخ رابط المنتج': {
      'en': '✓ Product link copied',
      'fr': '✓ Lien du produit copié',
    },
    '✓ تمت إضافة "{p1}" إلى السلة': {
      'en': '✓ "{p1}" added to the cart',
      'fr': '✓ « {p1} » ajouté au panier',
    },
    '✖ وجه غير مطابق': {
      'en': '✖ Face does not match',
      'fr': '✖ Le visage ne correspond pas',
    },
    '✗ غير متوفر': {'en': '✗ Not available', 'fr': '✗ Indisponible'},
    '❌ خطأ: {p1}': {'en': '❌ Error: {p1}', 'fr': '❌ Erreur : {p1}'},
    '📌 المجموعة: {p1}': {'en': '📌 Group: {p1}', 'fr': '📌 Groupe : {p1}'},
    '📍 المنطقة: {p1} ': {'en': '📍 Area: {p1} ', 'fr': '📍 Zone : {p1} '},
    '📝 الغرض: {p1}': {'en': '📝 Purpose: {p1}', 'fr': '📝 Objet : {p1}'},
    '📦 أصناف المخزون': {
      'en': '📦 Inventory items',
      'fr': '📦 Articles en stock',
    },
    '🗑️ تمت الإزالة من المتجر': {
      'en': '🗑️ Removed from the store',
      'fr': '🗑️ Retiré de la boutique',
    },
    'أدخل اسم المعدة': {
      'en': 'Enter the equipment name',
      'fr': 'Saisissez le nom de l\'équipement',
    },
    'أدخل العنوان': {'en': 'Enter the address', 'fr': 'Saisissez l\'adresse'},
    'أدخل المكان داخل الموقع': {
      'en': 'Enter the place within the site',
      'fr': 'Saisissez l\'emplacement dans le site',
    },
    'أدخل بيانات الصنف لإضافته إلى المخزون': {
      'en': 'Enter item details to add it to inventory',
      'fr': 'Saisissez les détails de l\'article pour l\'ajouter au stock',
    },
    'أدخل رقم المعدة': {
      'en': 'Enter the equipment number',
      'fr': 'Saisissez le numéro de l\'équipement',
    },
    'أدخل موديل المعدة': {
      'en': 'Enter the equipment model',
      'fr': 'Saisissez le modèle de l\'équipement',
    },
    'أدخل نوع النشاط': {
      'en': 'Enter the business type',
      'fr': 'Saisissez le type d\'activité',
    },
    'أرسِل الرقم للمستخدم الذي سينضم من الويب.\nالصلاحية 15 دقيقة.': {
      'en':
          'Send the code to the user joining from the web.\nValid for 15 minutes.',
      'fr':
          'Envoyez le code à l\'utilisateur qui rejoint depuis le web.\nValable 15 minutes.',
    },
    'أصبح متجرك جاهزاً للاستخدام!': {
      'en': 'Your store is ready to use!',
      'fr': 'Votre boutique est prête à l\'emploi !',
    },
    'أضف أصناف من المخزن': {
      'en': 'Add items from the warehouse',
      'fr': 'Ajouter des articles depuis l\'entrepôt',
    },
    'أضف أصنافاً أولاً من شاشة المخزون': {
      'en': 'Add items from the inventory screen first',
      'fr': 'Ajoutez d\'abord des articles depuis l\'écran de stock',
    },
    'أضف منتجات من المتجر أولاً': {
      'en': 'Add products from the store first',
      'fr': 'Ajoutez d\'abord des produits depuis la boutique',
    },
    'أوافق على الشروط والأحكام': {
      'en': 'I agree to the Terms & Conditions',
      'fr': 'J\'accepte les conditions générales',
    },
    'إتمام الشراء': {'en': 'Complete the purchase', 'fr': 'Finaliser l\'achat'},
    'إختيـــار صنف من المخزن': {
      'en': 'Select an item from the warehouse',
      'fr': 'Sélectionner un article de l\'entrepôt',
    },
    'إضافة الصنف للفاتورة': {
      'en': 'Add the item to the invoice',
      'fr': 'Ajouter l\'article à la facture',
    },
    'إظهار البريد الإلكتروني': {'en': 'Show email', 'fr': 'Afficher l\'e-mail'},
    'إظهار العنوان': {'en': 'Show address', 'fr': 'Afficher l\'adresse'},
    'إعدادات العرض': {
      'en': 'Display settings',
      'fr': 'Paramètres d\'affichage',
    },
    'إنشيء مجموعة/فرع الاّن وابدأ التجربة.': {
      'en': 'Create a group/branch now and start your trial.',
      'fr': 'Créez un groupe/une branche maintenant et commencez l\'essai.',
    },
    'ابحث باسم الأصل أو الرقم أو المكان...': {
      'en': 'Search by asset name, number or place...',
      'fr': 'Rechercher par nom, numéro ou emplacement de l\'actif...',
    },
    'ابحث باسم الصنف أو كود الصنف...': {
      'en': 'Search by item name or SKU...',
      'fr': 'Rechercher par nom d\'article ou référence...',
    },
    'ابحث في منتجات {p1}...': {
      'en': 'Search in {p1}\'s products...',
      'fr': 'Rechercher dans les produits de {p1}...',
    },
    'اختبار التنبيه بعد 50 ثانية': {
      'en': 'Test the alert after 50 seconds',
      'fr': 'Tester l\'alerte après 50 secondes',
    },
    'اختر "الكل" أو موقع المخزن': {
      'en': 'Choose "All" or a warehouse location',
      'fr': 'Choisissez « Tous » ou un emplacement d\'entrepôt',
    },
    'اختر اسم المعدة': {
      'en': 'Choose the equipment name',
      'fr': 'Choisir le nom de l\'équipement',
    },
    'اختر الأصل أولاً أو تعذر العثور عليه': {
      'en': 'Choose an asset first, or it could not be found',
      'fr': 'Choisissez d\'abord un actif, ou introuvable',
    },
    'اختر الاصل او الموقع لإظهار الأعمال والصيانات': {
      'en': 'Choose the asset or site to show works and maintenance',
      'fr':
          'Choisissez l\'actif ou le site pour afficher les travaux et la maintenance',
    },
    'اختر الحالة الجديدة للقسط': {
      'en': 'Choose the new installment status',
      'fr': 'Choisir le nouveau statut de l\'échéance',
    },
    'اختر المكان': {'en': 'Choose the place', 'fr': 'Choisir l\'emplacement'},
    'اختر تاريخ ووقت المهمة': {
      'en': 'Choose the task date and time',
      'fr': 'Choisir la date et l\'heure de la tâche',
    },
    'اختر رقم المعدة': {
      'en': 'Choose the equipment number',
      'fr': 'Choisir le numéro de l\'équipement',
    },
    'اختر شعار المؤسسة ليظهر في أعلى الفاتورة': {
      'en': 'Choose the company logo to show at the top of the invoice',
      'fr':
          'Choisissez le logo de l\'entreprise à afficher en haut de la facture',
    },
    'اختر لون المتجر الأساسي': {
      'en': 'Choose the store\'s primary color',
      'fr': 'Choisir la couleur principale de la boutique',
    },
    'اختر لون المتجر الأساسي:': {
      'en': 'Choose the store\'s primary color:',
      'fr': 'Choisir la couleur principale de la boutique :',
    },
    'اختر نوع الطباعة': {
      'en': 'Choose the print type',
      'fr': 'Choisir le type d\'impression',
    },
    'اختر نوع طباعة الفاتورة': {
      'en': 'Choose the invoice print type',
      'fr': 'Choisir le type d\'impression de la facture',
    },
    'اختيار من المخزن': {
      'en': 'Select from the warehouse',
      'fr': 'Sélectionner depuis l\'entrepôt',
    },
    'اختيار وحدة القياس': {
      'en': 'Choose the unit of measure',
      'fr': 'Choisir l\'unité de mesure',
    },
    'استخدام التطبيق': {
      'en': 'Using the app',
      'fr': 'Utilisation de l\'application',
    },
    'استخدم التطبيق على أندرويد للوصول إلى تجربة أسهل وأسرع.': {
      'en': 'Use the Android app for an easier and faster experience.',
      'fr':
          'Utilisez l\'application Android pour une expérience plus simple et plus rapide.',
    },
    'اسحب الشاشة للأسفل لإعادة المحاولة.': {
      'en': 'Pull the screen down to retry.',
      'fr': 'Tirez l\'écran vers le bas pour réessayer.',
    },
    'اسم الأدمن': {'en': 'Admin name', 'fr': 'Nom de l\'administrateur'},
    'اسم الشركة': {'en': 'Company name', 'fr': 'Nom de l\'entreprise'},
    'اسم الصنف': {'en': 'Item name', 'fr': 'Nom de l\'article'},
    'اسم الصنف مطلوب': {
      'en': 'Item name is required',
      'fr': 'Le nom de l\'article est requis',
    },
    'اسم المعدة': {'en': 'Equipment name', 'fr': 'Nom de l\'équipement'},
    'اسم المعدة:': {'en': 'Equipment name:', 'fr': 'Nom de l\'équipement :'},
    'اسم الموظف': {'en': 'Employee name', 'fr': 'Nom de l\'employé'},
    'اشترك في {p1}': {'en': 'Subscribe to {p1}', 'fr': 'S\'abonner à {p1}'},
    'اضغط على الزر بالأسفل لفتح الكاميرا ومسح QR الدعوة.': {
      'en':
          'Tap the button below to open the camera and scan the invitation QR.',
      'fr':
          'Appuyez sur le bouton ci-dessous pour ouvrir la caméra et scanner le QR d\'invitation.',
    },
    'اضغط على الصنف مطولاً لمزيد من الخيارات.': {
      'en': 'Long-press an item for more options.',
      'fr': 'Appuyez longuement sur un article pour plus d\'options.',
    },
    'اعدادات التطبيق': {
      'en': 'App settings',
      'fr': 'Paramètres de l\'application',
    },
    'افتح التطبيق لتجديد الاشتراك': {
      'en': 'Open the app to renew the subscription',
      'fr': 'Ouvrez l\'application pour renouveler l\'abonnement',
    },
    'اكتب اسم الصنف هنا': {
      'en': 'Type the item name here',
      'fr': 'Saisissez le nom de l\'article ici',
    },
    'اكتب بياناتك كما ستظهر لأعضاء الفريق': {
      'en': 'Enter your details as they will appear to team members',
      'fr':
          'Saisissez vos informations telles qu\'elles apparaîtront aux membres de l\'équipe',
    },
    'اكتب ملاحظات عن الصنف أو التخزين...': {
      'en': 'Write notes about the item or storage...',
      'fr': 'Écrivez des notes sur l\'article ou le stockage...',
    },
    'اكمل البيانات أولاً': {
      'en': 'Complete the details first',
      'fr': 'Complétez d\'abord les informations',
    },
    'الأسعار على الويب إقليمية للعرض فقط. للاشتراك استخدم تطبيق Android.': {
      'en':
          'Web prices are regional and for display only. To subscribe, use the Android app.',
      'fr':
          'Les prix sur le web sont régionaux et à titre indicatif. Pour vous abonner, utilisez l\'application Android.',
    },
    'الاشتراك يُحتسب لمالك الحساب ومجموعاته التابعة له فقط، ': {
      'en':
          'The subscription is counted only for the account owner and their own groups, ',
      'fr':
          'L\'abonnement est compté uniquement pour le propriétaire du compte et ses propres groupes, ',
    },
    'البرومبت يتضمن {p1} رابط صورة ويطلب إنشاء صورة معدلة ووصف تسويقي. إذا لم تفتح الأداة الرابط، ارجع للبرومبت المنسوخ.': {
      'en':
          'The prompt includes {p1} image link and requests a modified image and a marketing description. If the tool does not open the link, go back to the copied prompt.',
      'fr':
          'Le prompt contient {p1} lien d\'image et demande une image modifiée et une description marketing. Si l\'outil n\'ouvre pas le lien, revenez au prompt copié.',
    },
    'البرومبت يتضمن {p1} رابط صورة ويطلب إنشاء صورة معدلة ووصف تسويقي. إذا لم تفتح الأداة الرابط، ارفع الصورة إليها يدويًا.': {
      'en':
          'The prompt includes {p1} image link and requests a modified image and a marketing description. If the tool does not open the link, upload the image to it manually.',
      'fr':
          'Le prompt contient {p1} lien d\'image et demande une image modifiée et une description marketing. Si l\'outil n\'ouvre pas le lien, téléversez-y l\'image manuellement.',
    },
    'التقاط بصمة الوجه (اختياري)': {
      'en': 'Capture face print (optional)',
      'fr': 'Capturer l\'empreinte faciale (facultatif)',
    },
    'الرجوع للرئيسية': {'en': 'Back to home', 'fr': 'Retour à l\'accueil'},
    'المجموعة غير موجودة أو تم حذفها': {
      'en': 'The group does not exist or has been deleted',
      'fr': 'Le groupe n\'existe pas ou a été supprimé',
    },
    'امسح الرمز للتحقق من العضوية': {
      'en': 'Scan the code to verify membership',
      'fr': 'Scannez le code pour vérifier l\'adhésion',
    },
    'بدأت عملية شراء باقة {p1}. أكمل الخطوات في Google Play.': {
      'en':
          'Purchase of the {p1} plan has started. Complete the steps in Google Play.',
      'fr':
          'L\'achat du forfait {p1} a commencé. Terminez les étapes sur Google Play.',
    },
    'بصمة الوجه ليست مسجله.': {
      'en': 'Face print is not registered.',
      'fr': 'L\'empreinte faciale n\'est pas enregistrée.',
    },
    'بصمة الوجه متاحة عبر تطبيق الاندرويد فقط': {
      'en': 'Face print is available only on the Android app',
      'fr':
          'L\'empreinte faciale est disponible uniquement sur l\'application Android',
    },
    'بصمة الوجه مطلوبة': {
      'en': 'Face print is required',
      'fr': 'L\'empreinte faciale est requise',
    },
    'بيانات الدعوة غير صالحة': {
      'en': 'Invalid invitation data',
      'fr': 'Données d\'invitation invalides',
    },
    'بيانات الصنف': {'en': 'Item details', 'fr': 'Détails de l\'article'},
    'بيانات الصنف غير جاهزة': {
      'en': 'Item details are not ready',
      'fr': 'Les détails de l\'article ne sont pas prêts',
    },
    'بيانات المؤســسة ': {
      'en': 'Company details ',
      'fr': 'Informations de l\'entreprise ',
    },
    'بيانات المعدة': {
      'en': 'Equipment details',
      'fr': 'Détails de l\'équipement',
    },
    'بيانات الموظف': {
      'en': 'Employee details',
      'fr': 'Informations de l\'employé',
    },
    'تأكيد اتمام البلاغ': {
      'en': 'Confirm completing the report',
      'fr': 'Confirmer l\'achèvement du signalement',
    },
    'تأكيد الإجراء': {'en': 'Confirm the action', 'fr': 'Confirmer l\'action'},
    'تأكيد الإضافة': {'en': 'Confirm adding', 'fr': 'Confirmer l\'ajout'},
    'تأكيد الإلغاء': {
      'en': 'Confirm cancellation',
      'fr': 'Confirmer l\'annulation',
    },
    'تأكيد الانتهاء من العطل': {
      'en': 'Confirm completing the malfunction',
      'fr': 'Confirmer l\'achèvement de la panne',
    },
    'تاريخ الانضمام': {'en': 'Join date', 'fr': 'Date d\'adhésion'},
    'تجديد الاشتراك': {
      'en': 'Renew subscription',
      'fr': 'Renouveler l\'abonnement',
    },
    'تجربة أفضل على تطبيق Servexia': {
      'en': 'A better experience on the Servexia app',
      'fr': 'Une meilleure expérience sur l\'application Servexia',
    },
    'تحديث حالة القسط {p1}': {
      'en': 'Update installment status {p1}',
      'fr': 'Mettre à jour le statut de l\'échéance {p1}',
    },
    'تحميل التطبيق': {
      'en': 'Download the app',
      'fr': 'Télécharger l\'application',
    },
    'تحميل التطبيق وإتمام الاشتراك': {
      'en': 'Download the app and complete the subscription',
      'fr': 'Télécharger l\'application et finaliser l\'abonnement',
    },
    'تخصيص المظهر والمعلومات': {
      'en': 'Customize appearance and information',
      'fr': 'Personnaliser l\'apparence et les informations',
    },
    'ترتيب العرض: {p1}': {
      'en': 'Display order: {p1}',
      'fr': 'Ordre d\'affichage : {p1}',
    },
    'تعديل الأصل': {'en': 'Edit asset', 'fr': 'Modifier l\'actif'},
    'تعديل بصمة الوجه الاَن.': {
      'en': 'Edit the face print now.',
      'fr': 'Modifier l\'empreinte faciale maintenant.',
    },
    'تعديل بيانات الصنف': {
      'en': 'Edit item details',
      'fr': 'Modifier les détails de l\'article',
    },
    'تعديل صورة الوجه والبصمة': {
      'en': 'Edit face image and print',
      'fr': 'Modifier l\'image et l\'empreinte du visage',
    },
    'تعديل موعد انتهاء اشتراك مالك المجموعة': {
      'en': 'Edit the group owner\'s subscription expiry',
      'fr': 'Modifier l\'expiration de l\'abonnement du propriétaire',
    },
    'تعديل موعد انتهاء الاشتراك': {
      'en': 'Edit subscription expiry',
      'fr': 'Modifier l\'expiration de l\'abonnement',
    },
    'تعذر إرسال الإشعار: {p1}': {
      'en': 'Could not send the notification: {p1}',
      'fr': 'Impossible d\'envoyer la notification : {p1}',
    },
    'تعذر الاستعلام عن {p1}': {
      'en': 'Could not query {p1}',
      'fr': 'Impossible d\'interroger {p1}',
    },
    'تعذر التحقق من عدد الأصناف. حاول مرة أخرى.': {
      'en': 'Could not verify the item count. Try again.',
      'fr': 'Impossible de vérifier le nombre d\'articles. Réessayez.',
    },
    'تعذر بدء عملية الشراء.': {
      'en': 'Could not start the purchase.',
      'fr': 'Impossible de démarrer l\'achat.',
    },
    'تعذر بدء عملية الشراء. حاول مجددًا.': {
      'en': 'Could not start the purchase. Try again.',
      'fr': 'Impossible de démarrer l\'achat. Réessayez.',
    },
    'تعذر تحميل الأصل للتعديل: {p1}': {
      'en': 'Could not load the asset for editing: {p1}',
      'fr': 'Impossible de charger l\'actif pour modification : {p1}',
    },
    'تعذر تصدير أو مشاركة QR: {p1}': {
      'en': 'Could not export or share QR: {p1}',
      'fr': 'Impossible d\'exporter ou partager le QR : {p1}',
    },
    'تعذر تفعيل الاشتراك بعد الشراء.': {
      'en': 'Could not activate the subscription after purchase.',
      'fr': 'Impossible d\'activer l\'abonnement après l\'achat.',
    },
    'تعذر تهيئة الاشتراك.': {
      'en': 'Could not initialize the subscription.',
      'fr': 'Impossible d\'initialiser l\'abonnement.',
    },
    'تعذر توليد كود الصنف. يمكنك إدخاله يدويًا.': {
      'en': 'Could not generate the item code. You can enter it manually.',
      'fr':
          'Impossible de générer le code de l\'article. Vous pouvez le saisir manuellement.',
    },
    'تعذر حفظ الأصل، حاول مرة أخرى.': {
      'en': 'Could not save the asset, try again.',
      'fr': 'Impossible d\'enregistrer l\'actif, réessayez.',
    },
    'تعذر حفظ الإشعار على الهاتف: {p1}': {
      'en': 'Could not save the notification on the phone: {p1}',
      'fr': 'Impossible d\'enregistrer la notification sur le téléphone : {p1}',
    },
    'تعذر حفظ الصنف. تأكد من الاتصال وحاول مرة أخرى.': {
      'en': 'Could not save the item. Check the connection and try again.',
      'fr':
          'Impossible d\'enregistrer l\'article. Vérifiez la connexion et réessayez.',
    },
    'تعذر فتح صفحة التطبيق في Google Play.': {
      'en': 'Could not open the app page in Google Play.',
      'fr': 'Impossible d\'ouvrir la page de l\'application sur Google Play.',
    },
    'تعذرت طباعة QR: {p1}': {
      'en': 'Could not print QR: {p1}',
      'fr': 'Impossible d\'imprimer le QR : {p1}',
    },
    'تفاصيل الصنف': {'en': 'Item details', 'fr': 'Détails de l\'article'},
    'تفاصيل المعدة': {
      'en': 'Equipment details',
      'fr': 'Détails de l\'équipement',
    },
    'تقرير أعضاء الفريق': {
      'en': 'Team members report',
      'fr': 'Rapport des membres de l\'équipe',
    },
    'تقرير أعمال المكان': {
      'en': 'Place works report',
      'fr': 'Rapport des travaux de l\'emplacement',
    },
    'تقرير تفصيلي للأصل': {
      'en': 'Detailed asset report',
      'fr': 'Rapport détaillé de l\'actif',
    },
    'تقرير حركة صنف مخزني': {
      'en': 'Inventory item movement report',
      'fr': 'Rapport de mouvement d\'article',
    },
    'تم إرسال طلب الانضمام بنجاح\nفي انتظار موافقة الأدمن': {
      'en': 'Join request sent successfully\nAwaiting admin approval',
      'fr':
          'Demande d\'adhésion envoyée avec succès\nEn attente de l\'approbation de l\'administrateur',
    },
    'تم إزالة الصنف': {
      'en': 'The item was removed',
      'fr': 'L\'article a été retiré',
    },
    'تم الحفظ محلياً، لكن تعذر الحفظ في Firestore': {
      'en': 'Saved locally, but could not save to Firestore',
      'fr':
          'Enregistré localement, mais impossible d\'enregistrer dans Firestore',
    },
    'تم تحديث حالة القسط بنجاح': {
      'en': 'The installment status was updated successfully',
      'fr': 'Le statut de l\'échéance a été mis à jour avec succès',
    },
    'تم تعديل الأصل بنجاح': {
      'en': 'The asset was edited successfully',
      'fr': 'L\'actif a été modifié avec succès',
    },
    'تم تعديل موعد انتهاء الاشتراك بنجاح': {
      'en': 'The subscription expiry was updated successfully',
      'fr': 'L\'expiration de l\'abonnement a été mise à jour avec succès',
    },
    'تم حذف الأصل بنجاح': {
      'en': 'The asset was deleted successfully',
      'fr': 'L\'actif a été supprimé avec succès',
    },
    'تم حذف الصنف بنجاح.': {
      'en': 'The item was deleted successfully.',
      'fr': 'L\'article a été supprimé avec succès.',
    },
    'تم حفظ الأصل بنجاح': {
      'en': 'The asset was saved successfully',
      'fr': 'L\'actif a été enregistré avec succès',
    },
    'تم قراءة رابط، تأكد من استخدامه بشكل صحيح': {
      'en': 'A link was read; make sure it is used correctly',
      'fr': 'Un lien a été lu ; assurez-vous de l\'utiliser correctement',
    },
    'تم ملء الاسم من الكود؛ راجع البيانات قبل الحفظ': {
      'en': 'Name filled from the code; review the details before saving',
      'fr':
          'Nom rempli à partir du code ; vérifiez les informations avant d\'enregistrer',
    },
    'تم نسخ البرومبت الاحترافي. الصقه في أداة AI': {
      'en': 'The professional prompt was copied. Paste it into an AI tool',
      'fr':
          'Le prompt professionnel a été copié. Collez-le dans un outil d\'IA',
    },
    'تم نسخ البرومبت، لكن تعذر فتح {p1}': {
      'en': 'Prompt copied, but {p1} could not be opened',
      'fr': 'Prompt copié, mais impossible d\'ouvrir {p1}',
    },
    'تم نسخ البرومبت، لكن تعذر فتح {p1}. افتحه يدويًا والصق البرومبت.': {
      'en':
          'Prompt copied, but {p1} could not be opened. Open it manually and paste the prompt.',
      'fr':
          'Prompt copié, mais impossible d\'ouvrir {p1}. Ouvrez-le manuellement et collez le prompt.',
    },
    'تم نسخ البرومبت، لكن تعذر فتح المنصة. افتحها يدويًا والصق البرومبت.': {
      'en':
          'Prompt copied, but the platform could not be opened. Open it manually and paste the prompt.',
      'fr':
          'Prompt copié, mais impossible d\'ouvrir la plateforme. Ouvrez-la manuellement et collez le prompt.',
    },
    'تمت الإضافة عن طريق فاتورة الشراء رقم {p1}': {
      'en': 'Added via purchase invoice No. {p1}',
      'fr': 'Ajouté via la facture d\'achat n° {p1}',
    },
    'تمت قراءة رابط وليس باركود رقميًا؛ أدخل كود الصنف يدويًا': {
      'en':
          'A link was read, not a numeric barcode; enter the item code manually',
      'fr':
          'Un lien a été lu, pas un code-barres numérique ; saisissez le code de l\'article manuellement',
    },
    'تواصل مع المشرف لتجديد الاشتراك': {
      'en': 'Contact the supervisor to renew the subscription',
      'fr': 'Contactez le superviseur pour renouveler l\'abonnement',
    },
    'جاري تنفيذ العملية...': {
      'en': 'Processing the operation...',
      'fr': 'Traitement de l\'opération...',
    },
    'جارٍ إرسال طلب الانضمام...': {
      'en': 'Sending the join request...',
      'fr': 'Envoi de la demande d\'adhésion...',
    },
    'جارٍ تجهيز الفاتورة للطابعة الحرارية...': {
      'en': 'Preparing the invoice for the thermal printer...',
      'fr': 'Préparation de la facture pour l\'imprimante thermique...',
    },
    'جاهز للصق في أي أداة AI': {
      'en': 'Ready to paste into any AI tool',
      'fr': 'Prêt à coller dans n\'importe quel outil d\'IA',
    },
    'جاهز للصق في أي محادثة': {
      'en': 'Ready to paste into any chat',
      'fr': 'Prêt à coller dans n\'importe quelle conversation',
    },
    'جرب البحث بكلمات مختلفة': {
      'en': 'Try searching with different words',
      'fr': 'Essayez de rechercher avec d\'autres mots',
    },
    'حد أقصى لعدد الأصناف': {
      'en': 'Maximum number of items',
      'fr': 'Nombre maximum d\'articles',
    },
    'حد أقصى لعدد الأصول': {
      'en': 'Maximum number of assets',
      'fr': 'Nombre maximum d\'actifs',
    },
    'حدث خطأ أثناء إرسال البلاغ: {p1}': {
      'en': 'An error occurred while sending the report: {p1}',
      'fr': 'Une erreur est survenue lors de l\'envoi du signalement : {p1}',
    },
    'حدث خطأ أثناء الحفظ: {p1}': {
      'en': 'An error occurred while saving: {p1}',
      'fr': 'Une erreur est survenue lors de l\'enregistrement : {p1}',
    },
    'حدث خطأ أثناء الطباعة: {p1}': {
      'en': 'An error occurred while printing: {p1}',
      'fr': 'Une erreur est survenue lors de l\'impression : {p1}',
    },
    'حدث خطأ أثناء تسجيل بصمة الوجه.': {
      'en': 'An error occurred while registering the face print.',
      'fr':
          'Une erreur est survenue lors de l\'enregistrement de l\'empreinte faciale.',
    },
    'حدث خطأ أثناء فتح المجموعة': {
      'en': 'An error occurred while opening the group',
      'fr': 'Une erreur est survenue lors de l\'ouverture du groupe',
    },
    'حذف الأصل': {'en': 'Delete asset', 'fr': 'Supprimer l\'actif'},
    'حسنا': {'en': 'OK', 'fr': 'D\'accord'},
    'حسناً': {'en': 'OK', 'fr': 'D\'accord'},
    'حسنًا': {'en': 'OK', 'fr': 'D\'accord'},
    'حفظ الأصل': {'en': 'Save the asset', 'fr': 'Enregistrer l\'actif'},
    'خطأ في الحفظ: {p1}': {
      'en': 'Save error: {p1}',
      'fr': 'Erreur d\'enregistrement : {p1}',
    },
    'خطتك الحالية تسمح بإضافة {p1} منتجاً فقط. قم بترقية خطتك لإضافة منتجات أخرى.': {
      'en':
          'Your current plan allows adding only {p1} products. Upgrade your plan to add more products.',
      'fr':
          'Votre forfait actuel permet d\'ajouter uniquement {p1} produits. Améliorez votre forfait pour en ajouter d\'autres.',
    },
    'خطط الاشتراك': {
      'en': 'Subscription plans',
      'fr': 'Forfaits d\'abonnement',
    },
    'خيارات ظهور عناصر الفاتورة': {
      'en': 'Invoice element visibility options',
      'fr': 'Options d\'affichage des éléments de facture',
    },
    'رقم الأصل موجود بالفعل. أدخل رقمًا آخر.': {
      'en': 'Asset number already exists. Enter another number.',
      'fr': 'Le numéro de l\'actif existe déjà. Saisissez un autre numéro.',
    },
    'رقم الأصل: {p1}': {
      'en': 'Asset number: {p1}',
      'fr': 'Numéro de l\'actif : {p1}',
    },
    'رقم المعدة': {'en': 'Equipment number', 'fr': 'Numéro de l\'équipement'},
    'رقم المعدة:': {
      'en': 'Equipment number:',
      'fr': 'Numéro de l\'équipement :',
    },
    'رمز الدعوة': {'en': 'Invitation code', 'fr': 'Code d\'invitation'},
    'سبب الإلغاء (اختياري)': {
      'en': 'Cancellation reason (optional)',
      'fr': 'Motif d\'annulation (facultatif)',
    },
    'سجل بصمة الوجه الاْن.': {
      'en': 'Register the face print now.',
      'fr': 'Enregistrez l\'empreinte faciale maintenant.',
    },
    'سجل حركات الصنف:': {
      'en': 'Item movement log:',
      'fr': 'Journal des mouvements de l\'article :',
    },
    'سعر الشراء': {'en': 'Purchase price', 'fr': 'Prix d\'achat'},
    'سلة المشتريات': {'en': 'Shopping cart', 'fr': 'Panier d\'achat'},
    'سيتم إرسال طلبك للأدمن للموافقة': {
      'en': 'Your request will be sent to the admin for approval',
      'fr': 'Votre demande sera envoyée à l\'administrateur pour approbation',
    },
    'سيتم إعادة الكميات إلى المخزون عند الحفظ': {
      'en': 'Quantities will be returned to inventory upon saving',
      'fr':
          'Les quantités seront retournées au stock lors de l\'enregistrement',
    },
    'سيتم عرض المنتجات هنا بمجرد إضافتها': {
      'en': 'Products will appear here once added',
      'fr': 'Les produits apparaîtront ici dès qu\'ils sont ajoutés',
    },
    'شعار المؤســسة': {'en': 'Company logo', 'fr': 'Logo de l\'entreprise'},
    'صلاحيات الوصول': {
      'en': 'Access permissions',
      'fr': 'Autorisations d\'accès',
    },
    'صورة واحدة فقط - الرفع الجديد يستبدل القديم': {
      'en': 'Only one image - uploading a new one replaces the old',
      'fr': 'Une seule image - le nouveau téléversement remplace l\'ancien',
    },
    'طلبات الانضمام': {'en': 'Join requests', 'fr': 'Demandes d\'adhésion'},
    'عدد الأصول: {p1}': {
      'en': 'Number of assets: {p1}',
      'fr': 'Nombre d\'actifs : {p1}',
    },
    'عدد الأقساط': {
      'en': 'Number of installments',
      'fr': 'Nombre d\'échéances',
    },
    'عدد فواتير الشراء': {
      'en': 'Number of purchase invoices',
      'fr': 'Nombre de factures d\'achat',
    },
    'عرض سعر - لا يؤثر على المخزون': {
      'en': 'Quotation - does not affect inventory',
      'fr': 'Devis - n\'affecte pas le stock',
    },
    'عن التطبيق': {'en': 'About the app', 'fr': 'À propos de l\'application'},
    'عند حفظ الفاتورة، سيتم إضافة الكميات إلى المخزون': {
      'en': 'When the invoice is saved, quantities will be added to inventory',
      'fr':
          'Lors de l\'enregistrement de la facture, les quantités seront ajoutées au stock',
    },
    'عند حفظ الفاتورة، سيتم خصم الكميات من المخزون': {
      'en':
          'When the invoice is saved, quantities will be deducted from inventory',
      'fr':
          'Lors de l\'enregistrement de la facture, les quantités seront déduites du stock',
    },
    'فاتورة شراء': {'en': 'Purchase invoice', 'fr': 'Facture d\'achat'},
    'فشل إتمام الشراء.': {
      'en': 'Purchase could not be completed.',
      'fr': 'Impossible de finaliser l\'achat.',
    },
    'فشل ضغط الصورة، حاول مرة أخرى': {
      'en': 'Image compression failed, try again',
      'fr': 'Échec de la compression de l\'image, réessayez',
    },
    'قم بتخفيض قيمة الدفعات بمقدار {p1} جنيه حتى يساوي المجموع الإجمالي النهائي.': {
      'en': 'Reduce the payments by {p1} pounds so they equal the final total.',
      'fr':
          'Réduisez les paiements de {p1} livres pour qu\'ils égalent le total final.',
    },
    'قيمة الزيادة': {'en': 'Increase value', 'fr': 'Valeur de l\'augmentation'},
    'كود الصنف (SKU)': {
      'en': 'Item code (SKU)',
      'fr': 'Code de l\'article (SKU)',
    },
    'كود الصنف يجب أن يتكون من أرقام فقط': {
      'en': 'The item code must consist of numbers only',
      'fr': 'Le code de l\'article ne doit contenir que des chiffres',
    },
    'لا تبدأ الرقم بـ 0 بعد كود الدولة': {
      'en': 'Do not start the number with 0 after the country code',
      'fr': 'Ne commencez pas le numéro par 0 après l\'indicatif du pays',
    },
    'لا تبدأ رقم الواتس بـ 0 بعد كود الدولة': {
      'en': 'Do not start the WhatsApp number with 0 after the country code',
      'fr':
          'Ne commencez pas le numéro WhatsApp par 0 après l\'indicatif du pays',
    },
    'لا تستخدم مسافات في رسوم الشحن': {
      'en': 'Do not use spaces in shipping fees',
      'fr': 'N\'utilisez pas d\'espaces dans les frais de livraison',
    },
    'لا توجد أرقام معدات متاحة': {
      'en': 'No equipment numbers available',
      'fr': 'Aucun numéro d\'équipement disponible',
    },
    'لا يمكن إضافة صلاحيات حتى يتم تأكيد حساب الموظف': {
      'en':
          'Permissions cannot be added until the employee account is confirmed',
      'fr':
          'Les autorisations ne peuvent être ajoutées qu\'après confirmation du compte de l\'employé',
    },
    'لتحديد طبيعة الصنف عند قراءة الباركود': {
      'en': 'To classify the item when reading the barcode',
      'fr': 'Pour classer l\'article lors de la lecture du code-barres',
    },
    'لتسجيل الحضور الرجاء تحميل التطبيق (للاندرويد).': {
      'en': 'To record attendance, please download the app (for Android).',
      'fr':
          'Pour enregistrer la présence, veuillez télécharger l\'application (Android).',
    },
    'لعرض الأصناف المتاحة في المخزن': {
      'en': 'To view the items available in the warehouse',
      'fr': 'Pour voir les articles disponibles dans l\'entrepôt',
    },
    'لقد وصلت إلى الحد الأقصى لعدد الأصناف المسموح به في خطتك الحالية ({p1} صنف). الرجاء ترقية خطتك لإضافة المزيد من الأصناف.': {
      'en':
          'You have reached the maximum number of items allowed in your current plan ({p1} items). Please upgrade your plan to add more items.',
      'fr':
          'Vous avez atteint le nombre maximum d\'articles autorisés par votre forfait actuel ({p1} articles). Veuillez améliorer votre forfait pour ajouter plus d\'articles.',
    },
    'لقد وصلت إلى الحد الأقصى لعدد الأصناف المسموح به في خطتك الحالية ({p1} صنف). الرجاء ترقية خطتك لإضافة المزيد.': {
      'en':
          'You have reached the maximum number of items allowed in your current plan ({p1} items). Please upgrade your plan to add more.',
      'fr':
          'Vous avez atteint le nombre maximum d\'articles autorisés par votre forfait actuel ({p1} articles). Veuillez améliorer votre forfait pour en ajouter.',
    },
    'لقد وصلت إلى الحد الأقصى لعدد الأصول المسموح بها. يمكنك ترقية خطتك لإضافة المزيد.': {
      'en':
          'You have reached the maximum number of assets allowed. You can upgrade your plan to add more.',
      'fr':
          'Vous avez atteint le nombre maximum d\'actifs autorisés. Améliorez votre forfait pour en ajouter.',
    },
    'لقد وصلت إلى الحد الأقصى لعدد الأعضاء في الفريق. يرجى ترقية حسابك لزيادة الحد.': {
      'en':
          'You have reached the maximum number of team members. Please upgrade your account to increase the limit.',
      'fr':
          'Vous avez atteint le nombre maximum de membres dans l\'équipe. Améliorez votre compte pour augmenter la limite.',
    },
    'للسنة': {'en': 'For the year', 'fr': 'Pour l\'année'},
    'لم تقم بإنشاء متجر بعد': {
      'en': 'You have not created a store yet',
      'fr': 'Vous n\'avez pas encore créé de boutique',
    },
    'لم يتم العثور على بيانات المستخدم': {
      'en': 'User data not found',
      'fr': 'Données de l\'utilisateur introuvables',
    },
    'متوسط فاتورة الشراء': {
      'en': 'Average purchase invoice',
      'fr': 'Facture d\'achat moyenne',
    },
    'مثال: غيرت رأيي': {
      'en': 'Example: changed my mind',
      'fr': 'Exemple : j\'ai changé d\'avis',
    },
    'مدة القسط': {'en': 'Installment duration', 'fr': 'Durée de l\'échéance'},
    'مرحبًا بك في تطبيق Servexia!\n\n': {
      'en': 'Welcome to the Servexia app!\n\n',
      'fr': 'Bienvenue dans l\'application Servexia !\n\n',
    },
    'مساعدة AI للصنف': {
      'en': 'AI help for the item',
      'fr': 'Aide IA pour l\'article',
    },
    'مصاريف الشحن': {'en': 'Shipping expenses', 'fr': 'Frais d\'expédition'},
    'معرف الموظف': {'en': 'Employee ID', 'fr': 'Identifiant de l\'employé'},
    'معلومات الأصل': {
      'en': 'Asset information',
      'fr': 'Informations de l\'actif',
    },
    'ملخص المعدة المختارة': {
      'en': 'Selected equipment summary',
      'fr': 'Résumé de l\'équipement sélectionné',
    },
    'من فضلك أدخل اسم المعدة': {
      'en': 'Please enter the equipment name',
      'fr': 'Veuillez saisir le nom de l\'équipement',
    },
    'منصة الذكاء الاصطناعي': {'en': 'AI platform', 'fr': 'Plateforme d\'IA'},
    'موافق': {'en': 'OK', 'fr': 'D\'accord'},
    'موديل المعدة': {'en': 'Equipment model', 'fr': 'Modèle de l\'équipement'},
    'موعد انتهاء الاشتراك الحالي:': {
      'en': 'Current subscription expiry:',
      'fr': 'Expiration de l\'abonnement actuel :',
    },
    'نسبة الزيادة': {'en': 'Increase rate', 'fr': 'Taux d\'augmentation'},
    'نسخ البرومبت ثم فتح التطبيق أو الموقع': {
      'en': 'Copy the prompt then open the app or website',
      'fr': 'Copier le prompt puis ouvrir l\'application ou le site',
    },
    'نسخ البرومبت وفتح الأداة': {
      'en': 'Copy the prompt and open the tool',
      'fr': 'Copier le prompt et ouvrir l\'outil',
    },
    'نسخ وفتح الأداة': {
      'en': 'Copy and open the tool',
      'fr': 'Copier et ouvrir l\'outil',
    },
    'نوع النشاط': {'en': 'Business type', 'fr': 'Type d\'activité'},
    'هذا التطبيق مخصص لإدارة فرق الصيانة بكفاءة عالية، متابعة الأصول والمعدات، تسجيل المهام والأنشطة اليومية للفريق.': {
      'en':
          'This app is designed to manage maintenance teams with high efficiency, track assets and equipment, and record the team\'s daily tasks and activities.',
      'fr':
          'Cette application est conçue pour gérer efficacement les équipes de maintenance, suivre les actifs et équipements, et enregistrer les tâches et activités quotidiennes de l\'équipe.',
    },
    'هل التطبيق مفيد ليك؟': {
      'en': 'Is the app useful for you?',
      'fr': 'L\'application vous est-elle utile ?',
    },
    'هناك تحديث متاح للتطبيق. يرجى التحديث للحصول على المزايا الأخيرة.': {
      'en':
          'An app update is available. Please update to get the latest features.',
      'fr':
          'Une mise à jour de l\'application est disponible. Veuillez mettre à jour pour profiter des dernières fonctionnalités.',
    },
    'وجّه الكاميرا نحو QR الخاص بالمجموعة': {
      'en': 'Point the camera at the group\'s QR code',
      'fr': 'Dirigez la caméra vers le QR du groupe',
    },
    'وجّه الكاميرا نحو باركود أو QR الخاص بالصنف': {
      'en': 'Point the camera at the item\'s barcode or QR',
      'fr': 'Dirigez la caméra vers le code-barres ou QR de l\'article',
    },
    'وحدة القياس مطلوبة': {
      'en': 'Unit of measure is required',
      'fr': 'L\'unité de mesure est requise',
    },
    'وصلت إلى حد منتجات خطتك': {
      'en': 'You have reached your plan\'s product limit',
      'fr': 'Vous avez atteint la limite de produits de votre forfait',
    },
    'وقت الدخول': {'en': 'Check-in time', 'fr': 'Heure d\'arrivée'},
    'يجب الموافقة على الشروط والأحكام أولاً': {
      'en': 'You must accept the Terms & Conditions first',
      'fr': 'Vous devez d\'abord accepter les conditions générales',
    },
    'يجب تسجيل الدخول قبل شراء الاشتراك.': {
      'en': 'You must log in before purchasing a subscription.',
      'fr': 'Vous devez vous connecter avant d\'acheter un abonnement.',
    },
    'يرجى الانتظار وعدم إغلاق الشاشة': {
      'en': 'Please wait and do not close the screen',
      'fr': 'Veuillez patienter sans fermer l\'écran',
    },
    'يرجى تسجيل الدخول أولًا لإتمام الطلب': {
      'en': 'Please log in first to complete the order',
      'fr': 'Veuillez d\'abord vous connecter pour finaliser la commande',
    },
    '• تُنسخ بيانات الأصل كاملة (الموقع، المكان، الاسم، الموديل).\n': {
      'en': '• The asset data is copied in full (site, place, name, model).\n',
      'fr':
          '• Les données de l\'actif sont copiées intégralement (site, emplacement, nom, modèle).\n',
    },
    '• تُنسخ بيانات الصنف كاملة (الاسم، الكمية، السعر، التكلفة، الوحدة).\n': {
      'en':
          '• The item data is copied in full (name, quantity, price, cost, unit).\n',
      'fr':
          '• Les données de l\'article sont copiées intégralement (nom, quantité, prix, coût, unité).\n',
    },
    '⚠ يجب تسجيل الدخول أولاً لعرض طلباتك': {
      'en': '⚠ You must log in first to view your orders',
      'fr': '⚠ Vous devez d\'abord vous connecter pour voir vos commandes',
    },
    '✓ متوفر في المخزن': {
      'en': '✓ Available in the warehouse',
      'fr': '✓ Disponible dans l\'entrepôt',
    },
    'اختر لغة التطبيق': {
      'en': 'Choose the app language',
      'fr': 'Choisissez la langue de l\'application',
    },
    'تحميل التطبيق للأندرويد': {
      'en': 'Download the Android app',
      'fr': 'Télécharger l\'application Android',
    },
    'تم تغيير اللغة إلى {language}': {
      'en': 'Language changed to {language}',
      'fr': 'Langue changée en {language}',
    },
    'مشاركة التطبيق': {'en': 'Share the app', 'fr': 'Partager l\'application'},
    '{p1} ج.م': {'en': '{p1} EGP', 'fr': '{p1} EGP'},
    'أهلاً {p1} أود التواصل معك بخصوص طلبك رقم{p2}.\nشكراً لك!': {
      'en':
          'Hello {p1}, I would like to contact you regarding your order No. {p2}.\nThank you!',
      'fr':
          'Bonjour {p1}, je souhaite vous contacter au sujet de votre commande n° {p2}.\nMerci !',
    },
    'مرحبًا بك في تطبيق Servexia!\n\nقبل استخدام التطبيق، يرجى قراءة الشروط والأحكام التالية بعناية. باستخدامك للتطبيق فإنك توافق على الالتزام بها.': {
      'en':
          'Welcome to the Servexia app!\n\nBefore using the app, please read the following Terms & Conditions carefully. By using the app you agree to abide by them.',
      'fr':
          'Bienvenue dans l\'application Servexia !\n\nAvant d\'utiliser l\'application, veuillez lire attentivement les conditions générales suivantes. En utilisant l\'application, vous acceptez de vous y conformer.',
    },
    'هل أنت متأكد من إزالة "{p1}" من المتجر الإلكتروني؟\n\n⚠️ سيتم حذف الصور والسعر الخاص بالمتجر.': {
      'en':
          'Are you sure you want to remove "{p1}" from the online store?\n\n⚠️ The store images and price will be deleted.',
      'fr':
          'Voulez-vous vraiment retirer « {p1} » de la boutique en ligne ?\n\n⚠️ Les images et le prix de la boutique seront supprimés.',
    },
    '• تُنسخ الفاتورة ببياناتها الكاملة (الأصناف، الإجماليات، طريقة الدفع، الأقساط).\n• يُولَّد رقم فاتورة جديد من تسلسل الفرع الهدف، ويُحتفظ بالتاريخ التجاري الأصلي.\n• يُعاد ربط العميل/المورد تلقائياً (يُنسخ إن لم يكن موجوداً)، ولا تُنفَّذ حركات مخزنية.\n• فواتير المرتجع لا تُنسخ لأنها مرتبطة بفواتيرها الأصلية في الفرع المصدر.': {
      'en':
          '• The invoice is copied with all its data (items, totals, payment method, installments).\n• A new invoice number is generated from the target branch\'s sequence, and the original business date is kept.\n• The customer/supplier is relinked automatically (copied if not present), and no stock movements are executed.\n• Return invoices are not copied because they are linked to their original invoices in the source branch.',
      'fr':
          '• La facture est copiée avec toutes ses données (articles, totaux, mode de paiement, échéances).\n• Un nouveau numéro de facture est généré depuis la séquence de la branche cible, et la date commerciale d\'origine est conservée.\n• Le client/fournisseur est relié automatiquement (copié s\'il est absent), et aucun mouvement de stock n\'est exécuté.\n• Les factures de retour ne sont pas copiées car elles sont liées à leurs factures originales dans la branche source.',
    },
    '• تُنسخ المهمة كمهمة جديدة بحالة "قيد التنفيذ" في الفرع الهدف.\n• تُنسخ الأصول المرتبطة بالمهمة تلقائياً إن لم تكن موجودة في الفرع الهدف.\n• تُربط المهمة بالأعضاء الموجودين في الفرع الهدف فقط، ولا يُنسخ سجل التعليقات السابق.': {
      'en':
          '• The task is copied as a new task with status "In progress" in the target branch.\n• Assets linked to the task are copied automatically if they do not exist in the target branch.\n• The task is linked only to members existing in the target branch; previous comments are not copied.',
      'fr':
          '• La tâche est copiée comme nouvelle tâche au statut « En cours » dans la branche cible.\n• Les actifs liés à la tâche sont copiés automatiquement s\'ils n\'existent pas dans la branche cible.\n• La tâche est liée uniquement aux membres existants dans la branche cible ; les commentaires précédents ne sont pas copiés.',
    },
    '• تُنسخ بيانات الأصل كاملة (الموقع، المكان، الاسم، الموديل).\n• لا يُنسخ سجل أعمال الصيانة السابق لأنه تاريخ يخص الفرع المصدر.\n• إذا كان رقم الأصل مستخدماً في الفرع الهدف يُولَّد رقم جديد تلقائياً.': {
      'en':
          '• The asset data is copied in full (site, place, name, model).\n• The previous maintenance work log is not copied because it is history belonging to the source branch.\n• If the asset number is already used in the target branch, a new number is generated automatically.',
      'fr':
          '• Les données de l\'actif sont copiées intégralement (site, emplacement, nom, modèle).\n• L\'historique des travaux de maintenance n\'est pas copié car il appartient à la branche source.\n• Si le numéro de l\'actif est déjà utilisé dans la branche cible, un nouveau numéro est généré automatiquement.',
    },
    '• تُنسخ بيانات الصنف كاملة (الاسم، الكمية، السعر، التكلفة، الوحدة، الموقع).\n• يُنشأ حركة إدخال افتتاحية لكل صنف منسوخ، ولا يُنسخ سجل الحركات السابق.\n• إذا كان كود الصنف مستخدماً في الفرع الهدف يُولَّد كود جديد تلقائياً.': {
      'en':
          '• The item data is copied in full (name, quantity, price, cost, unit, location).\n• An opening stock-in movement is created for each copied item; the previous movement log is not copied.\n• If the item code is already used in the target branch, a new code is generated automatically.',
      'fr':
          '• Les données de l\'article sont copiées intégralement (nom, quantité, prix, coût, unité, emplacement).\n• Un mouvement d\'entrée initial est créé pour chaque article copié ; l\'historique des mouvements précédents n\'est pas copié.\n• Si le code de l\'article est déjà utilisé dans la branche cible, un nouveau code est généré automatiquement.',
    },
    '• تُنسخ بيانات جهة التعامل كاملة (الاسم، الهاتف، العنوان، النوع، الملاحظات).\n• من يوجد مسبقاً في الفرع الهدف بنفس الاسم والهاتف يُتخطى دون تكرار.\n• فواتير كل جهة تبقى في الفرع المصدر؛ استخدم نسخ الفواتير لنقل سجلاتها.': {
      'en':
          '• The business contact data is copied in full (name, phone, address, type, notes).\n• Anyone already in the target branch with the same name and phone is skipped without duplication.\n• Each contact\'s invoices stay in the source branch; use invoice copying to move their records.',
      'fr':
          '• Les données du contact sont copiées intégralement (nom, téléphone, adresse, type, notes).\n• Toute personne déjà présente dans la branche cible avec le même nom et téléphone est ignorée sans doublon.\n• Les factures de chaque contact restent dans la branche source ; utilisez la copie des factures pour transférer leurs registres.',
    },
    '• يُضاف العضو إلى الفرع الهدف كعضو معتمد مباشرة.\n• تُنسخ صورته وبصمة وجهه وصلاحياته إن وُجدت.\n• لا يُنسخ سجل الحضور والانصراف السابق، ومن يوجد مسبقاً في الفرع الهدف يتم تخطيه.': {
      'en':
          '• The member is added to the target branch directly as a confirmed member.\n• Their photo, face print and permissions are copied if they exist.\n• The previous attendance log is not copied, and anyone already in the target branch is skipped.',
      'fr':
          '• Le membre est ajouté à la branche cible directement comme membre confirmé.\n• Sa photo, son empreinte faciale et ses autorisations sont copiées si elles existent.\n• L\'historique de présence précédent n\'est pas copié, et toute personne déjà présente dans la branche cible est ignorée.',
    },
    'الصنف {name} غير موجود في المخزون.': {
      'en': 'The item {name} was not found in inventory.',
      'fr': 'L\'article {name} est introuvable dans le stock.',
    },
    'الصنف {name} لا يحتوي على معرف مخزون.': {
      'en': 'The item {name} has no inventory ID.',
      'fr': 'L\'article {name} n\'a pas d\'identifiant de stock.',
    },
    'الكمية المتاحة من {name} هي {qty} فقط.': {
      'en': 'The available quantity of {name} is only {qty}.',
      'fr': 'La quantité disponible de {name} est seulement de {qty}.',
    },
    'الاشتراك يُحتسب لمالك الحساب ومجموعاته التابعة له فقط، ولا يشمل المجموعات التي ينضم إليها بصفته عضوًا.': {
      'en':
          'The subscription is counted only for the account owner and their own groups, and does not include groups they join as a member.',
      'fr':
          'L\'abonnement est compté uniquement pour le propriétaire du compte et ses propres groupes, et n\'inclut pas les groupes qu\'il rejoint en tant que membre.',
    },
    'اللون: {p1} | المقاس: {p2}': {
      'en': 'Color: {p1} | Size: {p2}',
      'fr': 'Couleur : {p1} | Taille : {p2}',
    },
    'بيانات المؤســسة': {
      'en': 'Company details',
      'fr': 'Informations de l\'entreprise',
    },
    'تسجيل الدخول باستخدام': {'en': 'Sign in using', 'fr': 'Se connecter avec'},
    'تم تخطي {skipped}.': {
      'en': 'Skipped {skipped}.',
      'fr': '{skipped} ignorés.',
    },
    'حالة العطل:': {'en': 'Malfunction status:', 'fr': 'Statut de la panne :'},
    'شرح طريقة عمل التطبيق': {
      'en': 'How the app works',
      'fr': 'Comment fonctionne l\'application',
    },
    'فشل {failed}.': {'en': 'Failed {failed}.', 'fr': '{failed} échoués.'},
    'فواتير: {name}': {'en': 'Invoices: {name}', 'fr': 'Factures : {name}'},
    'لقد وصلت إلى الحد الأقصى لعدد الفواتير في هذا الشهر.': {
      'en': 'You have reached the maximum number of invoices this month.',
      'fr': 'Vous avez atteint le nombre maximum de factures ce mois-ci.',
    },
    'لقد وصلت إلى الحد الأقصى لعدد الفواتير في هذا الشهر. يرجى ترقية الخطة للمتابعة.': {
      'en':
          'You have reached the maximum number of invoices this month. Please upgrade your plan to continue.',
      'fr':
          'Vous avez atteint le nombre maximum de factures ce mois-ci. Veuillez améliorer votre forfait pour continuer.',
    },
    'لم تكتمل عملية النسخ': {
      'en': 'The copy operation did not complete',
      'fr': 'L\'opération de copie n\'a pas abouti',
    },
    'نسخ الصنف إلى فرع آخر': {
      'en': 'Copy the item to another branch',
      'fr': 'Copier l\'article vers une autre branche',
    },
    'هل تريد حذف {name}؟': {'en': 'Delete {name}?', 'fr': 'Supprimer {name} ?'},
    // ── لوحة الحسابات وفولدر accounts/ ──
    'الحسابات': {'en': 'Accounts', 'fr': 'Comptes'},
    'الحسابات والإحصائيات': {
      'en': 'Accounts & statistics',
      'fr': 'Comptes et statistiques',
    },
    'جاري تحميل الحسابات…': {
      'en': 'Loading accounts…',
      'fr': 'Chargement des comptes…',
    },
    'تعذر تحميل الحسابات': {
      'en': 'Could not load accounts',
      'fr': 'Impossible de charger les comptes',
    },
    'هذا الفرع': {'en': 'This branch', 'fr': 'Cette branche'},
    'كل فروعي ({p1})': {
      'en': 'All my branches ({p1})',
      'fr': 'Toutes mes branches ({p1})',
    },
    'كل الفروع': {'en': 'All branches', 'fr': 'Toutes les branches'},
    'بيانات مالية لهذا الفرع فقط': {
      'en': 'Financial data for this branch only',
      'fr': 'Données financières pour cette branche uniquement',
    },
    'صافي المبيعات': {'en': 'Net sales', 'fr': 'Ventes nettes'},
    'صافي المشتريات': {'en': 'Net purchases', 'fr': 'Achats nets'},
    '({p1} فاتورة)': {'en': '({p1} invoices)', 'fr': '({p1} factures)'},
    'مرتجعات المبيعات': {'en': 'Sales returns', 'fr': 'Retours de ventes'},
    'مرتجعات المشتريات': {'en': 'Purchases returns', 'fr': 'Retours d\'achats'},
    'صافي الربح المقدر': {
      'en': 'Estimated net profit',
      'fr': 'Bénéfice net estimé',
    },
    'صافي الربح': {'en': 'Net profit', 'fr': 'Bénéfice net'},
    'التدفق النقدي': {'en': 'Cash flow', 'fr': 'Flux de trésorerie'},
    'نقدي (كاش)': {'en': 'Cash', 'fr': 'Espèces'},
    'محصل {p1} من {p2} قسط': {
      'en': '{p1} of {p2} installments collected',
      'fr': '{p1} échéances encaissées sur {p2}',
    },
    'أقساط متأخرة': {'en': 'Overdue installments', 'fr': 'Échéances en retard'},
    '({p1} قسط)': {'en': '({p1} installments)', 'fr': '({p1} échéances)'},
    'إجمالي المحصل': {'en': 'Total collected', 'fr': 'Total encaissé'},
    'إجمالي المستحق': {'en': 'Total outstanding', 'fr': 'Total restant dû'},
    'الأرصدة والمستحقات': {
      'en': 'Balances & receivables',
      'fr': 'Soldes et créances',
    },
    'لنا عند العملاء': {
      'en': 'Due from customers',
      'fr': 'À recevoir des clients',
    },
    'علينا للموردين': {'en': 'Due to suppliers', 'fr': 'Dû aux fournisseurs'},
    'منها متأخرة: {p1}': {
      'en': 'Of which overdue: {p1}',
      'fr': 'Dont en retard : {p1}',
    },
    'عرض التفاصيل': {'en': 'View details', 'fr': 'Voir les détails'},
    'مقارنة الفروع': {
      'en': 'Branch comparison',
      'fr': 'Comparaison des branches',
    },
    'ترتيب الفروع حسب صافي الربح المقدر': {
      'en': 'Branches ranked by estimated net profit',
      'fr': 'Branches classées par bénéfice net estimé',
    },
    'الحالي': {'en': 'Current', 'fr': 'Actuelle'},
    'إجراءات سريعة': {'en': 'Quick actions', 'fr': 'Actions rapides'},
    'العملاء (لنا) — {p1}': {
      'en': 'Customers (receivable) — {p1}',
      'fr': 'Clients (à recevoir) — {p1}',
    },
    'الموردون (علينا) — {p1}': {
      'en': 'Suppliers (payable) — {p1}',
      'fr': 'Fournisseurs (à payer) — {p1}',
    },
    'ابحث بالاسم أو الهاتف': {
      'en': 'Search by name or phone',
      'fr': 'Rechercher par nom ou téléphone',
    },
    'لا توجد بيانات': {'en': 'No data', 'fr': 'Aucune donnée'},
    'المتبقي': {'en': 'Remaining', 'fr': 'Restant'},
    'عدد الفواتير': {'en': 'Invoices count', 'fr': 'Nombre de factures'},
    'إجمالي التعاملات': {
      'en': 'Total transactions',
      'fr': 'Total des transactions',
    },
    'المحصل': {'en': 'Collected', 'fr': 'Encaissé'},
    'متأخر: {p1}': {'en': 'Overdue: {p1}', 'fr': 'En retard : {p1}'},
    'سداد كامل': {'en': 'Fully settled', 'fr': 'Entièrement réglé'},
    'TFLite غير مدعوم على Flutter Web': {
      'en': 'TFLite is not supported on Flutter Web',
      'fr': 'TFLite n’est pas pris en charge sur Flutter Web',
    },
    'أدخل اسم الباقة.': {
      'en': 'Enter the plan name.',
      'fr': 'Saisissez le nom du forfait.',
    },
    'أدخل بريدًا إلكترونيًا صحيحًا': {
      'en': 'Enter a valid email address',
      'fr': 'Saisissez une adresse e-mail valide',
    },
    'أرصدة العملاء والموردين': {
      'en': 'Customer & supplier balances',
      'fr': 'Soldes clients et fournisseurs',
    },
    'أرصدة كل الحسابات مع PDF': {
      'en': 'All account balances with PDF',
      'fr': 'Soldes de tous les comptes avec PDF',
    },
    'أصبحت هذه المجموعة فرعاً تابعاً لـ«': {
      'en': 'This group is now a branch of «',
      'fr': 'Ce groupe est désormais une branche de «',
    },
    'أصل بدون اسم': {'en': 'Unnamed asset', 'fr': 'Actif sans nom'},
    'أصناف المخزون': {'en': 'Inventory items', 'fr': 'Articles en stock'},
    'أصول': {'en': 'Assets', 'fr': 'Actifs'},
    'أنت داخل فرع تابع لمجموعة «': {
      'en': 'You are inside a branch of the group «',
      'fr': 'Vous êtes dans une branche du groupe «',
    },
    'أهلاً بك في النظام المحاسبي': {
      'en': 'Welcome to the accounting system',
      'fr': 'Bienvenue dans le système comptable',
    },
    'إجمالي الأصول': {'en': 'Total assets', 'fr': 'Total des actifs'},
    'إجمالي الإيرادات': {'en': 'Total revenue', 'fr': 'Total des revenus'},
    'إجمالي التكلفة': {'en': 'Total cost', 'fr': 'Coût total'},
    'إجمالي الخصوم': {'en': 'Total liabilities', 'fr': 'Total des passifs'},
    'إجمالي الدائن:': {'en': 'Total credit:', 'fr': 'Total crédit :'},
    'إجمالي المدين:': {'en': 'Total debit:', 'fr': 'Total débit :'},
    'إجمالي المصروفات': {'en': 'Total expenses', 'fr': 'Total des dépenses'},
    'إجمالي حركة الفترة': {
      'en': 'Total period activity',
      'fr': 'Activité totale de la période',
    },
    'إجمالي حقوق الملكية': {
      'en': 'Total equity',
      'fr': 'Total des capitaux propres',
    },
    'إدارة الفروع وربطها': {
      'en': 'Branch management & linking',
      'fr': 'Gestion et liaison des succursales',
    },
    'إدخال أرصدة افتتاحية (للانتقال من دفتر قديم)': {
      'en': 'Enter opening balances (to migrate from an old ledger)',
      'fr':
          'Saisir des soldes d’ouverture (migration depuis un ancien registre)',
    },
    'إضافة حساب تحت:': {
      'en': 'Add account under:',
      'fr': 'Ajouter un compte sous :',
    },
    'إضافة حساب رئيسي جذري': {
      'en': 'Add a root main account',
      'fr': 'Ajouter un compte principal racine',
    },
    'إضافة سطر آخر': {
      'en': 'Add another line',
      'fr': 'Ajouter une autre ligne',
    },
    'إضافة فرعي': {'en': 'Add sub-account', 'fr': 'Ajouter un sous-compte'},
    'إلى تاريخ': {'en': 'To date', 'fr': 'Jusqu’au'},
    'إلى:': {'en': 'To:', 'fr': 'Au :'},
    'إنشاء النظام بالأرصدة الافتتاحية': {
      'en': 'Create the system with opening balances',
      'fr': 'Créer le système avec les soldes d’ouverture',
    },
    'إنشاء نسخة احتياطية الآن': {
      'en': 'Create a backup now',
      'fr': 'Créer une sauvegarde maintenant',
    },
    'إيرادات': {'en': 'Revenue', 'fr': 'Revenus'},
    'إيقاف': {'en': 'Stop', 'fr': 'Arrêter'},
    'ابحث باسم الحساب أو الكود...': {
      'en': 'Search by account name or code...',
      'fr': 'Rechercher par nom de compte ou code...',
    },
    'ابحث عن البلد': {'en': 'Search country', 'fr': 'Rechercher un pays'},
    'ابحث عن المحافظة': {'en': 'Search state', 'fr': 'Rechercher un État'},
    'ابحث عن المدينة': {'en': 'Search city', 'fr': 'Rechercher une ville'},
    'ابدأ التجربة': {'en': 'Start free trial', 'fr': 'Commencer l’essai'},
    'اختر الحساب': {'en': 'Select account', 'fr': 'Sélectionner un compte'},
    'اختر الفرع الذي تريد نسخ "{label}" إليه': {
      'en': 'Choose the branch to copy "{label}" to',
      'fr': 'Choisissez la succursale vers laquelle copier « {label} »',
    },
    'اختر المعدة': {
      'en': 'Select equipment',
      'fr': 'Sélectionner un équipement',
    },
    'اختر المعدة ': {
      'en': 'Select equipment ',
      'fr': 'Sélectionner un équipement ',
    },
    'اختر المنتج الشهري والسنوي.': {
      'en': 'Choose both the monthly and yearly products.',
      'fr': 'Choisissez les produits mensuel et annuel.',
    },
    'اختر شهر للفلترة': {
      'en': 'Choose a month to filter',
      'fr': 'Choisissez un mois à filtrer',
    },
    'اختر عضو واحد على الأقل': {
      'en': 'Select at least one member',
      'fr': 'Sélectionnez au moins un membre',
    },
    'اختر منتجين مختلفين للشهري والسنوي.': {
      'en': 'Choose two different products for monthly and yearly.',
      'fr': 'Choisissez deux produits différents pour le mensuel et l’annuel.',
    },
    'اربط مجموعاتك الأخرى كفروع تابعة لهذه المجموعة لتظهر لك مقارنة موحدة للأداء والقوائم المالية.': {
      'en':
          'Link your other groups as branches of this group to see a unified comparison of performance and financial statements.',
      'fr':
          'Liez vos autres groupes en tant que succursales de ce groupe pour obtenir une comparaison unifiée des performances et des états financiers.',
    },
    'اربط مجموعاتك كفروع وشاهد القوائم الموحدة': {
      'en': 'Link your groups as branches and view consolidated statements',
      'fr': 'Liez vos groupes en succursales et consultez les états consolidés',
    },
    'استخدم كاميرا الهاتف لمسح رمز المجموعة': {
      'en': 'Use the phone camera to scan the group code',
      'fr': 'Utilisez la caméra du téléphone pour scanner le code du groupe',
    },
    'استعادة': {'en': 'Restore', 'fr': 'Restaurer'},
    'استعادة الآن': {'en': 'Restore now', 'fr': 'Restaurer maintenant'},
    'استمتع بجميع مزايا Servexia لمدة 30 يومًا مجانًا.': {
      'en': 'Enjoy all Servexia features free for 30 days.',
      'fr':
          'Profitez de toutes les fonctionnalités de Servexia gratuitement pendant 30 jours.',
    },
    'اسم الأصل': {'en': 'Asset name', 'fr': 'Nom de l’actif'},
    'اسم الباقة': {'en': 'Plan name', 'fr': 'Nom du forfait'},
    'اسم الحساب': {'en': 'Account name', 'fr': 'Nom du compte'},
    'اسم المؤسسة': {'en': 'Organization name', 'fr': 'Nom de l’organisation'},
    'اضغط لاختيار حساب': {
      'en': 'Tap to select an account',
      'fr': 'Appuyez pour sélectionner un compte',
    },
    'اكتب اسم الحساب أولاً.': {
      'en': 'Enter the account name first.',
      'fr': 'Saisissez d’abord le nom du compte.',
    },
    'اكتب الرسالة هنا': {
      'en': 'Write your message here',
      'fr': 'Écrivez votre message ici',
    },
    'اكتب الرصيد الافتتاحي لكل حساب (مدين أو دائن — ليس الاثنين معاً). لازم مجموع المدين يساوي مجموع الدائن.': {
      'en':
          'Enter the opening balance for each account (debit or credit — not both). Total debits must equal total credits.',
      'fr':
          'Saisissez le solde d’ouverture de chaque compte (débit ou crédit — pas les deux). Le total des débits doit être égal au total des crédits.',
    },
    'اكتب عنوان الرسالة': {
      'en': 'Write the message subject',
      'fr': 'Saisissez l’objet du message',
    },
    'اكتب وصف القيد (البيان).': {
      'en': 'Enter the entry description (narration).',
      'fr': 'Saisissez la description de l’écriture (libellé).',
    },
    'الأداء الموحد لكل فرع في جدول واحد مع PDF': {
      'en': 'Unified performance of every branch in one table with PDF',
      'fr':
          'Performances unifiées de chaque succursale dans un tableau avec PDF',
    },
    'الأدوات': {'en': 'Tools', 'fr': 'Outils'},
    'الأرباح والخسائر مع هامش الربح': {
      'en': 'Profit & loss with profit margin',
      'fr': 'Profits et pertes avec marge bénéficiaire',
    },
    'الأرصدة الافتتاحية غير متوازنة: الفرق =': {
      'en': 'Opening balances are unbalanced: difference =',
      'fr': 'Les soldes d’ouverture ne sont pas équilibrés : différence =',
    },
    'الأرصدة متوازنة ✓': {
      'en': 'Balances are balanced ✓',
      'fr': 'Soldes équilibrés ✓',
    },
    'الأصل': {'en': 'Asset', 'fr': 'Actif'},
    'الأصل "{label}"': {'en': 'Asset "{label}"', 'fr': 'Actif « {label} »'},
    'الأصول والخصوم وحقوق الملكية': {
      'en': 'Assets, liabilities & equity',
      'fr': 'Actifs, passifs et capitaux propres',
    },
    'الإجمالي الكلي': {'en': 'Grand total', 'fr': 'Total général'},
    'الإجمالي الموحد': {'en': 'Consolidated total', 'fr': 'Total consolidé'},
    'الإجمالي النهائي المطلوب': {
      'en': 'Final amount due',
      'fr': 'Montant final dû',
    },
    'الإيرادات': {'en': 'Revenue', 'fr': 'Revenus'},
    'الاسم الجديد': {'en': 'New name', 'fr': 'Nouveau nom'},
    'الاسم بالكامل': {'en': 'Full name', 'fr': 'Nom complet'},
    'الاسم لا يمكن أن يكون فارغاً.': {
      'en': 'The name cannot be empty.',
      'fr': 'Le nom ne peut pas être vide.',
    },
    'الاشتراك الآن': {'en': 'Subscribe now', 'fr': 'S’abonner maintenant'},
    'الباقات المسجلة': {'en': 'Registered plans', 'fr': 'Forfaits enregistrés'},
    'الباقة غير متاحة حاليًا، حاول مرة أخرى.': {
      'en': 'The plan is currently unavailable, please try again.',
      'fr': 'Le forfait est actuellement indisponible, veuillez réessayer.',
    },
    'البدء بأرصدة صفرية (التاريخ يبدأ من النهاردة)': {
      'en': 'Start with zero balances (history starts from today)',
      'fr':
          'Commencer avec des soldes nuls (l’historique commence aujourd’hui)',
    },
    'البريد': {'en': 'Email', 'fr': 'E-mail'},
    'البريد الإلكتروني (اختياري)': {
      'en': 'Email (optional)',
      'fr': 'E-mail (facultatif)',
    },
    'البلد': {'en': 'Country', 'fr': 'Pays'},
    'البيان / الوصف': {
      'en': 'Narration / Description',
      'fr': 'Libellé / Description',
    },
    'الترقية الآن': {
      'en': 'Upgrade now',
      'fr': 'Passer à la version supérieure',
    },
    'التوقيت': {'en': 'Time', 'fr': 'Heure'},
    'الحالة:': {'en': 'Status:', 'fr': 'Statut :'},
    'الحساب': {'en': 'Account', 'fr': 'Compte'},
    'الخروج:': {'en': 'Exit:', 'fr': 'Sortie :'},
    'الخصوم': {'en': 'Liabilities', 'fr': 'Passifs'},
    'الخصوم + حقوق الملكية': {
      'en': 'Liabilities + equity',
      'fr': 'Passifs + capitaux propres',
    },
    'الدخول:': {'en': 'Entry:', 'fr': 'Entrée :'},
    'الدور': {'en': 'Role', 'fr': 'Rôle'},
    'الرسالة': {'en': 'Message', 'fr': 'Message'},
    'الرصيد': {'en': 'Balance', 'fr': 'Solde'},
    'الرصيد الحالي': {'en': 'Current balance', 'fr': 'Solde actuel'},
    'الرقم': {'en': 'No.', 'fr': 'N°'},
    'السعر من Google Play • تجديد تلقائي': {
      'en': 'Price from Google Play • Auto-renewal',
      'fr': 'Prix sur Google Play • Renouvellement automatique',
    },
    'السعر:': {'en': 'Price:', 'fr': 'Prix :'},
    'الشارع': {'en': 'Street', 'fr': 'Rue'},
    'الشجرة المحاسبية الكاملة': {
      'en': 'The full chart of accounts',
      'fr': 'Le plan comptable complet',
    },
    'الشقة': {'en': 'Apartment', 'fr': 'Appartement'},
    'الصنف "{label}"': {'en': 'Item "{label}"', 'fr': 'Article « {label} »'},
    'الصنف غير موجود': {'en': 'Item not found', 'fr': 'Article introuvable'},
    'الطلبات الجديدة': {'en': 'New orders', 'fr': 'Nouvelles commandes'},
    'العضو "{label}"': {'en': 'Member "{label}"', 'fr': 'Membre « {label} »'},
    'العمارة': {'en': 'Building', 'fr': 'Bâtiment'},
    'العمليات المحاسبية': {
      'en': 'Accounting operations',
      'fr': 'Opérations comptables',
    },
    'الفترة:': {'en': 'Period:', 'fr': 'Période :'},
    'الفرع / المجموعة': {'en': 'Branch / Group', 'fr': 'Succursale / Groupe'},
    'الفروع التابعة لهذه المجموعة': {
      'en': 'Branches of this group',
      'fr': 'Succursales de ce groupe',
    },
    'الفواتير التي لها قيد بالفعل لن تتأثر.\n\nهل تريد المتابعة؟': {
      'en':
          'Invoices that already have an entry will not be affected.\n\nDo you want to continue?',
      'fr':
          'Les factures ayant déjà une écriture ne seront pas affectées.\n\nVoulez-vous continuer ?',
    },
    'القيد غير متوازن: المدين لا يساوي الدائن.': {
      'en': 'Entry is unbalanced: debit does not equal credit.',
      'fr': 'Écriture non équilibrée : le débit n’est pas égal au crédit.',
    },
    'القيد يحتاج سطرين مكتملين على الأقل (حساب + مبلغ).': {
      'en': 'The entry needs at least two complete lines (account + amount).',
      'fr':
          'L’écriture nécessite au moins deux lignes complètes (compte + montant).',
    },
    'القيود': {'en': 'Entries', 'fr': 'Écritures'},
    'الكمية الحالية': {'en': 'Current quantity', 'fr': 'Quantité actuelle'},
    'الكمية المطلوبة للصنف': {
      'en': 'Required quantity for the item',
      'fr': 'Quantité requise pour l’article',
    },
    'الكمية غير كافية في المخزون.': {
      'en': 'Insufficient quantity in stock.',
      'fr': 'Quantité insuffisante en stock.',
    },
    'الكود': {'en': 'Code', 'fr': 'Code'},
    'الكود:': {'en': 'Code:', 'fr': 'Code :'},
    'المحافظة': {'en': 'State', 'fr': 'État'},
    'المحفوظة قبل تفعيل النظام المحاسبي والتي ليس لها قيد بعد. ': {
      'en':
          'saved before enabling the accounting system that have no entry yet. ',
      'fr':
          'enregistrées avant l’activation du système comptable et sans écriture. ',
    },
    'المخزن': {'en': 'Warehouse', 'fr': 'Entrepôt'},
    'المدينة': {'en': 'City', 'fr': 'Ville'},
    'المسمى الوظيفي': {'en': 'Job title', 'fr': 'Poste'},
    'المصروفات': {'en': 'Expenses', 'fr': 'Dépenses'},
    'المصروفات التشغيلية والإدارية': {
      'en': 'Operating & administrative expenses',
      'fr': 'Dépenses opérationnelles et administratives',
    },
    'المعدات المرتبطة': {'en': 'Linked equipment', 'fr': 'Équipements liés'},
    'المقارنة تشمل:': {
      'en': 'Comparison includes:',
      'fr': 'La comparaison inclut :',
    },
    'المكلفون بالمهمة': {'en': 'Task assignees', 'fr': 'Personnes assignées'},
    'المنطقة أو الحي': {
      'en': 'District or neighborhood',
      'fr': 'Quartier ou district',
    },
    'المهمة "{label}"': {'en': 'Task "{label}"', 'fr': 'Tâche « {label} »'},
    'الميزان غير متوازن — فرق:': {
      'en': 'Trial balance is unbalanced — difference:',
      'fr': 'Balance non équilibrée — écart :',
    },
    'الميزان متوازن — إجمالي المدين = إجمالي الدائن': {
      'en': 'Trial balance is balanced — total debits = total credits',
      'fr': 'Balance équilibrée — total débits = total crédits',
    },
    'الميزانية العمومية': {'en': 'Balance sheet', 'fr': 'Bilan'},
    'الميزانية العمومية (المركز المالي)': {
      'en': 'Balance sheet (financial position)',
      'fr': 'Bilan (situation financière)',
    },
    'الميزانية متوازنة: الأصول = الخصوم + حقوق الملكية': {
      'en': 'The balance sheet is balanced: assets = liabilities + equity',
      'fr': 'Le bilan est équilibré : actifs = passifs + capitaux propres',
    },
    'النسخ الاحتياطي': {'en': 'Backup', 'fr': 'Sauvegarde'},
    'النسخ الاحتياطية المحفوظة': {
      'en': 'Saved backups',
      'fr': 'Sauvegardes enregistrées',
    },
    'النظام المحاسبي': {'en': 'Accounting system', 'fr': 'Système comptable'},
    'الهاتف:': {'en': 'Phone:', 'fr': 'Téléphone :'},
    'الوظيفة:': {'en': 'Job:', 'fr': 'Poste :'},
    'باقات': {'en': 'Plans', 'fr': 'Forfaits'},
    'ببيانات النسخة:': {
      'en': 'with the backup data:',
      'fr': 'avec les données de la sauvegarde :',
    },
    'بدء التجهيز': {'en': 'Start setup', 'fr': 'Démarrer la configuration'},
    'بدون حركة': {'en': 'No activity', 'fr': 'Aucune activité'},
    'بلاغ بعطل': {'en': 'Fault report', 'fr': 'Signaler une panne'},
    'بيانات الباقة وحدودها': {
      'en': 'Plan data & limits',
      'fr': 'Données et limites du forfait',
    },
    'بيانات التواصل': {'en': 'Contact information', 'fr': 'Coordonnées'},
    'تأكد من إدخال أرقام صحيحة في حقول الترتيب والحدود.': {
      'en': 'Make sure to enter valid numbers in the order and limits fields.',
      'fr':
          'Assurez-vous de saisir des nombres valides dans les champs d’ordre et de limites.',
    },
    'تأكيد اتمام المهمة': {
      'en': 'Confirm task completion',
      'fr': 'Confirmer l’accomplissement de la tâche',
    },
    'تأكيد الاستعادة': {
      'en': 'Confirm restore',
      'fr': 'Confirmer la restauration',
    },
    'تأكيد الطلب': {'en': 'Confirm order', 'fr': 'Confirmer la commande'},
    'تأكيد حذف القيد': {
      'en': 'Confirm entry deletion',
      'fr': 'Confirmer la suppression de l’écriture',
    },
    'تاريخ الإصدار:': {'en': 'Issue date:', 'fr': 'Date d’émission :'},
    'تاريخ التقرير:': {'en': 'Report date:', 'fr': 'Date du rapport :'},
    'تاريخ الطباعة:': {'en': 'Print date:', 'fr': 'Date d’impression :'},
    'تاريخ القيد': {'en': 'Entry date', 'fr': 'Date de l’écriture'},
    'تبعية': {'en': 'Affiliation', 'fr': 'Rattachement'},
    'تتم معالجة الاشتراك والدفع عبر Google Play. قد يتجدد الاشتراك تلقائيًا وفق شروط الباقة.': {
      'en':
          'Subscription and payment are processed via Google Play. The subscription may auto-renew according to the plan terms.',
      'fr':
          'L’abonnement et le paiement sont traités via Google Play. L’abonnement peut se renouveler automatiquement selon les conditions du forfait.',
    },
    'ترتيب العرض': {'en': 'Display order', 'fr': 'Ordre d’affichage'},
    'ترحيل': {'en': 'Post', 'fr': 'Comptabiliser'},
    'ترحيل الفواتير القديمة': {
      'en': 'Post old invoices',
      'fr': 'Comptabiliser les anciennes factures',
    },
    'تصدير PDF': {'en': 'Export PDF', 'fr': 'Exporter en PDF'},
    'تصدير خارجي': {'en': 'External export', 'fr': 'Export externe'},
    'تعديل اسم الحساب': {
      'en': 'Edit account name',
      'fr': 'Modifier le nom du compte',
    },
    'تعديل الاسم': {'en': 'Edit name', 'fr': 'Modifier le nom'},
    'تعذر التصدير الخارجي (تأكد من صلاحيات التخزين):': {
      'en': 'External export failed (check storage permissions):',
      'fr':
          'Échec de l’export externe (vérifiez les autorisations de stockage) :',
    },
    'تعذر تحميل الإشعارات من الهاتف أو Firestore': {
      'en': 'Could not load notifications from the device or Firestore',
      'fr':
          'Impossible de charger les notifications depuis l’appareil ou Firestore',
    },
    'تعذر تحميل المواقع': {
      'en': 'Could not load locations',
      'fr': 'Impossible de charger les emplacements',
    },
    'تعذر حفظ الإشعارات محلياً': {
      'en': 'Could not save notifications locally',
      'fr': 'Impossible d’enregistrer les notifications localement',
    },
    'تعذر حفظ الباقة:': {
      'en': 'Could not save the plan:',
      'fr': 'Impossible d’enregistrer le forfait :',
    },
    'تعذرت طباعة الفاتورة': {
      'en': 'Could not print the invoice',
      'fr': 'Impossible d’imprimer la facture',
    },
    'تعذرت مشاركة الفاتورة': {
      'en': 'Could not share the invoice',
      'fr': 'Impossible de partager la facture',
    },
    'تعليق جديد': {'en': 'New comment', 'fr': 'Nouveau commentaire'},
    'تـأكيد اتمام المهمة': {
      'en': 'Confirm task completion',
      'fr': 'Confirmer l’accomplissement de la tâche',
    },
    'تقارير المجموعة والفروع': {
      'en': 'Group & branch reports',
      'fr': 'Rapports du groupe et des succursales',
    },
    'تقرير مقارنة الفروع': {
      'en': 'Branch comparison report',
      'fr': 'Rapport comparatif des succursales',
    },
    'تكلفة النشاط': {'en': 'Activity cost', 'fr': 'Coût de l’activité'},
    'تم إرسال الإشعار بنجاح': {
      'en': 'Notification sent successfully',
      'fr': 'Notification envoyée avec succès',
    },
    'تم إضافة': {'en': 'Added', 'fr': 'Ajouté'},
    'تم إضافة مهمة جديدة:': {
      'en': 'A new task has been added:',
      'fr': 'Une nouvelle tâche a été ajoutée :',
    },
    'تم إنشاء الطلب': {'en': 'Order created', 'fr': 'Commande créée'},
    'تم إنشاء النسخة الاحتياطية بنجاح.': {
      'en': 'Backup created successfully.',
      'fr': 'Sauvegarde créée avec succès.',
    },
    'تم إيقاف الحساب.': {
      'en': 'Account has been suspended.',
      'fr': 'Le compte a été suspendu.',
    },
    'تم تأكيد الطلب': {'en': 'Order confirmed', 'fr': 'Commande confirmée'},
    'تم تجهيز الفاتورة وإرسالها للطباعة.': {
      'en': 'The invoice is ready and sent to printing.',
      'fr': 'La facture est prête et envoyée à l’impression.',
    },
    'تم تجهيز ملف PDF للمشاركة.': {
      'en': 'The PDF file is ready for sharing.',
      'fr': 'Le fichier PDF est prêt à être partagé.',
    },
    'تم ترحيل': {'en': 'Posted', 'fr': 'Comptabilisé'},
    'تم تسجيل الوجه ✔': {
      'en': 'Face registered ✔',
      'fr': 'Visage enregistré ✔',
    },
    'تم تسجيل بصمة الوجه بنجاح': {
      'en': 'Face signature registered successfully',
      'fr': 'Empreinte faciale enregistrée avec succès',
    },
    'تم تعديل الاسم بنجاح.': {
      'en': 'Name changed successfully.',
      'fr': 'Nom modifié avec succès.',
    },
    'تم تنشيط الحساب.': {
      'en': 'Account has been activated.',
      'fr': 'Le compte a été activé.',
    },
    'تم حذف الحساب.': {
      'en': 'Account has been deleted.',
      'fr': 'Le compte a été supprimé.',
    },
    'تم حذف الفاتورة بنجاح.': {
      'en': 'Invoice deleted successfully.',
      'fr': 'Facture supprimée avec succès.',
    },
    'تم حذف القيد.': {'en': 'Entry deleted.', 'fr': 'Écriture supprimée.'},
    'تم حذف النسخة.': {'en': 'Backup deleted.', 'fr': 'Sauvegarde supprimée.'},
    'تم حفظ القيد بنجاح.': {
      'en': 'Entry saved successfully.',
      'fr': 'Écriture enregistrée avec succès.',
    },
    'تم ربط «': {'en': 'Linked «', 'fr': 'Lié «'},
    'تم رفع النسخة خارجياً. جارٍ فتح رابط التنزيل...': {
      'en': 'Backup uploaded externally. Opening the download link...',
      'fr': 'Sauvegarde téléversée. Ouverture du lien de téléchargement...',
    },
    'تم فصل «': {'en': 'Unlinked «', 'fr': 'Dissocié «'},
    'تم نسخ {copied} من أصل {total}.': {
      'en': 'Copied {copied} of {total}.',
      'fr': '{copied} sur {total} copiés.',
    },
    'تمت إضافة الحساب بنجاح.': {
      'en': 'Account added successfully.',
      'fr': 'Compte ajouté avec succès.',
    },
    'تمت الاستعادة بنجاح.': {
      'en': 'Restore completed successfully.',
      'fr': 'Restauration réussie.',
    },
    'تمت عملية': {'en': 'Operation completed', 'fr': 'Opération effectuée'},
    'تنبيه مهمة': {'en': 'Task reminder', 'fr': 'Rappel de tâche'},
    'تنبيهات المهام': {'en': 'Task alerts', 'fr': 'Alertes de tâches'},
    'تنبيهات مواعيد بدء المهام': {
      'en': 'Task start-time reminders',
      'fr': 'Rappels de début de tâche',
    },
    'تنشيط': {'en': 'Activate', 'fr': 'Activer'},
    'جاري التجهيز': {'en': 'Preparing', 'fr': 'Préparation'},
    'جارٍ الحفظ...': {'en': 'Saving...', 'fr': 'Enregistrement...'},
    'جارٍ النسخ... ({done} من {total})': {
      'en': 'Copying... ({done} of {total})',
      'fr': 'Copie en cours... ({done} sur {total})',
    },
    'جارٍ تنفيذ العملية...': {
      'en': 'Processing...',
      'fr': 'Traitement en cours...',
    },
    'جارٍ فحص وترحيل الفواتير...': {
      'en': 'Scanning and posting invoices...',
      'fr': 'Analyse et comptabilisation des factures...',
    },
    'جدّد الاشتراك الآن': {
      'en': 'Renew subscription now',
      'fr': 'Renouveler l’abonnement maintenant',
    },
    'جرّب البحث باسم أو رقم أصل آخر': {
      'en': 'Try searching by another asset name or number',
      'fr': 'Essayez de rechercher par un autre nom ou numéro d’actif',
    },
    'حدث خطأ أثناء إنشاء النسخة:': {
      'en': 'An error occurred while creating the backup:',
      'fr': 'Une erreur est survenue lors de la création de la sauvegarde :',
    },
    'حدث خطأ أثناء الإعداد:': {
      'en': 'An error occurred during setup:',
      'fr': 'Une erreur est survenue lors de la configuration :',
    },
    'حدث خطأ أثناء الاستعادة:': {
      'en': 'An error occurred while restoring:',
      'fr': 'Une erreur est survenue lors de la restauration :',
    },
    'حدث خطأ أثناء الترحيل:': {
      'en': 'An error occurred while posting:',
      'fr': 'Une erreur est survenue lors de la comptabilisation :',
    },
    'حدث خطأ أثناء الحفظ': {
      'en': 'An error occurred while saving',
      'fr': 'Une erreur est survenue lors de l’enregistrement',
    },
    'حدث خطأ أثناء تحميل الباقات.\n': {
      'en': 'An error occurred while loading plans.\n',
      'fr': 'Une erreur est survenue lors du chargement des forfaits.\n',
    },
    'حدث خطأ أثناء حفظ المهمة': {
      'en': 'An error occurred while saving the task',
      'fr': 'Une erreur est survenue lors de l’enregistrement de la tâche',
    },
    'حدث خطأ في تحميل البيانات': {
      'en': 'An error occurred while loading data',
      'fr': 'Une erreur est survenue lors du chargement des données',
    },
    'حدث خطأ في تحميل القيود': {
      'en': 'An error occurred while loading entries',
      'fr': 'Une erreur est survenue lors du chargement des écritures',
    },
    'حدث خطأ في تحميل الميزانية العمومية': {
      'en': 'An error occurred while loading the balance sheet',
      'fr': 'Une erreur est survenue lors du chargement du bilan',
    },
    'حدث خطأ في تحميل النسخ الاحتياطية': {
      'en': 'An error occurred while loading backups',
      'fr': 'Une erreur est survenue lors du chargement des sauvegardes',
    },
    'حدث خطأ في تحميل بيانات الفروع': {
      'en': 'An error occurred while loading branch data',
      'fr':
          'Une erreur est survenue lors du chargement des données des succursales',
    },
    'حدث خطأ في تحميل بيانات النظام المحاسبي': {
      'en': 'An error occurred while loading accounting system data',
      'fr':
          'Une erreur est survenue lors du chargement des données du système comptable',
    },
    'حدث خطأ في تحميل دليل الحسابات': {
      'en': 'An error occurred while loading the chart of accounts',
      'fr': 'Une erreur est survenue lors du chargement du plan comptable',
    },
    'حدث خطأ في تحميل قائمة الدخل': {
      'en': 'An error occurred while loading the income statement',
      'fr': 'Une erreur est survenue lors du chargement du compte de résultat',
    },
    'حدث خطأ في تحميل مقارنة الفروع': {
      'en': 'An error occurred while loading the branch comparison',
      'fr':
          'Une erreur est survenue lors du chargement de la comparaison des succursales',
    },
    'حدث خطأ:': {'en': 'An error occurred:', 'fr': 'Une erreur est survenue :'},
    'حذف السطر': {'en': 'Delete line', 'fr': 'Supprimer la ligne'},
    'حذف القيد': {'en': 'Delete entry', 'fr': 'Supprimer l’écriture'},
    'حذف النسخة الاحتياطية': {
      'en': 'Delete backup',
      'fr': 'Supprimer la sauvegarde',
    },
    'حركة أي حساب بالتفصيل': {
      'en': 'Detailed activity of any account',
      'fr': 'Activité détaillée de chaque compte',
    },
    'حركة حساب:': {'en': 'Account activity:', 'fr': 'Mouvement du compte :'},
    'حساب جديد': {'en': 'New account', 'fr': 'Nouveau compte'},
    'حساب رئيسي (مجموعة فرعية)': {
      'en': 'Main account (sub-group)',
      'fr': 'Compte principal (sous-groupe)',
    },
    'حساب في الدليل': {
      'en': 'account in the chart',
      'fr': 'compte dans le plan',
    },
    'حساب نظامي تستخدمه القيود التلقائية': {
      'en': 'A system account used by automatic entries',
      'fr': 'Un compte système utilisé par les écritures automatiques',
    },
    'حسنـــــأً': {'en': 'OK', 'fr': 'D’accord'},
    'حفظ الصنف': {'en': 'Save item', 'fr': 'Enregistrer l’article'},
    'حفظ القيد': {'en': 'Save entry', 'fr': 'Enregistrer l’écriture'},
    'حقوق الملكية': {'en': 'Equity', 'fr': 'Capitaux propres'},
    'حقوق ملكية': {'en': 'Owner’s equity', 'fr': 'Capitaux du propriétaire'},
    'حماية بياناتك المحاسبية': {
      'en': 'Protect your accounting data',
      'fr': 'Protégez vos données comptables',
    },
    'خصوم': {'en': 'Liabilities', 'fr': 'Passifs'},
    'خطأ:': {'en': 'Error:', 'fr': 'Erreur :'},
    'خطوة واحدة ويجهز النظام: هننشأ دليل حسابات احترافي جاهز، وقيود فواتير البيع والشراء هتتسجل تلقائياً من دلوقتي.': {
      'en':
          'One step and the system is ready: we will create a professional chart of accounts, and sales & purchase invoices will be recorded automatically from now on.',
      'fr':
          'Une étape et le système est prêt : nous créerons un plan comptable professionnel, et les factures de vente et d’achat seront enregistrées automatiquement désormais.',
    },
    'دائن': {'en': 'Credit', 'fr': 'Crédit'},
    'دائن:': {'en': 'Credit:', 'fr': 'Crédit :'},
    'دفتر الأستاذ': {'en': 'General ledger', 'fr': 'Grand livre'},
    'دفتر الأستاذ —': {'en': 'General ledger —', 'fr': 'Grand livre —'},
    'دليل الحسابات': {'en': 'Chart of accounts', 'fr': 'Plan comptable'},
    'رابط التنزيل': {'en': 'Download link', 'fr': 'Lien de téléchargement'},
    'ربط الفروع الآن': {
      'en': 'Link branches now',
      'fr': 'Lier les succursales maintenant',
    },
    'ربط كفرع': {'en': 'Link as branch', 'fr': 'Lier en tant que succursale'},
    'ربط مجموعة كفرع لهذه المجموعة': {
      'en': 'Link a group as a branch of this group',
      'fr': 'Lier un groupe en tant que succursale de ce groupe',
    },
    'ربط هذه المجموعة كفرع لمجموعة أكبر': {
      'en': 'Link this group as a branch of a larger group',
      'fr': 'Lier ce groupe en tant que succursale d’un groupe plus grand',
    },
    'رسوم الشحن:': {'en': 'Shipping fees:', 'fr': 'Frais de livraison :'},
    'رصيد ما قبل الفترة': {
      'en': 'Pre-period balance',
      'fr': 'Solde antérieur à la période',
    },
    'رقم الأصل مستخدم بالفعل في الفرع الهدف': {
      'en': 'Asset number already used in the target branch',
      'fr': 'Numéro d’actif déjà utilisé dans la succursale cible',
    },
    'سطر': {'en': 'Line', 'fr': 'Ligne'},
    'سيتم إنشاء قيود تلقائية لكل فواتير البيع والشراء والمرتجعات ': {
      'en':
          'Automatic entries will be created for all sales, purchase and return invoices ',
      'fr':
          'Des écritures automatiques seront créées pour toutes les factures de vente, d’achat et de retour ',
    },
    'سيتم استبدال كل البيانات المحاسبية الحالية (دليل الحسابات والقيود) ': {
      'en':
          'All current accounting data (chart of accounts and entries) will be replaced ',
      'fr':
          'Toutes les données comptables actuelles (plan comptable et écritures) seront remplacées ',
    },
    'سيتم حذف القيد وكل تأثيره على التقارير. هل أنت متأكد؟': {
      'en':
          'The entry and all its impact on reports will be deleted. Are you sure?',
      'fr':
          'L’écriture et son impact sur les rapports seront supprimés. Êtes-vous sûr ?',
    },
    'سيتم نسخ {label} إلى فرع {branch}.': {
      'en': '{label} will be copied to branch {branch}.',
      'fr': '{label} sera copié vers la succursale {branch}.',
    },
    'سيصبح فرعاً مستقلاً بذاته ولن يظهر في القوائم الموحدة لمجموعته الحالية.': {
      'en':
          'It will become an independent branch and will no longer appear in the consolidated statements of its current group.',
      'fr':
          'Elle deviendra une succursale indépendante et n’apparaîtra plus dans les états consolidés de son groupe actuel.',
    },
    'شهر:': {'en': 'Month:', 'fr': 'Mois :'},
    'صافي الربح (الخسارة)': {
      'en': 'Net profit (loss)',
      'fr': 'Bénéfice net (perte)',
    },
    'صفحة': {'en': 'Page', 'fr': 'Page'},
    'صنف جديد': {'en': 'New item', 'fr': 'Nouvel article'},
    'صنف مخزني': {'en': 'Inventory item', 'fr': 'Article en stock'},
    'صيانة': {'en': 'Maintenance', 'fr': 'Maintenance'},
    'طلب #': {'en': 'Order #', 'fr': 'Commande n°'},
    'عرض موحد:': {'en': 'Consolidated view:', 'fr': 'Vue consolidée :'},
    'علامة مميزة': {'en': 'Distinctive mark', 'fr': 'Marque distinctive'},
    'عنوان الشحن': {'en': 'Shipping address', 'fr': 'Adresse de livraison'},
    'غير متوازن': {'en': 'Unbalanced', 'fr': 'Non équilibré'},
    'غير متوازنة — الفرق:': {
      'en': 'Unbalanced — difference:',
      'fr': 'Non équilibrée — écart :',
    },
    'غير مفعّل': {'en': 'Inactive', 'fr': 'Inactif'},
    'فرع تابع لـ:': {'en': 'Branch of:', 'fr': 'Succursale de :'},
    'فرق في التوازن:': {
      'en': 'Balance difference:',
      'fr': 'Écart d’équilibre :',
    },
    'فشل حذف الفاتورة': {
      'en': 'Failed to delete the invoice',
      'fr': 'Échec de la suppression de la facture',
    },
    'فصل': {'en': 'Unlink', 'fr': 'Dissocier'},
    'فصل عن المجموعة الرئيسية': {
      'en': 'Unlink from the main group',
      'fr': 'Dissocier du groupe principal',
    },
    'فصل هذا الفرع عن مجموعته الرئيسية': {
      'en': 'Unlink this branch from its main group',
      'fr': 'Dissocier cette succursale de son groupe principal',
    },
    'قائمة الدخل': {'en': 'Income statement', 'fr': 'Compte de résultat'},
    'قائمة الدخل (الأرباح والخسائر)': {
      'en': 'Income statement (profit & loss)',
      'fr': 'Compte de résultat (profits et pertes)',
    },
    'قسط': {'en': 'Installment', 'fr': 'Versement'},
    'قسط 1': {'en': 'Installment 1', 'fr': 'Versement 1'},
    'قيد #': {'en': 'Entry #', 'fr': 'Écriture n°'},
    'قيد الأرصدة الافتتاحية': {
      'en': 'Opening balances entry',
      'fr': 'Écriture des soldes d’ouverture',
    },
    'قيد جديد': {'en': 'New entry', 'fr': 'Nouvelle écriture'},
    'قيد يومية جديد': {
      'en': 'New journal entry',
      'fr': 'Nouvelle écriture de journal',
    },
    'قيود اليومية': {'en': 'Journal entries', 'fr': 'Écritures de journal'},
    'قيود يدوية وتلقائية من الفواتير': {
      'en': 'Manual and automatic entries from invoices',
      'fr': 'Écritures manuelles et automatiques issues des factures',
    },
    'كل الفترات': {'en': 'All periods', 'fr': 'Toutes les périodes'},
    'كود الصنف': {'en': 'Item code', 'fr': 'Code article'},
    'لا تمتلك أي فرع آخر يمكن النسخ إليه.\nأنشئ فرعاً جديداً من الصفحة الرئيسية أولاً ثم عد لعملية النسخ.': {
      'en':
          'You have no other branch to copy to.\nCreate a new branch from the home page first, then come back.',
      'fr':
          'Vous n’avez aucune autre succursale vers laquelle copier.\nCréez d’abord une nouvelle succursale depuis la page d’accueil, puis revenez.',
    },
    'لا توجد أرصدة لعرضها حتى التاريخ المحدد': {
      'en': 'No balances to show up to the selected date',
      'fr': 'Aucun solde à afficher jusqu’à la date sélectionnée',
    },
    'لا توجد باقات بعد.\nأضف باقة جديدة أو هيّئ الباقات الافتراضية.': {
      'en': 'No plans yet.\nAdd a new plan or set up the default plans.',
      'fr':
          'Aucun forfait pour le moment.\nAjoutez un forfait ou configurez les forfaits par défaut.',
    },
    'لا توجد بيانات للتصدير.': {
      'en': 'No data to export.',
      'fr': 'Aucune donnée à exporter.',
    },
    'لا توجد تغييرات': {'en': 'No changes', 'fr': 'Aucune modification'},
    'لا توجد حركة إيرادات أو مصروفات في الفترة المحددة': {
      'en': 'No revenue or expense activity in the selected period',
      'fr':
          'Aucune activité de revenus ou de dépenses sur la période sélectionnée',
    },
    'لا توجد حركة على هذا الحساب': {
      'en': 'No activity on this account',
      'fr': 'Aucune activité sur ce compte',
    },
    'لا توجد حركة محاسبية في الفترة المحددة': {
      'en': 'No accounting activity in the selected period',
      'fr': 'Aucune activité comptable sur la période sélectionnée',
    },
    'لا توجد عناصر': {'en': 'No items', 'fr': 'Aucun élément'},
    'لا توجد فواتير قديمة بحاجة إلى ترحيل.': {
      'en': 'There are no old invoices that need posting.',
      'fr': 'Aucune ancienne facture à comptabiliser.',
    },
    'لا توجد قيود بعد': {
      'en': 'No entries yet',
      'fr': 'Aucune écriture pour le moment',
    },
    'لا توجد مجموعات أخرى تديرها لربط هذه المجموعة كفرع لها.': {
      'en': 'You manage no other groups to link this group to as a branch.',
      'fr':
          'Vous ne gérez aucun autre groupe auquel lier ce groupe en tant que succursale.',
    },
    'لا توجد مجموعات أخرى مستقلة تديرها — أنشئ مجموعة جديدة (فرعاً) ثم اربطها من هنا.': {
      'en':
          'You manage no other independent groups — create a new group (branch) then link it from here.',
      'fr':
          'Vous ne gérez aucun autre groupe indépendant — créez un nouveau groupe (succursale) puis liez-le ici.',
    },
    'لا توجد مواقع مسجلة': {
      'en': 'No locations registered',
      'fr': 'Aucun emplacement enregistré',
    },
    'لا توجد نسخ احتياطية بعد': {
      'en': 'No backups yet',
      'fr': 'Aucune sauvegarde pour le moment',
    },
    'لا يمكنك إنشاء مجموعات جديدة. يرجى الترقية للاستمتاع بخدمات إضافية.': {
      'en':
          'You cannot create new groups. Please upgrade to enjoy additional services.',
      'fr':
          'Vous ne pouvez pas créer de nouveaux groupes. Veuillez passer à une offre supérieure.',
    },
    'لا يوجد دليل حسابات بعد': {
      'en': 'No chart of accounts yet',
      'fr': 'Aucun plan comptable pour le moment',
    },
    'لقد وصلت إلى الحد الأقصى لعدد الأصول المسموح بها.': {
      'en': 'You have reached the maximum number of allowed assets.',
      'fr': 'Vous avez atteint le nombre maximum d’actifs autorisés.',
    },
    'لقد وصلت إلى الحد الأقصى لعدد الأعضاء في الفريق.': {
      'en': 'You have reached the maximum number of team members.',
      'fr': 'Vous avez atteint le nombre maximum de membres dans l’équipe.',
    },
    'لم تدخل أرصدة بعد': {
      'en': 'No balances entered yet',
      'fr': 'Aucun solde saisi pour le moment',
    },
    'لم يتم العثور على بيانات المساحة': {
      'en': 'Workspace data not found',
      'fr': 'Données de l’espace de travail introuvables',
    },
    'متجر المنتجات ': {'en': 'Products store ', 'fr': 'Boutique de produits '},
    'متوازن': {'en': 'Balanced', 'fr': 'Équilibré'},
    'متوازنة': {'en': 'Balanced', 'fr': 'Équilibrée'},
    'مثال: "الأصول المتداولة" — أما الحساب العادي فيُقيّد عليه العمليات': {
      'en':
          'Example: "Current assets" — regular accounts are used for posting operations',
      'fr':
          'Exemple : « Actifs circulants » — les comptes ordinaires servent à comptabiliser les opérations',
    },
    'مثال: سداد إيجار شهر يناير': {
      'en': 'Example: January rent payment',
      'fr': 'Exemple : paiement du loyer de janvier',
    },
    'مجمل الربح': {'en': 'Gross profit', 'fr': 'Bénéfice brut'},
    'مجموع الدفعات أقل من الإجمالي': {
      'en': 'Total payments are less than the total',
      'fr': 'Le total des paiements est inférieur au montant total',
    },
    'مجموعة بدون اسم': {'en': 'Unnamed group', 'fr': 'Groupe sans nom'},
    'مجموعة رئيسية —': {'en': 'Main group —', 'fr': 'Groupe principal —'},
    'مدين': {'en': 'Debit', 'fr': 'Débit'},
    'مدين:': {'en': 'Debit:', 'fr': 'Débit :'},
    'مساهمة كل فرع في الإيرادات': {
      'en': 'Each branch’s contribution to revenue',
      'fr': 'Contribution de chaque succursale aux revenus',
    },
    'مسح QR وإرسال طلب الانضمام': {
      'en': 'Scan QR and send join request',
      'fr': 'Scanner le QR et envoyer une demande d’adhésion',
    },
    'مسح الفترة': {'en': 'Clear period', 'fr': 'Effacer la période'},
    'مسح الفلترة': {'en': 'Clear filter', 'fr': 'Effacer le filtre'},
    'مصدّرة خارجياً': {
      'en': 'Exported externally',
      'fr': 'Exportée externement',
    },
    'مصروفات': {'en': 'Expenses', 'fr': 'Dépenses'},
    'معرف الباقة': {'en': 'Plan ID', 'fr': 'ID du forfait'},
    'معرّف الباقة لا يجوز أن يحتوي على /.': {
      'en': 'The plan ID must not contain /.',
      'fr': 'L’ID du forfait ne doit pas contenir /.',
    },
    'معرّف المنتج السنوي': {
      'en': 'Yearly product ID',
      'fr': 'ID du produit annuel',
    },
    'معرّف المنتج الشهري': {
      'en': 'Monthly product ID',
      'fr': 'ID du produit mensuel',
    },
    'معرّفات المنتجات': {'en': 'Product IDs', 'fr': 'IDs des produits'},
    'مقارنة الفروع متاحة من شاشة الحسابات في المجموعة الرئيسية.': {
      'en':
          'Branch comparison is available from the accounts screen in the main group.',
      'fr':
          'La comparaison des succursales est disponible depuis l’écran des comptes du groupe principal.',
    },
    'ملخص مالي من الفواتير والتدفق النقدي': {
      'en': 'Financial summary from invoices and cash flow',
      'fr': 'Résumé financier des factures et du flux de trésorerie',
    },
    'من تاريخ': {'en': 'From date', 'fr': 'Du'},
    'من:': {'en': 'From:', 'fr': 'Du :'},
    'منتجات المتجر:': {
      'en': 'Store products:',
      'fr': 'Produits de la boutique :',
    },
    'مهمة جديدة': {'en': 'New task', 'fr': 'Nouvelle tâche'},
    'موحد': {'en': 'Consolidated', 'fr': 'Consolidé'},
    'ميزان المراجعة': {'en': 'Trial balance', 'fr': 'Balance générale'},
    'نسخ واستعادة وتصدير البيانات': {
      'en': 'Backup, restore and export data',
      'fr': 'Sauvegarder, restaurer et exporter les données',
    },
    'نسخة احتياطية': {'en': 'Backup', 'fr': 'Sauvegarde'},
    'نوع الحساب': {'en': 'Account type', 'fr': 'Type de compte'},
    'هامش صافي الربح:': {
      'en': 'Net profit margin:',
      'fr': 'Marge de bénéfice net :',
    },
    'هذا فرع تابع لمجموعة «': {
      'en': 'This is a branch of the group «',
      'fr': 'Ceci est une succursale du groupe «',
    },
    'هذه المجموعة رئيسية ولها فروع تابعة، لذلك لا يمكن ربطها كفرع لمجموعة أخرى. الهيكل مستويان: مجموعة رئيسية وفروع مباشرة.': {
      'en':
          'This group is a main group with branches, so it cannot be linked as a branch of another group. The structure is two levels: a main group and direct branches.',
      'fr':
          'Ce groupe est un groupe principal avec des succursales ; il ne peut donc pas être lié comme succursale d’un autre groupe. La structure est à deux niveaux : un groupe principal et des succursales directes.',
    },
    'هل أنت متأكد من حذف حساب "': {
      'en': 'Are you sure you want to delete account "',
      'fr': 'Êtes-vous sûr de vouloir supprimer le compte «',
    },
    'هل أنت متأكد من حذف هذه النسخة نهائياً؟': {
      'en': 'Are you sure you want to permanently delete this backup?',
      'fr':
          'Êtes-vous sûr de vouloir supprimer définitivement cette sauvegarde ?',
    },
    'هل أنت متأكد من رغبتك في مغادرة المجموعة؟': {
      'en': 'Are you sure you want to leave the group?',
      'fr': 'Êtes-vous sûr de vouloir quitter le groupe ?',
    },
    'هيتنشأ معاك:': {
      'en': 'Will be created for you:',
      'fr': 'Sera créé pour vous :',
    },
    'يرجى الاشتراك مرة أخرى للاستمرار في استخدام التطبيق': {
      'en': 'Please subscribe again to continue using the app',
      'fr': 'Veuillez vous réabonner pour continuer à utiliser l’application',
    },
    'يوم': {'en': 'day', 'fr': 'jour'},
    '— الفترة:': {'en': '— Period:', 'fr': '— Période :'},
    '👤 الأدمن:': {'en': '👤 Admin:', 'fr': '👤 Admin :'},
    '📞 الهاتف:': {'en': '📞 Phone:', 'fr': '📞 Téléphone :'},
    '🔔 اختبار تنبيه Servexia': {
      'en': '🔔 Servexia notification test',
      'fr': '🔔 Test de notification Servexia',
    },
    'الأصول المتداولة': {'en': 'Current assets', 'fr': 'Actifs circulants'},
    'النقدية بالصندوق': {'en': 'Cash on hand', 'fr': 'Caisse'},
    'النقدية بالبنك': {'en': 'Cash at bank', 'fr': 'Banque'},
    'العملاء (المدينون)': {
      'en': 'Customers (receivables)',
      'fr': 'Clients (débiteurs)',
    },
    'ضريبة المشتريات': {'en': 'Purchase tax', 'fr': 'TVA sur achats'},
    'الأصول الثابتة': {'en': 'Fixed assets', 'fr': 'Immobilisations'},
    'أثاث ومفروشات': {
      'en': 'Furniture & fixtures',
      'fr': 'Mobilier et ameublement',
    },
    'أجهزة ومعدات': {'en': 'Equipment', 'fr': 'Équipements'},
    'سيارات ووسائل نقل': {
      'en': 'Vehicles & transport',
      'fr': 'Véhicules et transport',
    },
    'الخصوم المتداولة': {
      'en': 'Current liabilities',
      'fr': 'Passifs circulants',
    },
    'الموردون (الدائنون)': {
      'en': 'Suppliers (payables)',
      'fr': 'Fournisseurs (créanciers)',
    },
    'ضريبة المبيعات': {'en': 'Sales tax', 'fr': 'TVA sur ventes'},
    'مصروفات مستحقة': {'en': 'Accrued expenses', 'fr': 'Charges à payer'},
    'خصوم طويلة الأجل': {
      'en': 'Long-term liabilities',
      'fr': 'Passifs à long terme',
    },
    'قروض طويلة الأجل': {
      'en': 'Long-term loans',
      'fr': 'Emprunts à long terme',
    },
    'رأس المال': {'en': 'Capital', 'fr': 'Capital'},
    'الأرباح المحتجزة': {'en': 'Retained earnings', 'fr': 'Résultats reportés'},
    'إيرادات النشاط': {
      'en': 'Operating revenue',
      'fr': 'Revenus d\'exploitation',
    },
    'إيرادات المبيعات': {'en': 'Sales revenue', 'fr': 'Revenus des ventes'},
    'إيرادات تمويلية (زيادة التقسيط)': {
      'en': 'Finance revenue (installment markup)',
      'fr': 'Revenus financiers (majoration des versements)',
    },
    'إيرادات أخرى': {'en': 'Other revenue', 'fr': 'Autres revenus'},
    'المصروفات والتكاليف': {
      'en': 'Expenses & costs',
      'fr': 'Charges et dépenses',
    },
    'تكلفة المبيعات': {'en': 'Cost of sales', 'fr': 'Coût des ventes'},
    'المصروفات العمومية والإدارية': {
      'en': 'General & administrative expenses',
      'fr': 'Frais généraux et administratifs',
    },
    'مصروفات إيجار': {'en': 'Rent expense', 'fr': 'Loyer'},
    'رواتب وأجور': {'en': 'Salaries & wages', 'fr': 'Salaires et traitements'},
    'كهرباء ومياه واتصالات': {
      'en': 'Utilities (electricity, water, telecom)',
      'fr': 'Électricité, eau et télécommunications',
    },
    'مصروفات صيانة': {
      'en': 'Maintenance expense',
      'fr': 'Frais de maintenance',
    },
    'مصروفات فوائد وتمويل': {
      'en': 'Interest & finance expense',
      'fr': 'Frais financiers',
    },
    'مصروفات عمومية وإدارية أخرى': {
      'en': 'Other general & admin expenses',
      'fr': 'Autres frais généraux et administratifs',
    },
    'حساب': {'en': 'Account', 'fr': 'Compte'},
    'قيد يومية': {'en': 'Journal entry', 'fr': 'Écriture de journal'},
    'قيد تلقائي': {'en': 'Automatic entry', 'fr': 'Écriture automatique'},
    'مرتجع بيع': {'en': 'Sales return', 'fr': 'Retour de vente'},
    'مرتجع شراء': {'en': 'Purchase return', 'fr': 'Retour d\'achat'},
    'قيد افتتاحي': {'en': 'Opening entry', 'fr': 'Écriture d’ouverture'},
    'آخر إصلاح: أُنشئ {n} قيداً.': {
      'en': 'Last repair: {n} entries created.',
      'fr': 'Dernière réparation : {n} écritures créées.',
    },
    'أبريل': {'en': 'April', 'fr': 'Avril'},
    'أدخل الرصيد الفعلي المعدود': {
      'en': 'Enter the actual counted balance',
      'fr': 'Saisir le solde réel compté',
    },
    'أدخل رقم الشيك': {
      'en': 'Enter check number',
      'fr': 'Saisir le numéro du chèque',
    },
    'أدخل مبلغاً أكبر من صفر': {
      'en': 'Enter an amount greater than zero',
      'fr': 'Saisir un montant supérieur à zéro',
    },
    'أسبوعي': {'en': 'Weekly', 'fr': 'Hebdomadaire'},
    'أضف الإيجار الشهري أو الرواتب لتُرحَّل تلقائياً': {
      'en': 'Add monthly rent or salaries to post automatically',
      'fr':
          'Ajoutez le loyer mensuel ou les salaires pour une comptabilisation automatique',
    },
    'أغسطس': {'en': 'August', 'fr': 'Août'},
    'أقساط العملاء والموردين': {
      'en': 'Customer & Supplier Installments',
      'fr': 'Échéances clients et fournisseurs',
    },
    'أكتوبر': {'en': 'October', 'fr': 'Octobre'},
    'أول تنفيذ': {'en': 'First run', 'fr': 'Première exécution'},
    'إجمالي الفاتورة': {'en': 'Invoice total', 'fr': 'Total de la facture'},
    'إجمالي المستحق على العملاء': {
      'en': 'Total due from customers',
      'fr': 'Total à encaisser des clients',
    },
    'إجمالي المستحق للموردين': {
      'en': 'Total due to suppliers',
      'fr': 'Total dû aux fournisseurs',
    },
    'إدارة الشيكات': {'en': 'Checks Management', 'fr': 'Gestion des chèques'},
    'إعادة الفحص': {'en': 'Rescan', 'fr': 'Revérifier'},
    'إعادة معالجة القيود المفقودة': {
      'en': 'Reprocess Missing Entries',
      'fr': 'Retraiter les écritures manquantes',
    },
    'إقفال الآن': {'en': 'Close Now', 'fr': 'Clôturer maintenant'},
    'إقفال الفترات': {'en': 'Period Closing', 'fr': 'Clôture des périodes'},
    'إقفال الفترات المالية': {
      'en': 'Fiscal Period Closing',
      'fr': 'Clôture des périodes comptables',
    },
    'إقفال الفترة وترحيل الأرباح': {
      'en': 'Close Period & Carry Profit',
      'fr': 'Clôturer et reporter le résultat',
    },
    'إقفال حتى تاريخ': {'en': 'Close up to date', 'fr': 'Clôturer jusqu’au'},
    'إقفال سنوي/شهري وترحيل الأرباح وقفل التواريخ': {
      'en': 'Monthly/yearly closing, profit carry-forward and date lock',
      'fr':
          'Clôture mensuelle/annuelle, report du résultat et verrouillage des dates',
    },
    'إلغاء شيك رقم': {
      'en': 'Cancel check no.',
      'fr': 'Annulation du chèque n°',
    },
    'إلغاء شيك صادر رقم': {
      'en': 'Cancel issued check no.',
      'fr': 'Annulation du chèque émis n°',
    },
    'إلى حساب': {'en': 'To account', 'fr': 'Vers le compte'},
    'إنشاء القيد': {'en': 'Create Entry', 'fr': 'Créer l’écriture'},
    'إنشاء قيد التسوية': {
      'en': 'Create Reconciliation Entry',
      'fr': 'Créer l’écriture de régularisation',
    },
    'إيداع بالبنك': {'en': 'Deposit at bank', 'fr': 'Déposé en banque'},
    'اختر الحساب الدائن': {
      'en': 'Select credit account',
      'fr': 'Choisir le compte crédité',
    },
    'اختر الحساب المحوَّل إليه': {
      'en': 'Select the transfer destination account',
      'fr': 'Choisir le compte de destination du virement',
    },
    'اختر الحساب المدين': {
      'en': 'Select debit account',
      'fr': 'Choisir le compte débité',
    },
    'اختر الحساب المراد تسويته': {
      'en': 'Select the account to reconcile',
      'fr': 'Choisir le compte à rapprocher',
    },
    'اختر الحساب المقابل': {
      'en': 'Select the counter account',
      'fr': 'Choisir le compte de contrepartie',
    },
    'اختر الطرف': {'en': 'Select party', 'fr': 'Choisir le tiers'},
    'اختر الطرف (عميل/مورد)': {
      'en': 'Select the party (customer/supplier)',
      'fr': 'Choisir le tiers (client/fournisseur)',
    },
    'اختر العميل': {'en': 'Select customer', 'fr': 'Choisir le client'},
    'اختر المورد': {'en': 'Select supplier', 'fr': 'Choisir le fournisseur'},
    'اختر حساباً': {'en': 'Select an account', 'fr': 'Choisir un compte'},
    'اختر حسابين مختلفين للتحويل (من/إلى).': {
      'en': 'Select two different accounts for the transfer (from/to).',
      'fr': 'Choisissez deux comptes différents pour le virement (de/vers).',
    },
    'ارتداد': {'en': 'Bounce', 'fr': 'Rejet'},
    'ارتداد شيك رقم': {'en': 'Bounce check no.', 'fr': 'Rejet du chèque n°'},
    'ارتداد شيك صادر رقم': {
      'en': 'Bounce of issued check no.',
      'fr': 'Rejet du chèque émis n°',
    },
    'استحقاق': {'en': 'Due date', 'fr': 'Échéance'},
    'اسم الفترة': {'en': 'Period name', 'fr': 'Nom de la période'},
    'اضغط "سند جديد" لإنشاء أول سند': {
      'en': 'Tap “New Voucher” to create the first one',
      'fr': 'Appuyez sur « Nouveau bon » pour créer le premier',
    },
    'اكتشاف الفواتير غير المرحّلة وإعادة معالجتها': {
      'en': 'Detect unposted invoices and reprocess them',
      'fr': 'Détecter les factures non comptabilisées et les retraiter',
    },
    'الاسم (مثال: إيجار المحل الشهري)': {
      'en': 'Name (e.g. monthly shop rent)',
      'fr': 'Nom (ex. loyer mensuel du magasin)',
    },
    'البنك المسحوب عليه (اختياري)': {
      'en': 'Drawee bank (optional)',
      'fr': 'Banque tirée (facultatif)',
    },
    'التنفيذ القادم': {'en': 'Next run', 'fr': 'Prochaine exécution'},
    'الحركة المالية': {
      'en': 'Financial Activity',
      'fr': 'Mouvements financiers',
    },
    'الحساب الدائن (صندوق/بنك/خصوم)': {
      'en': 'Credit account (cash/bank/liability)',
      'fr': 'Compte crédité (caisse/banque/passif)',
    },
    'الحساب المدين (مصروف/أصل)': {
      'en': 'Debit account (expense/asset)',
      'fr': 'Compte débité (charge/actif)',
    },
    'الحساب المقابل': {'en': 'Counter account', 'fr': 'Compte de contrepartie'},
    'الدائن': {'en': 'Credit', 'fr': 'Crédit'},
    'الرصيد الدفتري': {'en': 'Book balance', 'fr': 'Solde comptable'},
    'الرصيد الدفتري (من القيود)': {
      'en': 'Book balance (from entries)',
      'fr': 'Solde comptable (d’après les écritures)',
    },
    'الرصيد الفعلي': {'en': 'Actual balance', 'fr': 'Solde réel'},
    'الرصيد الفعلي (الجرد/كشف البنك)': {
      'en': 'Actual balance (count/bank statement)',
      'fr': 'Solde réel (inventaire/relevé bancaire)',
    },
    'الشيك غير موجود.': {'en': 'Check not found.', 'fr': 'Chèque introuvable.'},
    'الفاتورة غير موجودة.': {
      'en': 'Invoice not found.',
      'fr': 'Facture introuvable.',
    },
    'الفترات مقفلة حتى': {
      'en': 'Periods are closed until',
      'fr': 'Périodes clôturées jusqu’au',
    },
    'الفترة المالية مقفلة حتى': {
      'en': 'The fiscal period is closed until',
      'fr': 'La période comptable est clôturée jusqu’au',
    },
    'القيد: مدين الموردون — دائن شيكات مستحقة الدفع': {
      'en': 'Entry: Debit suppliers — Credit checks payable',
      'fr': 'Écriture : Débit fournisseurs — Crédit chèques à payer',
    },
    'القيد: مدين شيكات تحت التحصيل — دائن العملاء': {
      'en': 'Entry: Debit checks receivable — Credit customers',
      'fr': 'Écriture : Débit chèques à encaisser — Crédit clients',
    },
    'المتكررة': {'en': 'Recurring', 'fr': 'Récurrentes'},
    'المدين': {'en': 'Debit', 'fr': 'Débit'},
    'المصروفات والإيرادات المتكررة': {
      'en': 'Recurring Expenses & Revenues',
      'fr': 'Charges et produits récurrents',
    },
    'المورد': {'en': 'Supplier', 'fr': 'Fournisseur'},
    'باليد': {'en': 'In hand', 'fr': 'En main'},
    'تأكيد إقفال الفترة': {
      'en': 'Confirm Period Closing',
      'fr': 'Confirmer la clôture',
    },
    'تأكيد قيد التسوية': {
      'en': 'Confirm Reconciliation Entry',
      'fr': 'Confirmer l’écriture de régularisation',
    },
    'تأكيد وترحيل القيد': {
      'en': 'Confirm & Post Entry',
      'fr': 'Confirmer et comptabiliser',
    },
    'تاريخ الإقفال يجب أن يكون بعد آخر إقفال.': {
      'en': 'Closing date must be after the last closing.',
      'fr': 'La date de clôture doit être postérieure à la dernière clôture.',
    },
    'تاريخ الاستحقاق': {'en': 'Due date', 'fr': 'Date d’échéance'},
    'تحصيل': {'en': 'Collect', 'fr': 'Encaisser'},
    'تحصيل دفعة من عميل': {
      'en': 'Collect customer installment',
      'fr': 'Encaisser une échéance client',
    },
    'تحصيل شيك رقم': {
      'en': 'Collect check no.',
      'fr': 'Encaissement du chèque n°',
    },
    'تحصيل وسداد الدفعات مع قيودها تلقائياً': {
      'en': 'Collect and pay installments with automatic entries',
      'fr': 'Encaisser et régler les échéances avec écritures automatiques',
    },
    'تحويل': {'en': 'Transfer', 'fr': 'Virement'},
    'ترحيل الفاتورة قد يفشل أحياناً (انقطاع شبكة مثلاً) دون أن يفشل حفظ الفاتورة نفسها، فتبقى فاتورة بلا قيد محاسبي. تفحص هذه الأداة كل الفواتير وتُعيد إنشاء أي قيد مفقود مع تكلفة البضاعة المباعة.': {
      'en':
          'Invoice posting may occasionally fail (e.g. network drop) while the invoice itself saves fine, leaving an invoice without an accounting entry. This tool scans all invoices and recreates any missing entry including cost of goods sold.',
      'fr':
          'La comptabilisation d’une facture peut parfois échouer (ex. coupure réseau) alors que la facture est enregistrée, laissant une facture sans écriture comptable. Cet outil scanne toutes les factures et recrée toute écriture manquante, coût des ventes inclus.',
    },
    'تسجيل شيك جديد': {
      'en': 'Register New Check',
      'fr': 'Enregistrer un nouveau chèque',
    },
    'تسوية الصندوق والبنوك': {
      'en': 'Cash & Bank Reconciliation',
      'fr': 'Rapprochement caisse et banque',
    },
    'تسوية زيادة': {
      'en': 'Surplus reconciliation',
      'fr': 'Régularisation d’un excédent',
    },
    'تسوية عجز': {
      'en': 'Shortage reconciliation',
      'fr': 'Régularisation d’un manque',
    },
    'تشغيل المستحق': {'en': 'Run Due Now', 'fr': 'Exécuter les dues'},
    'تعذر إنشاء القيد:': {
      'en': 'Could not create the entry:',
      'fr': 'Impossible de créer l’écriture :',
    },
    'تعذر الإصلاح:': {
      'en': 'Could not repair:',
      'fr': 'Impossible de réparer :',
    },
    'تعذر الإقفال:': {
      'en': 'Could not close:',
      'fr': 'Impossible de clôturer :',
    },
    'تعذر التشغيل:': {'en': 'Could not run:', 'fr': 'Impossible d’exécuter :'},
    'تعذر الحذف:': {
      'en': 'Could not delete:',
      'fr': 'Impossible de supprimer :',
    },
    'تعذر الحفظ:': {
      'en': 'Could not save:',
      'fr': 'Impossible d’enregistrer :',
    },
    'تعذر تحديث الحالة:': {
      'en': 'Could not update status:',
      'fr': 'Impossible de mettre à jour le statut :',
    },
    'تعذر تحميل البيانات:': {
      'en': 'Could not load data:',
      'fr': 'Impossible de charger les données :',
    },
    'تعذر تسجيل الدفعة:': {
      'en': 'Could not record payment:',
      'fr': 'Impossible d’enregistrer le paiement :',
    },
    'تعذر حفظ السند:': {
      'en': 'Could not save voucher:',
      'fr': 'Impossible d’enregistrer le bon :',
    },
    'تعذر حفظ الشيك:': {
      'en': 'Could not save check:',
      'fr': 'Impossible d’enregistrer le chèque :',
    },
    'تغيير الحالة': {'en': 'Change Status', 'fr': 'Changer le statut'},
    'تم إقفال الفترة.': {'en': 'Period closed.', 'fr': 'Période clôturée.'},
    'تم إنشاء {n} قيداً مفقوداً بنجاح.': {
      'en': '{n} missing entries created successfully.',
      'fr': '{n} écritures manquantes créées avec succès.',
    },
    'تم إنشاء قيد التسوية بنجاح.': {
      'en': 'Reconciliation entry created successfully.',
      'fr': 'Écriture de régularisation créée avec succès.',
    },
    'تم تحديث حالة الشيك إلى': {
      'en': 'Check status updated to',
      'fr': 'Statut du chèque mis à jour :',
    },
    'تم ترحيل {n} قيداً متكرراً.': {
      'en': '{n} recurring entries posted.',
      'fr': '{n} écritures récurrentes comptabilisées.',
    },
    'تم تسجيل تحصيل الدفعة وقيدها بنجاح.': {
      'en': 'Customer collection recorded and posted successfully.',
      'fr': 'Encaissement client enregistré et comptabilisé.',
    },
    'تم تسجيل سداد الدفعة وقيدها بنجاح.': {
      'en': 'Supplier payment recorded and posted successfully.',
      'fr': 'Paiement fournisseur enregistré et comptabilisé.',
    },
    'تم حذف السند وقيده.': {
      'en': 'Voucher and entry deleted.',
      'fr': 'Bon et écriture supprimés.',
    },
    'تم حذف الشيك وعكس قيده.': {
      'en': 'Check deleted and entry reversed.',
      'fr': 'Chèque supprimé et écriture annulée.',
    },
    'تم نسخ {copied} من {total}': {
      'en': 'Copied {copied} of {total}',
      'fr': '{copied} sur {total} copiés',
    },
    'حذف السند': {'en': 'Delete Voucher', 'fr': 'Supprimer le bon'},
    'حذف الشيك': {'en': 'Delete Check', 'fr': 'Supprimer le chèque'},
    'حذف القيد المتكرر': {
      'en': 'Delete Recurring Entry',
      'fr': 'Supprimer l’écriture récurrente',
    },
    'حساب آخر': {'en': 'Other account', 'fr': 'Autre compte'},
    'حفظ السند وترحيل القيد': {
      'en': 'Save Voucher & Post Entry',
      'fr': 'Enregistrer le bon et comptabiliser',
    },
    'حفظ الشيك وترحيل القيد': {
      'en': 'Save Check & Post Entry',
      'fr': 'Enregistrer le chèque et comptabiliser',
    },
    'ديسمبر': {'en': 'December', 'fr': 'Décembre'},
    'رقم الشيك': {'en': 'Check number', 'fr': 'Numéro de chèque'},
    'رقم الشيك مطلوب.': {
      'en': 'Check number is required.',
      'fr': 'Le numéro de chèque est requis.',
    },
    'زيادة': {'en': 'Surplus', 'fr': 'Excédent'},
    'سبتمبر': {'en': 'September', 'fr': 'Septembre'},
    'ستُقيَّد إيراداً آخر': {
      'en': 'will be posted as other income',
      'fr': 'sera comptabilisé en autre produit',
    },
    'سجل الإقفالات السابقة': {
      'en': 'Previous Closings',
      'fr': 'Historique des clôtures',
    },
    'سداد': {'en': 'Pay', 'fr': 'Régler'},
    'سداد دفعة لمورد': {
      'en': 'Pay supplier installment',
      'fr': 'Régler une échéance fournisseur',
    },
    'سند تحويل': {'en': 'Transfer voucher', 'fr': 'Bon de virement'},
    'سند جديد': {'en': 'New Voucher', 'fr': 'Nouveau bon'},
    'سند صرف': {'en': 'Payment voucher', 'fr': 'Bon de dépense'},
    'سند قبض': {'en': 'Receipt voucher', 'fr': 'Bon de recette'},
    'سندات القبض والصرف': {
      'en': 'Receipt & Payment Vouchers',
      'fr': 'Reçus et paiements',
    },
    'سيتم إنشاء سند وقيود تلقائية: نقدي/بنكي مقابل حساب الطرف': {
      'en':
          'A voucher and automatic entries will be created: cash/bank against the party account',
      'fr':
          'Un bon et des écritures automatiques seront créés : caisse/banque contre le compte du tiers',
    },
    'سيتم إنشاء قيد إقفال يقفل حسابات الإيرادات والمصروفات وترحيل الصافي إلى الأرباح المحتجزة، ثم يُمنع أي تقييد قبل': {
      'en':
          'A closing entry will close all revenue and expense accounts and carry the net result to retained earnings; no posting will be allowed before',
      'fr':
          'Une écriture de clôture soldera les comptes de produits et de charges et reportera le net dans les résultats reportés ; aucune comptabilisation ne sera permise avant le',
    },
    'سيتم حذف السند وقيده المحاسبي.': {
      'en': 'The voucher and its accounting entry will be deleted.',
      'fr': 'Le bon et son écriture comptable seront supprimés.',
    },
    'سيتم حذف الشيك وعكس قيد استلامه.': {
      'en': 'The check and its receipt entry will be reversed and deleted.',
      'fr':
          'Le chèque et son écriture de réception seront annulés et supprimés.',
    },
    'سيُقيَّد مصروفاً': {
      'en': 'will be posted as an expense',
      'fr': 'sera comptabilisé en charge',
    },
    'سيُقيَّد مصروفاً عمومياً': {
      'en': 'will be posted as a general expense',
      'fr': 'sera comptabilisé en charge générale',
    },
    'شيك جديد': {'en': 'New Check', 'fr': 'Nouveau chèque'},
    'شيك رقم': {'en': 'Check no.', 'fr': 'Chèque n°'},
    'شيك صادر': {'en': 'Issued check', 'fr': 'Chèque émis'},
    'شيك صادر رقم': {'en': 'Issued check no.', 'fr': 'Chèque émis n°'},
    'شيك صادر لمورد': {
      'en': 'Check issued to supplier',
      'fr': 'Chèque émis à un fournisseur',
    },
    'شيك وارد': {'en': 'Received check', 'fr': 'Chèque reçu'},
    'شيك وارد رقم': {'en': 'Received check no.', 'fr': 'Chèque reçu n°'},
    'شيك وارد من عميل': {
      'en': 'Check received from customer',
      'fr': 'Chèque reçu d’un client',
    },
    'شيكات واردة وصادرة وتحصيل وارتداد': {
      'en': 'Received and issued checks with collection and bounce',
      'fr': 'Chèques reçus et émis, encaissement et rejet',
    },
    'عجز': {'en': 'Shortage', 'fr': 'Manque'},
    'عدد القيود المشمولة': {
      'en': 'Entries included',
      'fr': 'Écritures incluses',
    },
    'عميل (رد له)': {
      'en': 'Customer (refund to)',
      'fr': 'Client (remboursement)',
    },
    'عميل نقدي': {'en': 'Cash customer', 'fr': 'Client au comptant'},
    'فبراير': {'en': 'February', 'fr': 'Février'},
    'فحص الفواتير غير المرحّلة': {
      'en': 'Scan Unposted Invoices',
      'fr': 'Scanner les factures non comptabilisées',
    },
    'فحص وإصلاح القيود': {
      'en': 'Check & Repair Entries',
      'fr': 'Vérifier et réparer les écritures',
    },
    'فحص الاتساق المحاسبي': {
      'en': 'Accounting Consistency Check',
      'fr': 'Contrôle de cohérence comptable',
    },
    'فواتير بلا قيود وقيود بلا مستندات وطلبات متجر بلا ترحيل': {
      'en':
          'Invoices without entries, orphan entries, and unposted store orders',
      'fr':
          'Factures sans écritures, écritures orphelines et commandes non comptabilisées',
    },
    'فواتير بلا قيود': {
      'en': 'Invoices without entries',
      'fr': 'Factures sans écritures',
    },
    'قيود بلا مستندات': {
      'en': 'Entries without documents',
      'fr': 'Écritures sans documents',
    },
    'طلبات متجر غير منفذة محاسبياً': {
      'en': 'Store orders not posted to accounting',
      'fr': 'Commandes boutique non comptabilisées',
    },
    'أصناف بلا تكلفة رسمية': {
      'en': 'Items without official cost',
      'fr': 'Articles sans coût officiel',
    },
    'إعادة ترحيل الفواتير الناقصة': {
      'en': 'Re-post missing invoice entries',
      'fr': 'Re-publier les écritures manquantes',
    },
    'الدفاتر متسقة — لا فروق مكتشفة': {
      'en': 'Books are consistent — no discrepancies found',
      'fr': 'Les livres sont cohérents — aucun écart détecté',
    },
    'سجل التدقيق': {'en': 'Audit Log', 'fr': 'Journal d\'audit'},
    'أثر دائم لكل تعديل حساب وإلغاء فاتورة وتسوية وإقفال واستعادة': {
      'en':
          'Permanent trail of account edits, invoice cancellations, reconciliations, closings and restores',
      'fr':
          'Trace permanente des modifications, annulations, régularisations, clôtures et restaurations',
    },
    'لا توجد أحداث تدقيق بعد': {
      'en': 'No audit events yet',
      'fr': 'Aucun événement d\'audit pour le moment',
    },
    'إلغاء فاتورة مرحّلة': {
      'en': 'Cancel a posted invoice',
      'fr': 'Annuler une facture comptabilisée',
    },
    'سبب الإلغاء (إلزامي)': {
      'en': 'Cancellation reason (required)',
      'fr': 'Motif d\'annulation (obligatoire)',
    },
    'إلغاء الفاتورة بقيد عكسي': {
      'en': 'Cancel invoice with reversal entry',
      'fr': 'Annuler la facture avec écriture inverse',
    },
    'سيتم: إنشاء قيد عكسي كامل، إعادة الكميات للمخزون، وتسجيل السبب في سجل التدقيق.': {
      'en':
          'This will: create a full reversal entry, return quantities to stock, and log the reason in the audit log.',
      'fr':
          'Ceci va : créer une écriture inverse complète, retourner les quantités en stock et journaliser le motif.',
    },
    'الفاتورة رقم {p1} مرحّلة في الدفاتر المحاسبية، ولحماية التاريخ المحاسبي والمخزني لن تُحذف.': {
      'en':
          'Invoice {p1} is posted in the accounting books. To protect the accounting and stock history, it will not be deleted.',
      'fr':
          'La facture {p1} est comptabilisée. Pour protéger l\'historique, elle ne sera pas supprimée.',
    },
    'عكس الإقفال': {'en': 'Reverse closing', 'fr': 'Annuler la clôture'},
    'سبب عكس الإقفال (إلزامي)': {
      'en': 'Reversal reason (required)',
      'fr': 'Motif d\'annulation (obligatoire)',
    },
    'حذف بصمة الوجه وكل بياناتها': {
      'en': 'Delete face print and all its data',
      'fr': 'Supprimer l\'empreinte faciale et ses données',
    },
    'سياسة خصوصية بصمة الوجه': {
      'en': 'Face print privacy policy',
      'fr': 'Politique de confidentialité de l\'empreinte faciale',
    },
    'موافقة على استخدام بصمة الوجه': {
      'en': 'Consent to use face recognition',
      'fr': 'Consentement à la reconnaissance faciale',
    },
    'التقارير المالية': {
      'en': 'Financial reports',
      'fr': 'Rapports financiers',
    },
    'إدخال القيود المحاسبية': {
      'en': 'Enter accounting entries',
      'fr': 'Saisir les écritures comptables',
    },
    'التسويات المحاسبية': {
      'en': 'Accounting reconciliations',
      'fr': 'Régularisations comptables',
    },
    'الإقفال والاستعادة': {
      'en': 'Closing and restore',
      'fr': 'Clôture et restauration',
    },
    'قبض': {'en': 'Receipt', 'fr': 'Recette'},
    'قبض من العملاء وصرف للموردين وتحويل بين الخزائن': {
      'en':
          'Collect from customers, pay suppliers, and transfer between accounts',
      'fr':
          'Encaissements clients, paiements fournisseurs et virements internes',
    },
    'قسط {n}': {'en': 'Installment {n}', 'fr': 'Échéance {n}'},
    'قيد إقفال الفترة': {
      'en': 'Period closing entry',
      'fr': 'Écriture de clôture',
    },
    'قيد متكرر جديد': {
      'en': 'New Recurring Entry',
      'fr': 'Nouvelle écriture récurrente',
    },
    'قيمة الدفعة': {'en': 'Payment amount', 'fr': 'Montant du versement'},
    'قيمة الدفعة يجب أن تكون أكبر من صفر.': {
      'en': 'Payment amount must be greater than zero.',
      'fr': 'Le montant du versement doit être supérieur à zéro.',
    },
    'قيمة السند يجب أن تكون أكبر من صفر.': {
      'en': 'Voucher amount must be greater than zero.',
      'fr': 'Le montant du bon doit être supérieur à zéro.',
    },
    'قيمة الشيك': {'en': 'Check amount', 'fr': 'Montant du chèque'},
    'قيمة الشيك يجب أن تكون أكبر من صفر.': {
      'en': 'Check amount must be greater than zero.',
      'fr': 'Le montant du chèque doit être supérieur à zéro.',
    },
    'قيمة القيد المتكرر يجب أن تكون أكبر من صفر.': {
      'en': 'Recurring entry amount must be greater than zero.',
      'fr': 'Le montant de l’écriture récurrente doit être supérieur à zéro.',
    },
    'قيود': {'en': 'entries', 'fr': 'écritures'},
    'كل الفواتير مرحّلة — لا توجد قيود مفقودة.': {
      'en': 'All invoices are posted — no missing entries.',
      'fr':
          'Toutes les factures sont comptabilisées — aucune écriture manquante.',
    },
    'تلقائي (صيانة)': {
      'en': 'Automatic (maintenance)',
      'fr': 'Automatique (maintenance)',
    },
    'عمل صيانة': {'en': 'Maintenance work', 'fr': 'Travail de maintenance'},
    'تم تأكيد المهمة بنجاح وترحيل تكلفة الصيانة محاسبياً': {
      'en':
          'Task confirmed successfully and the maintenance cost was posted to accounting',
      'fr': 'Tâche confirmée avec succès et coût de maintenance comptabilisé',
    },
    'يوجد {n} عمل صيانة بتكلفة بدون قيد محاسبي.': {
      'en':
          '{n} maintenance works with a cost are saved without an accounting entry.',
      'fr':
          '{n} travaux de maintenance avec coût enregistrés sans écriture comptable.',
    },
    'و{n} عمل صيانة آخر...': {
      'en': 'and {n} more maintenance works...',
      'fr': 'et {n} autres travaux de maintenance...',
    },
    'ترحيل الفاتورة قد يفشل أحياناً (انقطاع شبكة مثلاً) دون أن يفشل حفظ الفاتورة نفسها، فتبقى فاتورة بلا قيد محاسبي. تفحص هذه الأداة كل الفواتير وأعمال الصيانة ذات التكلفة وتُعيد إنشاء أي قيد مفقود مع تكلفة البضاعة المباعة، وتربط تكلفة الصيانة بحساب مصروفات الصيانة.': {
      'en':
          'Posting an invoice can occasionally fail (e.g. a network drop) without failing the invoice save itself, leaving an invoice without an accounting entry. This tool scans all invoices and costed maintenance works, recreates any missing entry with the cost of goods sold, and links maintenance costs to the maintenance expense account.',
      'fr':
          'La comptabilisation d\'une facture peut parfois échouer (ex. coupure réseau) sans faire échouer l\'enregistrement de la facture elle-même, laissant une facture sans écriture comptable. Cet outil examine toutes les factures et tous les travaux de maintenance avec coût, recrée toute écriture manquante avec le coût des marchandises vendues, et relie le coût de maintenance au compte de charges de maintenance.',
    },
    'تعذر العثور على الصنف': {
      'en': 'Item not found',
      'fr': 'Article introuvable',
    },
    'الصنف غير موجود أو تم حذفه من المخزن. حدّث الصفحة وحاول مرة أخرى.': {
      'en':
          'The item does not exist or was deleted from inventory. Refresh the page and try again.',
      'fr':
          'L\'article n\'existe pas ou a été supprimé du stock. Actualisez la page et réessayez.',
    },
    'خيارات نسخ الصنف': {
      'en': 'Item copy options',
      'fr': 'Options de copie de l\'article',
    },
    'الصنف: {label}': {'en': 'Item: {label}', 'fr': 'Article : {label}'},
    'الكمية المنسوخة للفرع الجديد': {
      'en': 'Quantity to copy to the new branch',
      'fr': 'Quantité à copier vers la nouvelle branche',
    },
    'اسم المخزن / الموقع في الفرع الجديد': {
      'en': 'Warehouse / location name in the new branch',
      'fr': 'Nom de l\'entrepôt / emplacement dans la nouvelle branche',
    },
    'مثال: المستودع الرئيسي': {
      'en': 'e.g. Main warehouse',
      'fr': 'ex. Entrepôt principal',
    },
    'يمكنك تعديل الكمية واسم المخزن قبل النسخ، أو تركهما كما في الفرع المصدر.': {
      'en':
          'You can edit the quantity and the warehouse name before copying, or keep them as in the source branch.',
      'fr':
          'Vous pouvez modifier la quantité et le nom de l\'entrepôt avant la copie, ou les conserver tels quels dans la branche source.',
    },
    'متابعة': {'en': 'Continue', 'fr': 'Continuer'},
    'الكمية المنسوخة: {qty}': {
      'en': 'Copied quantity: {qty}',
      'fr': 'Quantité copiée : {qty}',
    },
    'المخزن في الفرع الجديد: {loc}': {
      'en': 'Warehouse in the new branch: {loc}',
      'fr': 'Entrepôt dans la nouvelle branche : {loc}',
    },
    'كما في الفرع المصدر': {
      'en': 'Same as the source branch',
      'fr': 'Identique à la branche source',
    },
    'تنبيه: ستُنسخ جميع الأصناف بنفس الكميات وبنفس المواقع (المخازن) كما هي في الفرع المصدر.': {
      'en':
          'Note: all items will be copied with the same quantities and the same locations (warehouses) as they are in the source branch.',
      'fr':
          'Remarque : tous les articles seront copiés avec les mêmes quantités et les mêmes emplacements (entrepôts) que dans la branche source.',
    },
    'لا توجد أقساط مستحقة': {
      'en': 'No due installments',
      'fr': 'Aucune échéance due',
    },
    'لا توجد سندات بعد': {
      'en': 'No vouchers yet',
      'fr': 'Aucun bon pour l’instant',
    },
    'لا توجد شيكات بعد': {
      'en': 'No checks yet',
      'fr': 'Aucun chèque pour l’instant',
    },
    'لا توجد قيود متكررة بعد': {
      'en': 'No recurring entries yet',
      'fr': 'Aucune écriture récurrente pour l’instant',
    },
    'لا توجد قيود متكررة مستحقة الآن.': {
      'en': 'No recurring entries due now.',
      'fr': 'Aucune écriture récurrente due actuellement.',
    },
    'لا توجد قيود مفقودة — كل الفواتير مرحّلة.': {
      'en': 'No missing entries — all invoices are posted.',
      'fr':
          'Aucune écriture manquante — toutes les factures sont comptabilisées.',
    },
    'لا يمكن إضافة قيود قبل هذا التاريخ': {
      'en': 'No entries can be added before this date',
      'fr': 'Aucune écriture ne peut être ajoutée avant cette date',
    },
    'لا يمكن التراجع بسهولة عن هذه الخطوة — يُنصح بأخذ نسخة احتياطية أولاً.': {
      'en': 'This step is hard to undo — a backup is recommended first.',
      'fr':
          'Cette étape est difficile à annuler — une sauvegarde est recommandée au préalable.',
    },
    'لا يمكن التقييد على فترة مقفلة.': {
      'en': 'Cannot post to a closed period.',
      'fr': 'Impossible de comptabiliser sur une période clôturée.',
    },
    'لا يمكن تغيير حالة شيك مكتمل (محصّل/مرتد/ملغى).': {
      'en':
          'Cannot change the status of a completed check (collected/bounced/cancelled).',
      'fr':
          'Impossible de modifier le statut d’un chèque soldé (encaissé/rejeté/annulé).',
    },
    'لا يمكن حذف شيك تم التعامل معه.': {
      'en': 'Cannot delete a processed check.',
      'fr': 'Impossible de supprimer un chèque traité.',
    },
    'لا يوجد فرق بين الرصيد الدفتري والفعلي.': {
      'en': 'No difference between book and actual balance.',
      'fr': 'Aucun écart entre le solde comptable et le réel.',
    },
    'لماذا هذه الأداة؟': {'en': 'Why this tool?', 'fr': 'Pourquoi cet outil ?'},
    'مارس': {'en': 'March', 'fr': 'Mars'},
    'مايو': {'en': 'May', 'fr': 'Mai'},
    'محصّل': {'en': 'Collected', 'fr': 'Encaissé'},
    'مرتد': {'en': 'Bounced', 'fr': 'Rejeté'},
    'مستحق على العملاء': {
      'en': 'Due from customers',
      'fr': 'À encaisser des clients',
    },
    'مستحق للموردين': {
      'en': 'Due to suppliers',
      'fr': 'À payer aux fournisseurs',
    },
    'مستحق!': {'en': 'Due!', 'fr': 'Dû !'},
    'مصروفات وإيرادات دورية تُرحّل في مواعيدها': {
      'en': 'Periodic expenses and revenues posted on schedule',
      'fr': 'Charges et produits périodiques comptabilisés à échéance',
    },
    'مطابقة الرصيد الدفتري بالفعلي وقيود الفروق': {
      'en': 'Match book balance with actual and post differences',
      'fr': 'Rapprocher le solde comptable du réel et comptabiliser les écarts',
    },
    'ملاحظات (اختياري)': {
      'en': 'Notes (optional)',
      'fr': 'Remarques (facultatif)',
    },
    'ملغى': {'en': 'Cancelled', 'fr': 'Annulé'},
    'من حساب': {'en': 'From account', 'fr': 'Du compte'},
    'مودع بالبنك': {'en': 'Deposited', 'fr': 'Déposé'},
    'مورد (استرداد منه)': {
      'en': 'Supplier (refund from)',
      'fr': 'Fournisseur (remboursement de)',
    },
    'نقداً': {'en': 'Cash', 'fr': 'Espèces'},
    'نقداً بالصندوق': {'en': 'Cash from drawer', 'fr': 'Espèces en caisse'},
    'نوع سند غير معروف.': {
      'en': 'Unknown voucher type.',
      'fr': 'Type de bon inconnu.',
    },
    'نوفمبر': {'en': 'November', 'fr': 'Novembre'},
    'هل أنت متأكد من الحذف؟': {
      'en': 'Are you sure you want to delete?',
      'fr': 'Confirmer la suppression ?',
    },
    'و{n} فاتورة أخرى...': {
      'en': 'and {n} more invoices...',
      'fr': 'et {n} autres factures...',
    },
    'وسيلة الاستلام/الدفع': {
      'en': 'Receipt/Payment method',
      'fr': 'Mode d’encaissement/paiement',
    },
    'وصف القيد (اختياري)': {
      'en': 'Entry description (optional)',
      'fr': 'Description de l’écriture (facultatif)',
    },
    'يناير': {'en': 'January', 'fr': 'Janvier'},
    'يوجد {n} فاتورة محفوظة بدون قيد محاسبي.': {
      'en': '{n} invoices saved without an accounting entry.',
      'fr': '{n} factures enregistrées sans écriture comptable.',
    },
    'يوليو': {'en': 'July', 'fr': 'Juillet'},
    'يومي': {'en': 'Daily', 'fr': 'Quotidien'},
    'يونيو': {'en': 'June', 'fr': 'Juin'},
    // ===== [إضافة مركز التقارير والتحليلات — النظام المحاسبي] =====
    'أخرى': {'en': 'Other', 'fr': 'Autres'},
    'أكبر حسابات الإيرادات': {
      'en': 'Largest revenue accounts',
      'fr': 'Principaux comptes de revenus',
    },
    'إجمالي السيولة النقدية': {
      'en': 'Total cash liquidity',
      'fr': 'Liquidités totales',
    },
    'اتجاه صافي الربح': {
      'en': 'Net profit trend',
      'fr': 'Tendance du bénéfice net',
    },
    'اتجاه صافي الربح شهرياً': {
      'en': 'Monthly net profit trend',
      'fr': 'Tendance mensuelle du bénéfice net',
    },
    'الأرصدة النقدية': {'en': 'Cash balances', 'fr': 'Soldes de trésorerie'},
    'الإيرادات مقابل المصروفات': {
      'en': 'Revenues vs expenses',
      'fr': 'Revenus vs dépenses',
    },
    'الإيرادات مقابل المصروفات شهرياً': {
      'en': 'Monthly revenues vs expenses',
      'fr': 'Revenus vs dépenses mensuels',
    },
    'التقارير والتحليلات': {
      'en': 'Reports & analytics',
      'fr': 'Rapports et analyses',
    },
    'التقرير المالي الشامل': {
      'en': 'Comprehensive financial report',
      'fr': 'Rapport financier complet',
    },
    'الربع': {'en': 'Quarter', 'fr': 'Trimestre'},
    'السنة الماضية': {'en': 'Last year', 'fr': 'Année dernière'},
    'الشهر الماضي': {'en': 'Last month', 'fr': 'Mois dernier'},
    'الفترة': {'en': 'Period', 'fr': 'Période'},
    'النسبة': {'en': 'Share', 'fr': 'Part'},
    'اليوم': {'en': 'Today', 'fr': "Aujourd'hui"},
    'بداية النشاط': {'en': 'Start of activity', 'fr': 'Début de l’activité'},
    'تقارير تفصيلية': {'en': 'Detailed reports', 'fr': 'Rapports détaillés'},
    'توزيع المصروفات حسب الحساب': {
      'en': 'Expenses breakdown by account',
      'fr': 'Répartition des dépenses par compte',
    },
    'جرّب توسيع الفترة أو إضافة قيود يومية لتظهر المؤشرات والرسوم البيانية': {
      'en':
          'Try widening the period or adding journal entries so the indicators and charts appear',
      'fr':
          'Essayez d’élargir la période ou d’ajouter des écritures pour que les indicateurs et graphiques apparaissent',
    },
    'حدث خطأ في تحميل التقرير': {
      'en': 'An error occurred while loading the report',
      'fr': 'Une erreur est survenue lors du chargement du rapport',
    },
    'فترة التقرير': {'en': 'Report period', 'fr': 'Période du rapport'},
    'فشل تصدير التقرير PDF': {
      'en': 'Failed to export the PDF report',
      'fr': 'Échec de l’exportation du rapport PDF',
    },
    'لا توجد بيانات كافية للرسم البياني': {
      'en': 'Not enough data for the chart',
      'fr': 'Pas assez de données pour le graphique',
    },
    'مؤشرات ورسوم بيانية للفترات مع تصدير PDF شامل': {
      'en': 'Period indicators and charts with full PDF export',
      'fr': 'Indicateurs et graphiques par période avec export PDF complet',
    },
    'مخصص': {'en': 'Custom', 'fr': 'Personnalisé'},
    'مركز التقارير': {'en': 'Reports center', 'fr': 'Centre de rapports'},
    'مركز التقارير والتحليلات': {
      'en': 'Reports & analytics center',
      'fr': 'Centre de rapports et d’analyses',
    },
    'مصادر الإيرادات': {'en': 'Revenue sources', 'fr': 'Sources de revenus'},
    'ملخص قائمة الدخل للفترة': {
      'en': 'Income statement summary for the period',
      'fr': 'Résumé du compte de résultat pour la période',
    },
    'هامش صافي الربح': {
      'en': 'Net profit margin',
      'fr': 'Marge de bénéfice net',
    },
    'هذا الربع': {'en': 'This quarter', 'fr': 'Ce trimestre'},
    'هذا الشهر': {'en': 'This month', 'fr': 'Ce mois'},
    'هذه السنة': {'en': 'This year', 'fr': 'Cette année'},
    'هل أنت متأكد من رغبتك في حذف العضو "{p1}"؟ سيتم إزالته من المجموعة والفريق.': {
      'en':
          'Are you sure you want to delete member "{p1}"? They will be removed from the group and the team.',
      'fr':
          'Êtes-vous sûr de vouloir supprimer le membre « {p1} » ? Il sera retiré du groupe et de l\'équipe.',
    },
    'تم حذف العضو بنجاح': {
      'en': 'Member deleted successfully',
      'fr': 'Membre supprimé avec succès',
    },
    'طلب انضمامك قيد المراجعة من إدارة المجموعة': {
      'en': 'Your join request is pending approval from the group admin',
      'fr':
          'Votre demande d\'adhésion est en attente d\'approbation par l\'administrateur du groupe',
    },
    'لديك طلب انضمام قيد المراجعة بالفعل، انتظر موافقة الأدمن': {
      'en':
          'You already have a join request under review — wait for the admin\'s approval',
      'fr':
          'Vous avez déjà une demande d\'adhésion en cours d\'examen — attendez l\'approbation de l\'administrateur',
    },
    'ليس لديك صلاحية للدخول إلى هذه المجموعة': {
      'en': 'You do not have permission to access this group',
      'fr': 'Vous n\'avez pas l\'autorisation d\'accéder à ce groupe',
    },
    'الرجوع للرئيسية 2': {'en': 'Back to home', 'fr': 'Retour à l\'accueil'},
  };

  /// ترجمة مفتاح إلى لغة معينة مع الرجوع للعربية عند غياب الترجمة.
  static String resolve(AppLanguage language, String key) {
    if (language == AppLanguage.arabic) return key;
    final entry = all[key];
    if (entry == null) return key;
    return entry[language.code] ?? key;
  }
}
