import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import '../data/document_model.dart';

Uint8List? _decodeDataUrlBytes(String? dataUrl) {
  if (dataUrl == null || dataUrl.isEmpty) return null;
  try {
    final commaIdx = dataUrl.indexOf(',');
    final b64 = commaIdx >= 0 ? dataUrl.substring(commaIdx + 1) : dataUrl;
    return base64Decode(b64.replaceAll(RegExp(r'\s+'), ''));
  } catch (_) {
    return null;
  }
}

bool _isPdfDocument(FarmDocumentModel doc) {
  final mime = (doc.mimeType ?? '').toLowerCase();
  final name = (doc.fileName ?? '').toLowerCase();
  final url = (doc.fileDataUrl ?? '').toLowerCase();
  return mime.contains('pdf') ||
      name.endsWith('.pdf') ||
      url.startsWith('data:application/pdf');
}

Future<void> showReceiptPreviewDialog(
  BuildContext context,
  FarmDocumentModel doc,
) {
  final bytes = _decodeDataUrlBytes(doc.fileDataUrl);
  final isPdf = _isPdfDocument(doc);

  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 680,
          maxHeight: MediaQuery.of(ctx).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(ctx).dividerColor.withValues(alpha: 0.4),
                  ),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.receipt_long_outlined, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          doc.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if ((doc.fileName ?? '').isNotEmpty)
                          Text(
                            doc.fileName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(ctx)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Flexible(
              child: bytes == null
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                        'Receipt preview is not available for this file.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : isPdf
                      ? SizedBox(
                          height: MediaQuery.of(ctx).size.height * 0.65,
                          width: double.infinity,
                          child: SfPdfViewer.memory(bytes),
                        )
                      : InteractiveViewer(
                          minScale: 0.5,
                          maxScale: 4.0,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Image.memory(
                              bytes,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
            ),
          ],
        ),
      ),
    ),
  );
}
