import 'package:flutter/material.dart';
import 'package:maintenance/features/store/store_home_screen.dart';
import 'package:maintenance/core/localization/locale_controller.dart';

class StorePreviewScreen extends StatelessWidget {
  final String groupId;
  final String storeName;

  const StorePreviewScreen({
    super.key,
    required this.groupId,
    required this.storeName,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title:  Text(tr('معاينة المتجر')),
        centerTitle: true,
        backgroundColor: Colors.green,

        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StoreHomeScreen(
        groupId: groupId,

        isPreview: false, // <-- علم المعاينة
      ),
    );
  }
}
