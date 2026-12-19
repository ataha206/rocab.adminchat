import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Gallery/camera sheet → preview with caption. Null when cancelled; throws
/// when the photos or the camera cannot be opened.
Future<(File, String)?> pickImageWithCaption(
    BuildContext context, String initialCaption,
    {int? maxCaptionLength}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('من المعرض'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('تصوير'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;

  final picked = await ImagePicker().pickImage(
    source: source,
    imageQuality: 80,
    maxWidth: 1600,
    maxHeight: 1600,
    requestFullMetadata: false,
  );
  if (picked == null || !context.mounted) return null;

  final file = File(picked.path);
  final caption = await _ImagePreviewSheet.show(context, file, initialCaption,
      maxLength: maxCaptionLength);
  return caption == null ? null : (file, caption.trim());
}

/// Bottom sheet: picked image + editable caption. Resolves with the caption
/// (possibly empty) on send, null on cancel.
class _ImagePreviewSheet extends StatefulWidget {
  final File file;
  final String initialCaption;
  final int? maxLength;
  const _ImagePreviewSheet(
      {required this.file, required this.initialCaption, this.maxLength});

  static Future<String?> show(
          BuildContext context, File file, String initialCaption,
          {int? maxLength}) =>
      showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _ImagePreviewSheet(
            file: file, initialCaption: initialCaption, maxLength: maxLength),
      );

  @override
  State<_ImagePreviewSheet> createState() => _ImagePreviewSheetState();
}

class _ImagePreviewSheetState extends State<_ImagePreviewSheet> {
  late final _caption = TextEditingController(text: widget.initialCaption);

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.45),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(widget.file, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _caption,
            minLines: 1,
            maxLines: 3,
            maxLength: widget.maxLength,
            decoration: InputDecoration(
              hintText: 'أضف تعليقًا (اختياري)',
              filled: true,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('إلغاء'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, _caption.text),
                  icon: const Icon(Icons.send),
                  label: const Text('إرسال'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
