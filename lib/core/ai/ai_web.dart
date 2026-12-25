import 'package:maintenance/core/localization/locale_controller.dart';
class AIService {
  static Future<dynamic> loadModel() async {
    throw Exception(tr('TFLite غير مدعوم على Flutter Web'));
  }
}
