import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> shareText(BuildContext context, String text) async {
  final arabic = Localizations.localeOf(context).languageCode == 'ar';
  final messenger = ScaffoldMessenger.of(context);
  try {
    await const MethodChannel('luqma/share').invokeMethod<void>('share', text);
    return;
  } on MissingPluginException {
    await Clipboard.setData(ClipboardData(text: text));
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(
        content: Text(arabic ? 'تم نسخ النص للمشاركة' : 'Copied for sharing'),
      ));
    }
  } on PlatformException {
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(
        content: Text(arabic ? 'تعذرت المشاركة' : 'Unable to share'),
      ));
    }
  }
}
