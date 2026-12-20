import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Dedicated 20-theme **About LOKARA** screen replacing the duplicate
/// `Performance Monitor` link in Settings. Provides Privacy Policy, dynamic
/// Open Source Licences (Flutter + Rust dependencies), and local-first
/// Send Feedback with optional sanitized diagnostics attachment.
class AboutLokaraScreen extends StatelessWidget {
  const AboutLokaraScreen({super.key, required this.controller, this.onBack});

  final LokaraStudioController controller;
  final VoidCallback? onBack;

  void _openPrivacySheet(BuildContext context) {
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        minChildSize: 0.45,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
          children: [
            Text(
              'Privacy Policy',
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.titleLarge
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            for (final (title, body) in const [
              (
                '1. Offline-First & Local Storage',
                'Your projects, world data, seeds, snapshots, and downloaded AI models remain strictly on your device inside LOKARA scoped storage. Core procedural world generation works with zero internet connection.',
              ),
              (
                '2. Zero Hidden Telemetry',
                'LOKARA does not collect analytics, track location, transmit project contents, or run background advertising SDKs.',
              ),
              (
                '3. Optional Model Downloads',
                'Internet access is used solely when you tap Get in the AI Model Hub or choose to download open-weight models directly from Hugging Face / verified HTTPS sources. Downloads are SHA-256 verified before installation.',
              ),
              (
                '4. Sanitized Diagnostics & Feedback',
                'Diagnostic exports and optional feedback attachments automatically redact local Android user paths and contain no story prompts or private project files.',
              ),
              (
                '5. Full User Control',
                'You can clear disposable caches, remove downloaded models, export diagnostics, or permanently delete any project directly inside LOKARA at any time.',
              ),
            ]) ...[
              LokaraBevelCard(
                borderRadius: 16,
                lipHeight: 2,
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: Theme.of(ctx).textTheme.bodySmall
                          ?.copyWith(color: c.textSecondary, height: 1.45),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            LokaraBevelButton(
              label: 'Close',
              minHeight: 44,
              borderRadius: 14,
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  void _openLicencesSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: LokaraColors.of(context).elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _OpenSourceLicencesSheet(controller: controller),
    );
  }

  void _openFeedbackSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: LokaraColors.of(context).elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _SendFeedbackSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final build = controller.buildInfo;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'About LOKARA',
                subtitle: 'Version, privacy, licences and feedback',
                icon: Icons.info_outline_rounded,
                onBack: onBack,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // APP IDENTITY CARD
                    LokaraBevelCard(
                      highlight: true,
                      goldTrim: true,
                      borderRadius: 22,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      child: Column(
                        children: [
                          const LokaraAppEmblem(size: 74),
                          const SizedBox(height: 10),
                          ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (rect) =>
                                LokaraConceptPalette.wordmarkGradient(context)
                                    .createShader(rect),
                            child: Text(
                              'LOKARA',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: c.heading,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.8,
                                  ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Offline-first 3D World & Story Studio',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textSecondary),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _MetaPill('v${build.appVersion}'),
                              _MetaPill('Build ${build.androidVersionCode}'),
                              _MetaPill(build.licenceSpdx),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            controller.nativeConnected
                                ? 'Rust Engine Connected · GLES 3.0 Renderer'
                                : 'Host UI Preview · Native Core Not Attached',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: controller.nativeConnected
                                      ? c.success
                                      : c.textMuted,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // LEGAL & FEEDBACK
                    const LokaraSectionTitleBar(title: 'Legal & Support'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _AboutRow(
                            icon: Icons.privacy_tip_outlined,
                            tint: c.success,
                            title: 'Privacy Policy',
                            subtitle: 'On-device storage & zero telemetry',
                            onTap: () => _openPrivacySheet(context),
                          ),
                          _rowDivider(c),
                          _AboutRow(
                            icon: Icons.description_outlined,
                            tint: c.info,
                            title: 'Open Source Licences',
                            subtitle:
                                '${controller.techSpec.dependencyLicences.length} core + Flutter packages',
                            onTap: () => _openLicencesSheet(context),
                          ),
                          _rowDivider(c),
                          _AboutRow(
                            icon: Icons.feedback_outlined,
                            tint: c.warning,
                            title: 'Send Feedback',
                            subtitle: 'Report a bug or suggest a feature',
                            onTap: () => _openFeedbackSheet(context),
                          ),
                        ],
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
  }

  Widget _rowDivider(LokaraColorTokens c) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Divider(height: 1, color: c.divider.withValues(alpha: 0.35)),
  );
}

class _MetaPill extends StatelessWidget {
  const _MetaPill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: c.chipBackground,
        border: Border.all(color: c.chipBorder),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: c.heading,
          fontWeight: FontWeight.w700,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            LokaraThemeIconBadge(icon: icon, tint: tint, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary, fontSize: 11.2),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: c.iconMuted, size: 22),
          ],
        ),
      ),
    );
  }
}

class _OpenSourceLicencesSheet extends StatefulWidget {
  const _OpenSourceLicencesSheet({required this.controller});
  final LokaraStudioController controller;

  @override
  State<_OpenSourceLicencesSheet> createState() =>
      _OpenSourceLicencesSheetState();
}

class _OpenSourceLicencesSheetState extends State<_OpenSourceLicencesSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  List<({String pkg, String text})> _flutterLicences = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadLicences();
  }

  Future<void> _loadLicences() async {
    final collected = <String, StringBuffer>{};
    await for (final entry in LicenseRegistry.licenses) {
      final text = entry.paragraphs.map((p) => p.text).join('\n\n');
      for (final pkg in entry.packages) {
        collected.putIfAbsent(pkg, StringBuffer.new)
          ..writeln(text)
          ..writeln();
      }
    }
    final list =
        collected.entries
            .map((e) => (pkg: e.key, text: e.value.toString().trim()))
            .toList()
          ..sort((a, b) => a.pkg.compareTo(b.pkg));
    if (mounted) {
      setState(() {
        _flutterLicences = list;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final q = _query.trim().toLowerCase();
    final rustDeps = widget.controller.techSpec.dependencyLicences
        .where(
          (d) =>
              q.isEmpty ||
              d.name.toLowerCase().contains(q) ||
              d.spdxLicence.toLowerCase().contains(q),
        )
        .toList();
    final dartPkgs = _flutterLicences
        .where((e) => q.isEmpty || e.pkg.toLowerCase().contains(q))
        .toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          children: [
            Text(
              'Open Source Licences',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Search packages or licences...',
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                children: [
                  const LokaraSectionTitleBar(title: 'Rust & Native Stack'),
                  const SizedBox(height: 6),
                  for (final dep in rustDeps)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: LokaraBevelCard(
                        borderRadius: 14,
                        lipHeight: 2,
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            Text(
                              '${dep.name} (${dep.version})',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: c.heading,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            Text(
                              '${dep.spdxLicence} · ${dep.layer}',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  const LokaraSectionTitleBar(title: 'Flutter Packages'),
                  const SizedBox(height: 6),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else
                    for (final item in dartPkgs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: LokaraBevelCard(
                          borderRadius: 14,
                          lipHeight: 2,
                          padding: const EdgeInsets.all(10),
                          onTap: () => showDialog<void>(
                            context: context,
                            builder: (dCtx) => AlertDialog(
                              title: Text(item.pkg),
                              content: SizedBox(
                                width: double.maxFinite,
                                child: SingleChildScrollView(
                                  child: Text(
                                    item.text,
                                    style: Theme.of(dCtx).textTheme.bodySmall,
                                  ),
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(dCtx).pop(),
                                  child: const Text('Close'),
                                ),
                              ],
                            ),
                          ),
                          child: Text(
                            item.pkg,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            LokaraBevelButton(
              label: 'Close',
              minHeight: 42,
              borderRadius: 12,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _SendFeedbackSheet extends StatefulWidget {
  const _SendFeedbackSheet({required this.controller});
  final LokaraStudioController controller;

  @override
  State<_SendFeedbackSheet> createState() => _SendFeedbackSheetState();
}

class _SendFeedbackSheetState extends State<_SendFeedbackSheet> {
  static const _categories = ['Bug', 'Feature', 'Performance', 'Other'];
  String _category = 'Bug';
  bool _includeDiagnostics = true;
  bool _saving = false;
  final TextEditingController _msgCtrl = TextEditingController();

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool launchEmail}) async {
    final msg = _msgCtrl.text.trim();
    if (msg.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Please enter your feedback first.')),
      );
      return;
    }
    setState(() => _saving = true);
    final savedPath = await widget.controller.saveLocalFeedback(
      category: _category,
      message: msg,
      includeDiagnostics: _includeDiagnostics,
    );
    final subject =
        'LOKARA $_category Feedback (v${widget.controller.buildInfo.appVersion})';
    final body = _includeDiagnostics
        ? '$msg\n\n---\n${widget.controller.buildSanitizedTextReport()}'
        : msg;
    var openedEmail = false;
    if (launchEmail) {
      openedEmail = await LokaraPlatformChannels.openFeedbackEmail(
        subject: subject,
        body: body,
      );
    } else {
      await Clipboard.setData(ClipboardData(text: '$subject\n\n$body'));
    }
    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pop();
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          openedEmail
              ? 'Feedback saved locally and opened in your email app.'
              : savedPath != null
              ? 'Feedback saved locally and copied to clipboard.'
              : 'Feedback copied to clipboard.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        18,
        18,
        18 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Send Feedback',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final cat in _categories)
                  ChoiceChip(
                    label: Text(cat),
                    selected: _category == cat,
                    selectedColor: c.chipSelected,
                    backgroundColor: c.chipBackground,
                    onSelected: (_) => setState(() => _category = cat),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _msgCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Describe the issue, idea, or device behavior...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Attach sanitized diagnostics',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: c.heading),
              ),
              subtitle: Text(
                'File paths are redacted automatically',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textMuted),
              ),
              value: _includeDiagnostics,
              onChanged: (v) => setState(() => _includeDiagnostics = v),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _submit(launchEmail: false),
                    icon: const Icon(Icons.save_alt_rounded, size: 17),
                    label: const Text('Save & Copy'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: LokaraBevelButton(
                    label: _saving ? 'Saving...' : 'Send Email',
                    icon: Icons.send_rounded,
                    minHeight: 42,
                    borderRadius: 12,
                    onPressed: _saving
                        ? () {}
                        : () => _submit(launchEmail: true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
