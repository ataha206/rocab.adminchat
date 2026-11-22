import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Copies [text] and confirms with a short snackbar ("تم نسخ …").
Future<void> copyToClipboard(BuildContext context, String text, {String? what}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(what == null ? 'تم نسخ $text' : 'تم نسخ $what: $text'),
      duration: const Duration(seconds: 2),
    ));
}

/// Small copy icon placed next to a value.
class CopyButton extends StatelessWidget {
  final String text;
  final String? what;
  final Color? color;
  const CopyButton(this.text, {super.key, this.what, this.color});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(Icons.copy_rounded, size: 17, color: color ?? const Color(0xFF128C7E)),
      tooltip: 'نسخ',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 30, minHeight: 26),
      onPressed: () => copyToClipboard(context, text, what: what),
    );
  }
}
