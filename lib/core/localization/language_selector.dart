/// نظام تعدد اللغات لسيرفيكسيا — الجزء الثالث: واجهة اختيار اللغة.
///
/// لوحة سفلية تعرض اللغات المدعومة بأسمائها الأصلية مع علامة صح
/// للغة الحالية، وتغيير اللغة ينعكس على الواجهة فوراً دون إعادة تشغيل.

import 'package:flutter/material.dart';

import 'package:maintenance/core/localization/app_localizations.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

/// عرض لوحة اختيار اللغة من أي مكان في التطبيق.
Future<void> showLanguageSelector(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return const LanguageSelectorSheet();
    },
  );
}

class LanguageSelectorSheet extends StatefulWidget {
  const LanguageSelectorSheet({super.key});

  @override
  State<LanguageSelectorSheet> createState() => _LanguageSelectorSheetState();
}

class _LanguageSelectorSheetState extends State<LanguageSelectorSheet> {
  @override
  Widget build(BuildContext context) {
    final controller = LocaleController.instance;
    final current = controller.language;
    final accent = Colors.blue.shade700;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // مقبض اللوحة
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.language_rounded, color: accent),
                const SizedBox(width: 8),
                Text(
                  tr('اللغة / Language'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              tr('اختر لغة التطبيق'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            ...AppLanguage.values.map(
              (language) => _languageTile(
                language: language,
                isCurrent: language == current,
                accent: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _languageTile({
    required AppLanguage language,
    required bool isCurrent,
    required Color accent,
  }) {
    final controller = LocaleController.instance;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          // التقاط المرجع قبل إغلاق اللوحة لضمان عمل رسالة التأكيد
          final messenger = ScaffoldMessenger.of(context);
          await controller.setLanguage(language);
          if (!mounted) return;
          Navigator.pop(context);
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                trParams('تم تغيير اللغة إلى {language}', {
                  'language': language.nativeName,
                }),
              ),
              behavior: SnackBarBehavior.floating,
              backgroundColor: Colors.green.shade700,
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color:
                isCurrent
                    ? accent.withValues(alpha: 0.08)
                    : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isCurrent ? accent : Colors.grey.shade200,
              width: isCurrent ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              // رمز اللغة بحروفين
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color:
                      isCurrent ? accent : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  language.code.toUpperCase(),
                  style: TextStyle(
                    color: isCurrent ? Colors.white : Colors.grey.shade700,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      language.nativeName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      language.displayName(controller.language),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              if (isCurrent)
                Icon(Icons.check_circle_rounded, color: accent, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}
