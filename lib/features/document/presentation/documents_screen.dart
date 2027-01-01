import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/locale_provider.dart';
import '../../settings/state/autocomplete_settings_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/circle_add_button.dart';
import '../../farm/state/farm_notifier.dart';
import '../../plot/state/plot_notifier.dart';
import '../data/document_model.dart';
import '../state/document_notifier.dart';
import 'add_document_modal.dart';

class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key});

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  String _selectedCategory = 'all';
  List<String> _customCategories = [];

  static const List<List<Color>> _headerGradients = [
    [Color(0xFF1423C8), Color(0xFF93C5FD)], // Royal Cobalt -> Sky
    [Color(0xFF059669), Color(0xFF6EE7B7)], // Emerald -> Mint
    [Color(0xFFD97706), Color(0xFFFCD34D)], // Amber -> Gold
    [Color(0xFF7C3AED), Color(0xFFC4B5FD)], // Violet -> Lavender
    [Color(0xFF0D9488), Color(0xFF5EEAD4)], // Teal -> Aqua
    [Color(0xFFE11D48), Color(0xFFFDA4AF)], // Rose -> Soft Pink
    [Color(0xFF0284C7), Color(0xFF7DD3FC)], // Sky -> Ice Blue
    [Color(0xFF334155), Color(0xFF94A3B8)], // Slate -> Cool Grey
  ];

  static const _categories = [
    'patta_chitta',
    'adangal_rtc',
    'fmb_sketch',
    'lease_agreement',
    'kcc_passbook',
    'eb_service_card',
    'soil_health_card',
    'input_receipt',
    'crop_insurance',
    'other',
  ];

  int _visibleCount = 20;

  @override
  void initState() {
    super.initState();
    _loadCategoryOptions();
  }

  Future<void> _loadCategoryOptions() async {
    try {
      final items = await ref.read(autocompleteSettingsProvider.notifier).load();
      if (mounted) {
        final opts = items
            .where((i) =>
                i['section'] == 'document_vault' &&
                i['fieldKey'] == 'category')
            .map((i) => (i['value'] ?? '').toString().trim())
            .where((v) => v.isNotEmpty)
            .toList();
        setState(() => _customCategories = opts);
      }
    } catch (_) {
      // Keep default categories when offline / unavailable
    }
  }

  String _catLabel(String cat, AppLocalizations loc) {
    final key = 'cat_$cat';
    final tr = loc.tr(key);
    return tr == key ? cat : tr;
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations(ref.watch(localeProvider));
    final farmState = ref.watch(farmNotifierProvider);
    final docState = ref.watch(documentNotifierProvider);
    final plotState = ref.watch(plotNotifierProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final activeFarm = farmState.activeFarm;
    final allDocs = docState.documentsForFarm(activeFarm?.id);
    final baseTabs =
        _customCategories.isNotEmpty ? _customCategories : _categories;
    final categoryTabs = <String>[...baseTabs];
    for (final fixed in const ['Income Receipts', 'Payment Receipts']) {
      if (!categoryTabs.any((c) => c.toLowerCase() == fixed.toLowerCase())) {
        categoryTabs.add(fixed);
      }
    }
    for (final d in allDocs) {
      if (d.category.isNotEmpty &&
          !categoryTabs.any((c) =>
              c == d.category ||
              c.toLowerCase() == d.category.toLowerCase() ||
              c == loc.tr('cat_${d.category}'))) {
        categoryTabs.add(d.category);
      }
    }
    final filteredDocs = _selectedCategory == 'all'
        ? allDocs
        : allDocs
            .where((d) =>
                d.category == _selectedCategory ||
                d.category.toLowerCase() == _selectedCategory.toLowerCase() ||
                loc.tr('cat_${d.category}') == _selectedCategory)
            .toList();

    return Scaffold(
      backgroundColor:
          isDark ? AppColors.darkBackground : AppColors.lightBackground,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              loc.tr('docs_page_title'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (activeFarm != null)
              Text(
                activeFarm.name,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
          ],
        ),
        actions: [
          if (activeFarm != null)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: CircleAddButton(
                  tooltip: loc.tr('add_document'),
                  onTap: () => AddDocumentModal.show(
                    context,
                    defaultCategory:
                        _selectedCategory != 'all' ? _selectedCategory : null,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            ref.read(documentNotifierProvider.notifier).loadDocuments(),
            _loadCategoryOptions(),
          ]);
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (scroll) {
            if (scroll.metrics.pixels >= scroll.metrics.maxScrollExtent - 160 &&
                _visibleCount < filteredDocs.length) {
              setState(() => _visibleCount += 20);
            }
            return false;
          },
          child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            // Multi-Color KPI Summary Row
            Row(
              children: [
                Expanded(
                  child: _buildSummaryTile(
                    label: loc.tr('total_documents'),
                    value: '${allDocs.length}',
                    color: const Color(0xFF1423C8),
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildSummaryTile(
                    label: loc.tr('land_revenue_docs'),
                    value: '${docState.landDocsCountForFarm(activeFarm?.id)}',
                    color: const Color(0xFF0D0E12),
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildSummaryTile(
                    label: loc.tr('expiring_soon_alert'),
                    value: '${docState.expiringCountForFarm(activeFarm?.id)}',
                    color: const Color(0xFF4F6BFF),
                    isDark: isDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Category Filter Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text(
                      loc.tr('all_categories'),
                      style: TextStyle(
                        color: _selectedCategory == 'all'
                            ? Colors.white
                            : (isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.lightTextPrimary),
                        fontWeight: _selectedCategory == 'all'
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    selected: _selectedCategory == 'all',
                    onSelected: (_) => setState(() {
                      _selectedCategory = 'all';
                      _visibleCount = 20;
                    }),
                  ),
                  const SizedBox(width: 8),
                  ...categoryTabs.map(
                    (cat) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          _catLabel(cat, loc),
                          style: TextStyle(
                            color: _selectedCategory == cat
                                ? Colors.white
                                : (isDark
                                    ? AppColors.darkTextPrimary
                                    : AppColors.lightTextPrimary),
                            fontWeight: _selectedCategory == cat
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                        selected: _selectedCategory == cat,
                        onSelected: (_) => setState(() {
                          _selectedCategory = cat;
                          _visibleCount = 20;
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Documents List
            if (filteredDocs.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : AppColors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: isDark
                        ? AppColors.darkCardBorder
                        : AppColors.lightCardBorder,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.folder_copy_rounded,
                      size: 44,
                      color: isDark
                          ? AppColors.darkPrimary
                          : AppColors.lightPrimary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      loc.tr('no_documents_yet'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      loc.tr('add_document_hint'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              ...filteredDocs.take(_visibleCount).toList().asMap().entries.map(
                    (entry) => _buildDocCard(
                      context,
                      entry.value,
                      entry.key,
                      loc,
                      isDark,
                      plotState,
                    ),
                  ),
              if (_visibleCount < filteredDocs.length)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
            ],
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildSummaryTile({
    required String label,
    required String value,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder,
          width: 1,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: isDark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocCard(
    BuildContext context,
    FarmDocumentModel doc,
    int index,
    AppLocalizations loc,
    bool isDark,
    dynamic plotState,
  ) {
    String? linkedPlot;
    if (doc.plotId != null) {
      for (final p in plotState.plotsList) {
        if (p.id == doc.plotId) {
          linkedPlot = p.name as String?;
          break;
        }
      }
    }

    Color statusColor;
    String statusText;
    if (doc.renewalStatus == 'EXPIRED') {
      statusColor = const Color(0xFFE11D48);
      statusText = loc.tr('renewal_expired');
    } else if (doc.renewalStatus == 'EXPIRING_SOON') {
      statusColor = const Color(0xFFD97706);
      statusText =
          '${loc.tr('renewal_expiring_soon')} (${doc.daysUntilExpiry ?? 0}d)';
    } else if (doc.renewalStatus == 'VALID') {
      statusColor = const Color(0xFF059669);
      statusText = loc.tr('renewal_valid');
    } else {
      statusColor = const Color(0xFF64748B);
      statusText = loc.tr('renewal_no_expiry');
    }

    final grad = _headerGradients[index % _headerGradients.length];
    final accent = grad.first;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 5,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: grad),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.description_outlined,
                        color: accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            doc.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.lightTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _catLabel(doc.category, loc),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          AddDocumentModal.show(context, docToEdit: doc),
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _confirmDeleteDoc(context, doc, loc),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: AppColors.lightAccentCoral,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: isDark ? 0.22 : 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                    ),
                    if (doc.documentNumber != null &&
                        doc.documentNumber!.isNotEmpty)
                      _buildTag('# ${doc.documentNumber}', isDark),
                    if (linkedPlot != null) _buildTag(linkedPlot, isDark),
                    if (doc.expiryDate != null && doc.expiryDate!.isNotEmpty)
                      _buildTag('Exp: ${doc.expiryDate}', isDark),
                    if (doc.fileName != null && doc.fileName!.isNotEmpty)
                      _buildTag(
                        '${doc.fileName} (${_formatBytes(doc.fileSizeBytes ?? 0)})',
                        isDark,
                        icon: Icons.attachment_rounded,
                      ),
                  ],
                ),
                if (doc.fileDataUrl != null && doc.fileDataUrl!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => _showDocumentViewer(context, doc, loc),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.22 : 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            doc.mimeType?.startsWith('image/') == true ||
                                    doc.fileDataUrl!.startsWith('data:image')
                            ? Icons.image_outlined
                            : Icons.picture_as_pdf_outlined,
                            size: 16,
                            color: accent,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            loc.tr('view_attachment'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTag(String text, bool isDark, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkBackground
            : AppColors.lightPillBackground,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 13,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDocumentViewer(
    BuildContext context,
    FarmDocumentModel doc,
    AppLocalizations loc,
  ) {
    if (doc.fileDataUrl == null || doc.fileDataUrl!.isEmpty) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isImage = doc.mimeType?.startsWith('image/') == true ||
        doc.fileDataUrl!.startsWith('data:image');

    if (isImage) {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: Container(
            constraints: const BoxConstraints(maxHeight: 650, maxWidth: 500),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF151D2A) : Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              doc.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (doc.fileName != null)
                              Text(
                                doc.fileName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.share_rounded),
                        tooltip: loc.tr('i18n_share'),
                        onPressed: () => _shareDocument(context, doc),
                      ),
                      IconButton(
                        icon: const Icon(Icons.download_rounded),
                        tooltip: loc.tr('i18n_download'),
                        onPressed: () => _downloadDocument(context, doc),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: Container(
                    color: Colors.black87,
                    alignment: Alignment.center,
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4.0,
                      child: Image.memory(
                        base64Decode(doc.fileDataUrl!.split(',').last),
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) => const Padding(
                          padding: EdgeInsets.all(32),
                          child: Icon(Icons.broken_image_rounded,
                              size: 48, color: Colors.white54),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _catLabel(doc.category, loc),
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                      if (doc.fileSizeBytes != null)
                        Text(
                          _formatBytes(doc.fileSizeBytes!),
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else if (doc.fileDataUrl!.startsWith('data:application/pdf') ||
        (doc.fileName?.toLowerCase().endsWith('.pdf') ?? false)) {
      final pdfBytes = base64Decode(doc.fileDataUrl!.split(',').last);
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Theme.of(ctx).scaffoldBackgroundColor,
          insetPadding: const EdgeInsets.all(14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.picture_as_pdf_rounded,
                        color: Color(0xFFE11D48)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        doc.title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.share_rounded),
                      tooltip: loc.tr('i18n_share'),
                      onPressed: () => _shareDocument(context, doc),
                    ),
                    IconButton(
                      icon: const Icon(Icons.download_rounded),
                      tooltip: loc.tr('i18n_download'),
                      onPressed: () => _downloadDocument(context, doc),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(20)),
                  child: SfPdfViewer.memory(pdfBytes),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      // Other document
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              const Icon(Icons.picture_as_pdf_rounded,
                  color: Color(0xFFE11D48)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  doc.title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (doc.fileName != null) ...[
                Text('File: ${doc.fileName!}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
              ],
              if (doc.fileSizeBytes != null) ...[
                Text('Size: ${_formatBytes(doc.fileSizeBytes!)}',
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
              ],
              if (doc.documentNumber != null &&
                  doc.documentNumber!.isNotEmpty) ...[
                Text('Doc #: ${doc.documentNumber!}',
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
              ],
              if (doc.issuedBy != null && doc.issuedBy!.isNotEmpty) ...[
                Text('Issued by: ${doc.issuedBy!}',
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
              ],
              Text('Category: ${_catLabel(doc.category, loc)}',
                  style: const TextStyle(fontSize: 12)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(loc.tr('cancel')),
            ),
            if (doc.fileDataUrl != null && doc.fileDataUrl!.isNotEmpty) ...[
              OutlinedButton.icon(
                onPressed: () => _shareDocument(context, doc),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: Text(loc.tr('i18n_share')),
              ),
              ElevatedButton.icon(
                onPressed: () => _downloadDocument(context, doc),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(loc.tr('i18n_download')),
              ),
            ],
          ],
        ),
      );
    }
  }

  String _resolveAttachmentFileName(FarmDocumentModel doc) {
    final raw = doc.fileDataUrl ?? '';
    String fileName = (doc.fileName ?? '').trim();
    if (fileName.isEmpty) {
      final safeTitle =
          doc.title.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
      final ext = raw.startsWith('data:application/pdf')
          ? 'pdf'
          : raw.startsWith('data:image/png')
              ? 'png'
              : raw.startsWith('data:image/')
                  ? 'jpg'
                  : 'bin';
      fileName = '${safeTitle.isEmpty ? 'document' : safeTitle}.$ext';
    }
    return fileName;
  }

  Future<void> _shareDocument(
    BuildContext context,
    FarmDocumentModel doc,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    if (doc.fileDataUrl == null || doc.fileDataUrl!.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No attachment available to share')),
      );
      return;
    }
    try {
      final raw = doc.fileDataUrl!;
      final base64Str = raw.contains(',') ? raw.split(',').last : raw;
      final Uint8List bytes = base64Decode(base64Str);
      final fileName = _resolveAttachmentFileName(doc);
      final file = File('${Directory.systemTemp.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);

      String? mimeType = doc.mimeType;
      if ((mimeType == null || mimeType.isEmpty) && raw.startsWith('data:')) {
        final match = RegExp(r'^data:([^;]+);').firstMatch(raw);
        mimeType = match?.group(1);
      }

      Rect? origin;
      if (context.mounted) {
        final box = context.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          origin = box.localToGlobal(Offset.zero) & box.size;
        }
      }

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: mimeType, name: fileName)],
          text: doc.title,
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Share failed: $e')),
      );
    }
  }

  Future<void> _downloadDocument(
    BuildContext context,
    FarmDocumentModel doc,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    if (doc.fileDataUrl == null || doc.fileDataUrl!.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No attachment available to download')),
      );
      return;
    }
    try {
      final raw = doc.fileDataUrl!;
      final base64Str = raw.contains(',') ? raw.split(',').last : raw;
      final Uint8List bytes = base64Decode(base64Str);
      final fileName = _resolveAttachmentFileName(doc);
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Save Attachment',
        fileName: fileName,
        bytes: bytes,
      );
      if (savedPath != null && savedPath.toString().isNotEmpty) {
        messenger.showSnackBar(
          SnackBar(content: Text('Saved: $fileName')),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Download failed: $e')),
      );
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _confirmDeleteDoc(
    BuildContext context,
    FarmDocumentModel doc,
    AppLocalizations loc,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          loc.tr('confirm_delete_doc_title'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        content: Text('${doc.title}\n\n${loc.tr('confirm_delete_doc_desc')}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(loc.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.lightAccentCoral,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(loc.tr('delete_document')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(documentNotifierProvider.notifier).deleteDocument(doc.id);
    }
  }
}
