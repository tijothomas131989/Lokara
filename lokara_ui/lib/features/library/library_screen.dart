import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_gradients.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

enum _LibraryScopeFilter { all, reusable, project, deleted }

class _LibraryAssetItem {
  const _LibraryAssetItem({
    required this.id,
    required this.name,
    required this.fullTitle,
    required this.subtitle,
    required this.meta,
    required this.format,
    required this.size,
    required this.licence,
    required this.usedIn,
    required this.scope,
    required this.img,
  });

  final String id;
  final String name;
  final String fullTitle;
  final String subtitle;
  final String meta;
  final String format;
  final String size;
  final String licence;
  final String usedIn;
  final String scope; // 'Reusable' | 'Project'
  final String img;
}

/// Redesigned LOKARA Library page implementing `Library.dc.html` from the
/// concept archive with 100% live [LokaraColorTokens] support across all 20
/// themes (10 families × Light/Dark), live search/filter/favourite/trash/restore,
/// and zero new image asset bloat.
class LokaraLibraryHubScreen extends StatefulWidget {
  const LokaraLibraryHubScreen({
    super.key,
    required this.controller,
    required this.onOpenWorldEditor,
    required this.onOpenProjects,
    required this.onOpenStudio,
    this.onOpenSettings,
    this.onOpenDiagnostics,
  });

  final LokaraStudioController controller;
  final VoidCallback onOpenWorldEditor;
  final VoidCallback onOpenProjects;
  final VoidCallback onOpenStudio;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenDiagnostics;

  @override
  State<LokaraLibraryHubScreen> createState() => _LokaraLibraryHubScreenState();
}

class _LokaraLibraryHubScreenState extends State<LokaraLibraryHubScreen> {
  static const _seedAssets = <_LibraryAssetItem>[
    _LibraryAssetItem(
      id: 'sky_citadel',
      name: 'Sky Citadel',
      fullTitle: 'Sky Citadel Island',
      subtitle: 'Generated world asset · added 2 days ago',
      meta: 'GLB · 48 MB',
      format: 'GLB',
      size: '48.2 MB',
      licence: 'Original',
      usedIn: '3 projects',
      scope: 'Reusable',
      img: 'assets/concept/home/world_sky_citadel.jpg',
    ),
    _LibraryAssetItem(
      id: 'oak_village',
      name: 'Oak Village',
      fullTitle: 'Oak Village Settlement',
      subtitle: 'Procedural village pack · added 4 days ago',
      meta: 'GLB · 126 MB',
      format: 'GLB',
      size: '126 MB',
      licence: 'Original',
      usedIn: '2 projects',
      scope: 'Project',
      img: 'assets/concept/home/world_oak_village.jpg',
    ),
    _LibraryAssetItem(
      id: 'hooded_hero',
      name: 'Hooded Hero',
      fullTitle: 'Hooded Hero Rig',
      subtitle: 'Rigged traveller character · added 1 week ago',
      meta: 'FBX · 32 MB',
      format: 'FBX',
      size: '32.0 MB',
      licence: 'Original',
      usedIn: '4 projects',
      scope: 'Reusable',
      img: 'assets/concept/create/create_character.jpg',
    ),
  ];

  _LibraryScopeFilter _scopeFilter = _LibraryScopeFilter.all;
  String? _selectedCategory;
  String _searchQuery = '';
  String _previewId = 'sky_citadel';
  final Set<String> _favouriteIds = {
    'sky_citadel',
    'oak_village',
    'hooded_hero',
  };
  final Set<String> _trashedIds = <String>{};
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<_LibraryAssetItem> get _filteredAssets {
    final q = _searchQuery.trim().toLowerCase();
    return _seedAssets.where((a) {
      final isDeleted = _trashedIds.contains(a.id);
      final matchScope = switch (_scopeFilter) {
        _LibraryScopeFilter.all => !isDeleted,
        _LibraryScopeFilter.reusable => !isDeleted && a.scope == 'Reusable',
        _LibraryScopeFilter.project => !isDeleted && a.scope == 'Project',
        _LibraryScopeFilter.deleted => isDeleted,
      };
      if (!matchScope) return false;
      if (q.isEmpty) return true;
      return a.name.toLowerCase().contains(q) ||
          a.fullTitle.toLowerCase().contains(q) ||
          a.format.toLowerCase().contains(q);
    }).toList();
  }

  _LibraryAssetItem get _activePreview {
    return _seedAssets.firstWhere(
      (a) => a.id == _previewId,
      orElse: () => _seedAssets.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeCount =
        (widget.controller.lowMemoryWarningActive ? 1 : 0) +
        widget.controller.issueProjects.length +
        2;

    final filtered = _filteredAssets;
    final preview = _activePreview;
    final isPreviewFav = _favouriteIds.contains(preview.id);
    final deletedCount = 5 + _trashedIds.length;

    final categories = [
      ('My Assets', '64', Icons.folder_outlined, c.warning),
      ('3D Models', '58', Icons.view_in_ar_rounded, c.info),
      ('Materials', '36', Icons.circle_outlined, c.accentLight),
      ('Textures', '41', Icons.grid_on_rounded, c.accent),
      ('Characters', '12', Icons.person_outline_rounded, c.error),
      ('Environments', '17', Icons.terrain_rounded, c.info),
      ('Vegetation', '22', Icons.park_outlined, c.success),
      ('Audio', '19', Icons.music_note_rounded, c.accentLight),
      ('Images', '47', Icons.image_outlined, c.accent),
      ('Videos', '9', Icons.videocam_outlined, c.error),
      ('Imported', '15', Icons.download_rounded, c.warning),
      ('Downloaded', '8', Icons.cloud_download_outlined, c.success),
    ];

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _LibraryHeroHeader(
                showActions: isCompact,
                notificationCount: badgeCount,
                onTapSearch: () => _searchCtrl.clear(),
                onTapNotifications:
                    widget.onOpenDiagnostics ?? widget.onOpenProjects,
                onTapSettings: widget.onOpenSettings ?? widget.onOpenProjects,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // SEARCH BAR + FILTERS ORB
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              color: isDark
                                  ? c.backgroundStart.withValues(alpha: 0.78)
                                  : c.inputBackground,
                              border: Border.all(
                                color: c.cardBorder.withValues(alpha: 0.56),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.search_rounded,
                                  size: 20,
                                  color: c.accentLight,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _searchCtrl,
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 13,
                                    ),
                                    decoration: InputDecoration(
                                      border: InputBorder.none,
                                      isDense: true,
                                      hintText:
                                          'Search assets, models, textures…',
                                      hintStyle: TextStyle(
                                        color: c.textMuted,
                                        fontSize: 13,
                                      ),
                                    ),
                                    onChanged: (v) =>
                                        setState(() => _searchQuery = v),
                                  ),
                                ),
                                if (_searchQuery.isNotEmpty)
                                  GestureDetector(
                                    onTap: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: c.iconMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'Filters',
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _scopeFilter = _LibraryScopeFilter.all;
                                _selectedCategory = null;
                                _searchQuery = '';
                                _searchCtrl.clear();
                              });
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                const SnackBar(
                                  content: Text('Library filters reset'),
                                  duration: Duration(milliseconds: 900),
                                ),
                              );
                            },
                            child: Container(
                              width: 48,
                              height: 48,
                              padding: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LokaraConceptPalette.orbRingGradient(
                                  context,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: gold.withValues(alpha: 0.42),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LokaraGradients.primaryAction(c),
                                ),
                                child: Icon(
                                  Icons.tune_rounded,
                                  size: 20,
                                  color: gold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // 4-UP FILTER TABS WITH BADGES
                    Row(
                      children: [
                        for (final (idx, tab, label, icon, count) in [
                          (
                            0,
                            _LibraryScopeFilter.all,
                            'All',
                            Icons.grid_view_rounded,
                            248 - _trashedIds.length,
                          ),
                          (
                            1,
                            _LibraryScopeFilter.reusable,
                            'Reusable',
                            Icons.autorenew_rounded,
                            182,
                          ),
                          (
                            2,
                            _LibraryScopeFilter.project,
                            'Project',
                            Icons.folder_outlined,
                            66,
                          ),
                          (
                            3,
                            _LibraryScopeFilter.deleted,
                            'Deleted',
                            Icons.delete_outline_rounded,
                            deletedCount,
                          ),
                        ]) ...[
                          if (idx > 0) const SizedBox(width: 7),
                          Expanded(
                            child: _LibraryFilterCard(
                              label: label,
                              icon: icon,
                              count: count,
                              selected: _scopeFilter == tab,
                              onTap: () => setState(() => _scopeFilter = tab),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),

                    // CATEGORIES (4x3)
                    const LokaraSectionTitleBar(title: 'Categories'),
                    const SizedBox(height: 8),
                    for (var row = 0; row < 3; row++) ...[
                      if (row > 0) const SizedBox(height: 7),
                      Row(
                        children: [
                          for (var col = 0; col < 4; col++) ...[
                            if (col > 0) const SizedBox(width: 7),
                            Expanded(
                              child: _CategoryTile(
                                label: categories[row * 4 + col].$1,
                                count: categories[row * 4 + col].$2,
                                icon: categories[row * 4 + col].$3,
                                tint: categories[row * 4 + col].$4,
                                selected:
                                    _selectedCategory ==
                                    categories[row * 4 + col].$1,
                                onTap: () {
                                  final name = categories[row * 4 + col].$1;
                                  setState(
                                    () => _selectedCategory =
                                        _selectedCategory == name ? null : name,
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),

                    // FAVOURITES (star icon + header + 3-up cards)
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Container(
                            height: 2,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(2),
                              gradient: LinearGradient(
                                colors: [gold.withValues(alpha: 0.0), gold],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.star_rounded, size: 17, color: gold),
                        const SizedBox(width: 5),
                        Text(
                          'Favourites',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: c.heading,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: InkWell(
                              onTap: () => setState(
                                () => _scopeFilter = _LibraryScopeFilter.all,
                              ),
                              child: Text(
                                'See all ›',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: c.accentLight,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (filtered.isEmpty)
                      LokaraBevelCard(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'No matching assets in this filter.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.textSecondary),
                        ),
                      )
                    else
                      Row(
                        children: [
                          for (var i = 0; i < 3; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: i < filtered.length
                                  ? _AssetThumbCard(
                                      item: filtered[i],
                                      selected: filtered[i].id == preview.id,
                                      onTap: () => setState(
                                        () => _previewId = filtered[i].id,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    const SizedBox(height: 14),

                    // ASSET PREVIEW
                    const LokaraSectionTitleBar(title: 'Asset Preview'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      lipHeight: 5,
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 108,
                            width: double.infinity,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: Image.asset(
                                    preview.img,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  left: 8,
                                  top: 8,
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(
                                      7,
                                      4,
                                      9,
                                      4,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      color: c.backgroundStart.withValues(
                                        alpha: 0.78,
                                      ),
                                      border: Border.all(
                                        color: LokaraConceptPalette.goldBorder(
                                          context,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.view_in_ar_rounded,
                                          size: 13,
                                          color: gold,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '3D Preview',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color:
                                                    LokaraConceptPalette.goldHighlight(
                                                      context,
                                                    ),
                                                fontWeight: FontWeight.w700,
                                                fontSize: 10.5,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 8,
                                  top: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      color: c.backgroundStart.withValues(
                                        alpha: 0.78,
                                      ),
                                      border: Border.all(
                                        color: c.accentLight.withValues(
                                          alpha: 0.65,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      preview.scope,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: c.accentLight,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 10.5,
                                          ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 8,
                                  bottom: 8,
                                  child: GestureDetector(
                                    onTap: widget.onOpenWorldEditor,
                                    child: Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: c.backgroundStart.withValues(
                                          alpha: 0.78,
                                        ),
                                        border: Border.all(
                                          color: gold,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.refresh_rounded,
                                        size: 16,
                                        color: gold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            preview.fullTitle,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            preview.subtitle,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: c.textSecondary,
                                  fontSize: 11.2,
                                ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              for (final (idx, k, v) in [
                                (0, 'Format', preview.format),
                                (1, 'Size', preview.size),
                                (2, 'Licence', preview.licence),
                                (3, 'Used in', preview.usedIn),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      color: c.backgroundStart.withValues(
                                        alpha: isDark ? 0.48 : 0.08,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          k,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: c.textMuted,
                                                fontSize: 10,
                                              ),
                                        ),
                                        const SizedBox(height: 3),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            v,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 11.8,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: LokaraBevelButton(
                                  label: 'Add to Project',
                                  icon: Icons.add_rounded,
                                  minHeight: 46,
                                  borderRadius: 15,
                                  onPressed: () {
                                    ScaffoldMessenger.maybeOf(
                                      context,
                                    )?.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Added ${preview.name} to ${widget.controller.activeProject.title}',
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: 'Favourite',
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      if (!_favouriteIds.add(preview.id)) {
                                        _favouriteIds.remove(preview.id);
                                      }
                                    });
                                  },
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(15),
                                      color: c.backgroundStart.withValues(
                                        alpha: isDark ? 0.56 : 0.10,
                                      ),
                                      border: Border.all(
                                        color: gold,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Icon(
                                      isPreviewFav
                                          ? Icons.star_rounded
                                          : Icons.star_outline_rounded,
                                      color: gold,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: 'Move to trash',
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() => _trashedIds.add(preview.id));
                                    ScaffoldMessenger.maybeOf(
                                      context,
                                    )?.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Moved ${preview.name} to Recently Deleted',
                                        ),
                                      ),
                                    );
                                  },
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(15),
                                      color: c.backgroundStart.withValues(
                                        alpha: isDark ? 0.56 : 0.10,
                                      ),
                                      border: Border.all(
                                        color: c.cardBorder.withValues(
                                          alpha: 0.65,
                                        ),
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.delete_outline_rounded,
                                      color: c.textSecondary,
                                      size: 21,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // STORAGE AND TRASH
                    const LokaraSectionTitleBar(title: 'Storage and Trash'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      lipHeight: 5,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      child: Column(
                        children: [
                          RichText(
                            textAlign: TextAlign.center,
                            text: TextSpan(
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(color: c.heading, fontSize: 13),
                              children: [
                                const TextSpan(
                                  text: 'Library 7.4 GB ',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                TextSpan(
                                  text: 'of 64 GB',
                                  style: TextStyle(
                                    color: c.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: Container(
                              height: 10,
                              color: c.backgroundStart.withValues(
                                alpha: isDark ? 0.65 : 0.14,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 8,
                                    child: Container(color: c.info),
                                  ),
                                  const SizedBox(width: 2),
                                  Expanded(
                                    flex: 4,
                                    child: Container(color: c.warning),
                                  ),
                                  const Spacer(flex: 88),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 14,
                            runSpacing: 4,
                            children: [
                              _LegendDot(
                                color: c.info,
                                label: 'Reusable 5.1 GB',
                              ),
                              _LegendDot(
                                color: c.warning,
                                label: 'Project 2.3 GB',
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Divider(
                            height: 1,
                            color: c.divider.withValues(alpha: 0.55),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(13),
                                  color: c.error.withValues(alpha: 0.85),
                                ),
                                child: Icon(
                                  Icons.delete_outline_rounded,
                                  color: c.textOnAccent,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  children: [
                                    Text(
                                      'Recently Deleted',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                            color: c.heading,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$deletedCount items · kept for 30 days',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: c.textSecondary,
                                            fontSize: 11,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 96,
                                child: LokaraBevelButton(
                                  label: 'Restore',
                                  icon: Icons.restore_rounded,
                                  minHeight: 44,
                                  borderRadius: 15,
                                  onPressed: () {
                                    setState(() => _trashedIds.clear());
                                    ScaffoldMessenger.maybeOf(context)
                                        ?.showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Restored deleted library items',
                                            ),
                                          ),
                                        );
                                  },
                                ),
                              ),
                            ],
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
}

class _LibraryHeroHeader extends StatelessWidget {
  const _LibraryHeroHeader({
    required this.showActions,
    required this.notificationCount,
    required this.onTapSearch,
    required this.onTapNotifications,
    required this.onTapSettings,
  });

  final bool showActions;
  final int notificationCount;
  final VoidCallback onTapSearch;
  final VoidCallback onTapNotifications;
  final VoidCallback onTapSettings;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    final gold = LokaraConceptPalette.goldMid(context);

    return SizedBox(
      height: 158 + topInset,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.62, 1.0],
              colors: [
                c.backgroundStart,
                c.backgroundStart,
                c.backgroundStart.withValues(alpha: 0.0),
              ],
            ).createShader(rect),
            child: Image.asset(
              'assets/concept/home/hero_bg.jpg',
              fit: BoxFit.cover,
              alignment: const Alignment(1.0, -0.08),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.45, 0.78],
                colors: [
                  c.backgroundStart.withValues(alpha: isDark ? 0.88 : 0.92),
                  c.backgroundStart.withValues(alpha: isDark ? 0.50 : 0.58),
                  c.backgroundStart.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          Positioned(
            left: 6,
            top: topInset + 2,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'assets/icons/lokara_icon.png',
                width: 78,
                height: 78,
                fit: BoxFit.cover,
                semanticLabel: 'LOKARA logo',
              ),
            ),
          ),
          if (showActions)
            Positioned(
              right: 12,
              top: topInset + 10,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: 'Clear search',
                    child: GestureDetector(
                      onTap: onTapSearch,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: c.hudGlassSurface.withValues(
                            alpha: isDark ? 0.72 : 0.90,
                          ),
                          border: Border.all(
                            color: c.hudGlassBorder.withValues(alpha: 0.65),
                          ),
                        ),
                        child: Icon(
                          Icons.search_rounded,
                          size: 20,
                          color: c.hudGlassText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  LokaraConceptHeroTopButtons(
                    notificationCount: notificationCount,
                    onTapNotifications: onTapNotifications,
                    onTapProfileSettings: onTapSettings,
                  ),
                ],
              ),
            ),
          Positioned(
            left: 14,
            top: topInset + 90,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.grid_view_rounded,
                  size: 31,
                  color: gold,
                  shadows: [
                    Shadow(color: gold.withValues(alpha: 0.55), blurRadius: 10),
                  ],
                ),
                const SizedBox(width: 8),
                ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (rect) =>
                      LokaraConceptPalette.wordmarkGradient(context)
                          .createShader(rect),
                  child: Text(
                    'Library',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: 29,
                      height: 1.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: c.heading,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 15,
            top: topInset + 128,
            child: Text(
              'Assets, models, materials and more',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: c.textPrimary.withValues(alpha: 0.90),
                fontWeight: FontWeight.w500,
                fontSize: 12.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryFilterCard extends StatelessWidget {
  const _LibraryFilterCard({
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        LokaraBevelCard(
          highlight: selected,
          borderRadius: 18,
          borderWidth: selected ? 1.5 : 1.0,
          customBorderColor: selected ? gold : null,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          onTap: onTap,
          semanticLabel: '$label ($count)',
          child: SizedBox(
            width: double.infinity,
            height: 42,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: selected ? gold : c.iconSecondary),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected ? c.heading : c.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: -3,
          child: Container(
            constraints: const BoxConstraints(minWidth: 21, minHeight: 21),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: selected
                  ? LokaraConceptPalette.orbRingGradient(context)
                  : LokaraGradients.primaryAction(c),
              border: Border.all(color: c.backgroundStart, width: 1),
            ),
            alignment: Alignment.center,
            child: Text(
              '$count',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected ? c.backgroundStart : c.primaryActionIcon,
                fontWeight: FontWeight.w800,
                fontSize: 10.2,
                height: 1.0,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.label,
    required this.count,
    required this.icon,
    required this.tint,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String count;
  final IconData icon;
  final Color tint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return LokaraBevelCard(
      highlight: selected,
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
      onTap: onTap,
      semanticLabel: '$label ($count)',
      child: SizedBox(
        height: 68,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(tint, c.heading, 0.25)!,
                    Color.lerp(tint, c.backgroundStart, 0.20)!,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: c.cardShadow.withValues(alpha: 0.42),
                    offset: const Offset(0, 3),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: Icon(icon, size: 18, color: c.textOnAccent),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: c.heading,
                  fontWeight: FontWeight.w600,
                  fontSize: 10.6,
                ),
              ),
            ),
            Text(
              count,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textMuted, fontSize: 9.8, height: 1.1),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssetThumbCard extends StatelessWidget {
  const _AssetThumbCard({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _LibraryAssetItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isReusable = item.scope == 'Reusable';
    final scopeColor = isReusable ? c.info : c.warning;
    return LokaraBevelCard(
      highlight: selected,
      borderRadius: 18,
      padding: const EdgeInsets.fromLTRB(5, 5, 5, 9),
      onTap: onTap,
      semanticLabel: '${item.name}, ${item.meta}, ${item.scope}',
      child: Column(
        children: [
          SizedBox(
            height: 66,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(item.img, fit: BoxFit.cover),
                ),
                Positioned(
                  left: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      color: c.backgroundStart.withValues(alpha: 0.78),
                      border: Border.all(
                        color: scopeColor.withValues(alpha: 0.75),
                      ),
                    ),
                    child: Text(
                      item.scope,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scopeColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 8.8,
                        height: 1.0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.name,
              maxLines: 1,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: c.heading,
                fontWeight: FontWeight.w700,
                fontSize: 11.6,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.meta,
              maxLines: 1,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textSecondary, fontSize: 10.2),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: c.textSecondary, fontSize: 11),
        ),
      ],
    );
  }
}
