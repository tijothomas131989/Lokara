import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 10 (`CharacterStudio.dc.html`) — 20-theme Character Studio built
/// strictly from [LokaraColorTokens], `LokaraAppEmblem`, and
/// `LokaraThemeIconBadge` with zero hardcoded colors and zero new image assets.
class CharacterStudioScreen extends StatefulWidget {
  const CharacterStudioScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
    this.onOpenWorldEditor,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenWorldEditor;

  @override
  State<CharacterStudioScreen> createState() => _CharacterStudioScreenState();
}

class _CastMember {
  const _CastMember({
    required this.name,
    required this.species,
    required this.rigLabel,
    required this.initial,
  });

  final String name;
  final String species;
  final String rigLabel;
  final String initial;
}

class _CharacterStudioScreenState extends State<CharacterStudioScreen> {
  final List<_CastMember> _cast = [
    const _CastMember(
      name: 'Noah',
      species: 'Human',
      rigLabel: '54 bones · auto-rigged',
      initial: 'N',
    ),
    const _CastMember(
      name: 'Naamah',
      species: 'Human',
      rigLabel: '54 bones · auto-rigged',
      initial: 'N',
    ),
    const _CastMember(
      name: 'Shem',
      species: 'Human',
      rigLabel: '54 bones · auto-rigged',
      initial: 'S',
    ),
    const _CastMember(
      name: 'Japheth',
      species: 'Human',
      rigLabel: '54 bones · auto-rigged',
      initial: 'J',
    ),
    const _CastMember(
      name: 'Lion',
      species: 'Quadruped',
      rigLabel: '42 bones · quadruped rig',
      initial: 'L',
    ),
  ];

  int _selectedCastIdx = 0;
  String _viewAngle = 'Front';
  int _skinToneIdx = 2;
  String _hairStyle = 'Short';
  double _heightM = 1.82;
  double _buildPct = 55.0;
  double _ageYrs = 38.0;
  String _selectedSlot = 'Torso';
  String _selectedMaterial = 'Cloth';
  String _activeClip = 'Idle';

  static const _slotMeta = <(String, String, String, IconData)>[
    ('Head', 'Hood', 'Traveler Hood', Icons.face_retouching_natural_rounded),
    ('Torso', 'Cloak', 'Hooded Cloak', Icons.checkroom_rounded),
    ('Hands', 'Gloves', 'Work Gloves', Icons.back_hand_outlined),
    ('Feet', 'Boots', 'Trail Boots', Icons.hiking_rounded),
  ];

  static const _clips = <(String, String, IconData)>[
    ('Idle', 'Loop', Icons.accessibility_new_rounded),
    ('Walk', '1.2 s', Icons.directions_walk_rounded),
    ('Run', '0.8 s', Icons.directions_run_rounded),
    ('Wave', '1.6 s', Icons.waving_hand_outlined),
    ('Look Around', '3.0 s', Icons.visibility_outlined),
    ('Build', '2.0 s', Icons.handyman_outlined),
  ];

  _CastMember get _activeMember => _cast[_selectedCastIdx];

  Future<void> _addCastMember() async {
    final textCtrl = TextEditingController();
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final dc = LokaraColors.of(ctx);
        return AlertDialog(
          backgroundColor: dc.elevatedSurfaceMiddle,
          title: Text('New Character', style: TextStyle(color: dc.heading)),
          content: TextField(
            controller: textCtrl,
            autofocus: true,
            style: TextStyle(color: dc.textPrimary),
            decoration: const InputDecoration(
              labelText: 'Character name',
              hintText: 'e.g. Ham',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    textCtrl.dispose();
    if (!mounted || nextName == null || nextName.isEmpty) return;
    setState(() {
      _cast.add(
        _CastMember(
          name: nextName,
          species: 'Human',
          rigLabel: '54 bones · auto-rigged',
          initial: nextName.characters.first.toUpperCase(),
        ),
      );
      _selectedCastIdx = _cast.length - 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);
    final member = _activeMember;
    final skinTones = [
      Color.lerp(c.heading, c.warning, 0.25)!,
      Color.lerp(c.heading, c.warning, 0.45)!,
      Color.lerp(c.warning, c.backgroundStart, 0.16)!,
      Color.lerp(c.warning, c.backgroundStart, 0.42)!,
      Color.lerp(c.warning, c.backgroundStart, 0.68)!,
    ];
    final activeSlot = _slotMeta.firstWhere(
      (s) => s.$1 == _selectedSlot,
      orElse: () => _slotMeta[1],
    );

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _CharacterStudioHeroHeader(
                onBack: widget.onBack,
                onOpenSettings: widget.onOpenSettings,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // PREVIEW STAGE
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: SizedBox(
                        height: 226,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(21),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Transform.scale(
                                scale: _viewAngle == 'Side' ? 1.12 : 1.0,
                                child: Transform.flip(
                                  flipX: _viewAngle == 'Back',
                                  child: Image.asset(
                                    'assets/concept/create/create_character.jpg',
                                    fit: BoxFit.cover,
                                    alignment: const Alignment(0, -0.22),
                                  ),
                                ),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: const [0.0, 0.45, 1.0],
                                    colors: [
                                      c.backgroundStart.withValues(alpha: 0.64),
                                      c.backgroundStart.withValues(alpha: 0.0),
                                      c.backgroundStart.withValues(alpha: 0.84),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 10,
                                right: 10,
                                top: 10,
                                child: Row(
                                  children: [
                                    _StageBadge(
                                      label:
                                          '${member.name} · ${member.species}',
                                      tint: gold,
                                    ),
                                    const Spacer(),
                                    _StageBadge(
                                      label: 'Rig ready',
                                      tint: c.success,
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 12,
                                right: 12,
                                bottom: 10,
                                child: Row(
                                  children: [
                                    for (final (idx, angle) in [
                                      (0, 'Front'),
                                      (1, 'Side'),
                                      (2, 'Back'),
                                    ]) ...[
                                      if (idx > 0) const SizedBox(width: 7),
                                      Expanded(
                                        child: _PillOption(
                                          label: angle,
                                          selected: _viewAngle == angle,
                                          onTap: () => setState(
                                            () => _viewAngle = angle,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // PROJECT CAST
                    const LokaraSectionTitleBar(title: 'Project Cast'),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 82,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (var i = 0; i < _cast.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            SizedBox(
                              width: 74,
                              child: LokaraBevelCard(
                                borderRadius: 16,
                                lipHeight: 3,
                                goldTrim: i == _selectedCastIdx,
                                customBorderColor: i == _selectedCastIdx
                                    ? gold
                                    : null,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 8,
                                ),
                                onTap: () =>
                                    setState(() => _selectedCastIdx = i),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    LokaraThemeIconBadge(
                                      icon: _cast[i].species == 'Quadruped'
                                          ? Icons.pets_rounded
                                          : Icons.person_rounded,
                                      tint: i == _selectedCastIdx
                                          ? gold
                                          : c.info,
                                      size: 32,
                                      circular: true,
                                    ),
                                    const SizedBox(height: 4),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        _cast[i].name,
                                        maxLines: 1,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 10.6,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 74,
                            child: LokaraBevelCard(
                              borderRadius: 16,
                              lipHeight: 3,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                              onTap: _addCastMember,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  LokaraThemeIconBadge(
                                    icon: Icons.add_rounded,
                                    tint: c.accentLight,
                                    size: 32,
                                    circular: true,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'New',
                                    maxLines: 1,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: c.heading,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 10.6,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // APPEARANCE
                    const LokaraSectionTitleBar(title: 'Appearance'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Skin Tone',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (var i = 0; i < skinTones.length; i++) ...[
                                if (i > 0) const SizedBox(width: 10),
                                GestureDetector(
                                  onTap: () => setState(() => _skinToneIdx = i),
                                  child: Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: skinTones[i],
                                      border: Border.all(
                                        color: i == _skinToneIdx
                                            ? gold
                                            : c.cardBorder.withValues(
                                                alpha: 0.45,
                                              ),
                                        width: i == _skinToneIdx ? 2.5 : 1.0,
                                      ),
                                    ),
                                    child: i == _skinToneIdx
                                        ? Icon(
                                            Icons.check_rounded,
                                            size: 16,
                                            color: c.backgroundStart,
                                          )
                                        : null,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Hair',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, style) in [
                                (0, 'Short'),
                                (1, 'Long'),
                                (2, 'Tied'),
                                (3, 'Bald'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _PillOption(
                                    label: style,
                                    selected: _hairStyle == style,
                                    onTap: () =>
                                        setState(() => _hairStyle = style),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Body Proportions',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 4),
                          _PropSlider(
                            label: 'Height',
                            valueLabel: '${_heightM.toStringAsFixed(2)} m',
                            value: _heightM,
                            min: 1.2,
                            max: 2.2,
                            onChanged: (v) => setState(() => _heightM = v),
                          ),
                          _PropSlider(
                            label: 'Build',
                            valueLabel: '${_buildPct.round()} %',
                            value: _buildPct,
                            min: 0,
                            max: 100,
                            onChanged: (v) => setState(() => _buildPct = v),
                          ),
                          _PropSlider(
                            label: 'Age',
                            valueLabel: '${_ageYrs.round()} yrs',
                            value: _ageYrs,
                            min: 8,
                            max: 90,
                            onChanged: (v) => setState(() => _ageYrs = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // CLOTHING AND MATERIALS
                    const LokaraSectionTitleBar(
                      title: 'Clothing and Materials',
                    ),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              for (var i = 0; i < _slotMeta.length; i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: LokaraBevelCard(
                                    borderRadius: 14,
                                    lipHeight: 2,
                                    goldTrim: _slotMeta[i].$1 == _selectedSlot,
                                    customBorderColor:
                                        _slotMeta[i].$1 == _selectedSlot
                                        ? gold
                                        : null,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                      vertical: 7,
                                    ),
                                    onTap: () => setState(
                                      () => _selectedSlot = _slotMeta[i].$1,
                                    ),
                                    child: Column(
                                      children: [
                                        LokaraThemeIconBadge(
                                          icon: _slotMeta[i].$4,
                                          tint: _slotMeta[i].$1 == _selectedSlot
                                              ? gold
                                              : c.info,
                                          size: 28,
                                        ),
                                        const SizedBox(height: 4),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            _slotMeta[i].$1,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 10.4,
                                                ),
                                          ),
                                        ),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            _slotMeta[i].$2,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: c.textMuted,
                                                  fontSize: 9.8,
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
                                child: Text(
                                  '${activeSlot.$1} · ${activeSlot.$3}',
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ),
                              _StageBadge(label: 'Equipped', tint: c.success),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (final (idx, mat) in [
                                (0, 'Cloth'),
                                (1, 'Leather'),
                                (2, 'Metal'),
                                (3, 'Fur'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _PillOption(
                                    label: mat,
                                    selected: _selectedMaterial == mat,
                                    onTap: () =>
                                        setState(() => _selectedMaterial = mat),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // RIG AND ANIMATION
                    const LokaraSectionTitleBar(title: 'Rig and Animation'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              LokaraThemeIconBadge(
                                icon: Icons.accessibility_new_rounded,
                                tint: c.accentLight,
                                size: 36,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      member.species == 'Quadruped'
                                          ? 'Quadruped rig'
                                          : 'Humanoid rig',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color: c.heading,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      member.rigLabel,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: c.textMuted,
                                            fontSize: 11,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              _StageBadge(label: 'Ready', tint: c.success),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (var row = 0; row < 2; row++) ...[
                            if (row > 0) const SizedBox(height: 7),
                            Row(
                              children: [
                                for (var col = 0; col < 3; col++) ...[
                                  if (col > 0) const SizedBox(width: 7),
                                  Expanded(
                                    child: Builder(
                                      builder: (_) {
                                        final clip = _clips[row * 3 + col];
                                        final playing = clip.$1 == _activeClip;
                                        return LokaraBevelCard(
                                          borderRadius: 14,
                                          lipHeight: 2,
                                          goldTrim: playing,
                                          customBorderColor: playing
                                              ? gold
                                              : null,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 8,
                                          ),
                                          onTap: () => setState(
                                            () => _activeClip = clip.$1,
                                          ),
                                          child: Column(
                                            children: [
                                              Icon(
                                                clip.$3,
                                                size: 18,
                                                color: playing
                                                    ? gold
                                                    : c.accentLight,
                                              ),
                                              const SizedBox(height: 4),
                                              FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  clip.$1,
                                                  maxLines: 1,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color: c.heading,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 10.6,
                                                      ),
                                                ),
                                              ),
                                              Text(
                                                playing ? 'Playing' : clip.$2,
                                                maxLines: 1,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: playing
                                                          ? c.success
                                                          : c.textMuted,
                                                      fontSize: 9.8,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ACTION BUTTONS
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              foregroundColor: c.heading,
                              side: BorderSide(color: gold),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            onPressed: () {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Added "${member.name}" to active scene.',
                                  ),
                                ),
                              );
                              widget.onOpenWorldEditor?.call();
                            },
                            icon: Icon(
                              Icons.add_circle_outline_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Add to Scene'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Save Character',
                            icon: Icons.save_rounded,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: () {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Saved "${member.name}" ($_hairStyle · $_selectedMaterial · ${_heightM.toStringAsFixed(2)} m).',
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
      ),
    );
  }
}

class _CharacterStudioHeroHeader extends StatelessWidget {
  const _CharacterStudioHeroHeader({this.onBack, this.onOpenSettings});

  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;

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
              alignment: const Alignment(0.92, -0.22),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.45, 0.80],
                colors: [
                  c.backgroundStart.withValues(alpha: isDark ? 0.88 : 0.92),
                  c.backgroundStart.withValues(alpha: isDark ? 0.50 : 0.58),
                  c.backgroundStart.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          if (onBack != null)
            Positioned(
              left: 12,
              top: topInset + 10,
              child: Tooltip(
                message: 'Back',
                child: GestureDetector(
                  onTap: onBack,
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
                      Icons.chevron_left_rounded,
                      size: 26,
                      color: c.hudGlassText,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: onBack != null ? 64 : 8,
            top: topInset + 2,
            child: const LokaraAppEmblem(size: 74),
          ),
          if (onOpenSettings != null)
            Positioned(
              right: 12,
              top: topInset + 10,
              child: Tooltip(
                message: 'Settings',
                child: GestureDetector(
                  onTap: onOpenSettings,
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
                      Icons.tune_rounded,
                      size: 21,
                      color: c.hudGlassText,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 14,
            right: 14,
            top: topInset + 88,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.accessibility_new_rounded,
                  size: 31,
                  color: gold,
                  shadows: [
                    Shadow(color: gold.withValues(alpha: 0.55), blurRadius: 10),
                  ],
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (rect) =>
                          LokaraConceptPalette.wordmarkGradient(context)
                              .createShader(rect),
                      child: Text(
                        'Character Studio',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontSize: 27,
                              height: 1.0,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: c.heading,
                            ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 15,
            right: 14,
            top: topInset + 126,
            child: Text(
              'Create, dress and animate characters',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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

class _StageBadge extends StatelessWidget {
  const _StageBadge({required this.label, required this.tint});

  final String label;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        color: c.backgroundStart.withValues(alpha: 0.72),
        border: Border.all(color: tint.withValues(alpha: 0.70)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: tint,
          fontWeight: FontWeight.w700,
          fontSize: 10.4,
        ),
      ),
    );
  }
}

class _PillOption extends StatelessWidget {
  const _PillOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11),
          gradient: selected
              ? LokaraConceptPalette.orbRingGradient(context)
              : null,
          color: selected ? null : c.backgroundStart.withValues(alpha: 0.56),
          border: Border.all(
            color: selected ? gold : c.cardBorder.withValues(alpha: 0.42),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: selected ? c.backgroundStart : c.heading,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ),
      ),
    );
  }
}

class _PropSlider extends StatelessWidget {
  const _PropSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              valueLabel,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            activeTrackColor: c.warning,
            inactiveTrackColor: c.cardBorder.withValues(alpha: 0.35),
            thumbColor: c.heading,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
