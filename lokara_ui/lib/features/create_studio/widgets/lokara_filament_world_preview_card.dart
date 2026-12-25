import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/bridge/lokara_platform_channels.dart';
import '../../../core/design_system/theme/lokara_color_tokens.dart';
import '../../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../../core/pipelines/lokara_world_gen_models.dart';

/// Interactive zero-copy Google Filament 1.82.0 PBR 3D World preview card.
///
/// Used both during the sequential world build (right after Rust exports `scene/world.glb`
/// so Layer 3 can capture a real `plates/key_vista.png` from the live scene) and on the
/// Final Review screen with smooth drag-to-orbit and zoom controls.
class LokaraFilamentWorldPreviewCard extends StatefulWidget {
  const LokaraFilamentWorldPreviewCard({
    super.key,
    required this.glbPath,
    required this.theme,
    required this.environmentMood,
    required this.sunElevationDeg,
    required this.fogDensity,
    this.height = 220,
    this.onAttached,
  });

  final String glbPath;
  final LokaraWorldTheme theme;
  final String environmentMood;
  final double sunElevationDeg;
  final double fogDensity;
  final double height;
  final VoidCallback? onAttached;

  @override
  State<LokaraFilamentWorldPreviewCard> createState() =>
      LokaraFilamentWorldPreviewCardState();
}

class LokaraFilamentWorldPreviewCardState
    extends State<LokaraFilamentWorldPreviewCard> {
  int? _textureId;
  bool _loading = true;
  bool _glbLoaded = false;
  String _rendererLabel = 'Initializing 3D...';
  String? _statusNote;
  double _yaw = 0.58;
  double _pitch = 0.38;
  double _distance = 72.0;
  double _targetX = 0.0;
  double _targetY = 3.5;
  double _targetZ = 0.0;
  Completer<bool> _readyCompleter = Completer<bool>();

  @override
  void initState() {
    super.initState();
    unawaited(_attachAndLoad());
  }

  @override
  void didUpdateWidget(covariant LokaraFilamentWorldPreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.glbPath != widget.glbPath) {
      unawaited(_reloadGlb());
    }
  }

  Future<void> _attachAndLoad() async {
    final texId = await LokaraPlatformChannels.attachFilamentSurface(
      width: 960,
      height: 540,
    );
    if (!mounted) {
      if (!_readyCompleter.isCompleted) _readyCompleter.complete(false);
      return;
    }
    if (texId == null) {
      setState(() {
        _loading = false;
        _rendererLabel = 'Desktop Preview';
        _statusNote = '3D GLB exported — open on Android arm64 to view live Google Filament PBR.';
      });
      if (!_readyCompleter.isCompleted) _readyCompleter.complete(false);
      widget.onAttached?.call();
      return;
    }
    setState(() => _textureId = texId);
    await _reloadGlb();
    widget.onAttached?.call();
  }

  Future<void> _reloadGlb() async {
    if (_textureId == null) return;
    if (_readyCompleter.isCompleted) {
      _readyCompleter = Completer<bool>();
    }
    setState(() => _loading = true);
    await LokaraPlatformChannels.applyWorldPbrBundle(
      themeId: widget.theme.id,
      environmentMood: widget.environmentMood,
      sunElevationDeg: widget.sunElevationDeg,
      fogDensity: widget.fogDensity,
      toneMapping: widget.theme.defaultToneMapping,
      shadowsEnabled: true,
    );
    final fileExists =
        widget.glbPath.isNotEmpty && File(widget.glbPath).existsSync();
    var ok = false;
    if (fileExists) {
      final res = await LokaraPlatformChannels.loadGlbAssetDetailed(
        widget.glbPath,
      );
      ok = res?['ok'] == true;
      final orbit = res?['recommendedOrbit'];
      if (orbit is Map) {
        _targetX = (orbit['targetX'] as num?)?.toDouble() ?? _targetX;
        _targetY = (orbit['targetY'] as num?)?.toDouble() ?? _targetY;
        _targetZ = (orbit['targetZ'] as num?)?.toDouble() ?? _targetZ;
        _distance = ((orbit['distance'] as num?)?.toDouble() ?? _distance)
            .clamp(12.0, 155.0);
        _yaw = (orbit['yaw'] as num?)?.toDouble() ?? _yaw;
        _pitch = ((orbit['pitch'] as num?)?.toDouble() ?? _pitch).clamp(
          0.10,
          1.38,
        );
      }
    }
    await LokaraPlatformChannels.updateOrbit(
      yawRad: _yaw,
      pitchRad: _pitch,
      distanceMeters: _distance,
      targetX: _targetX,
      targetY: _targetY,
      targetZ: _targetZ,
    );
    final probe = await LokaraPlatformChannels.probeFilamentStatus();
    if (!mounted) {
      if (!_readyCompleter.isCompleted) _readyCompleter.complete(false);
      return;
    }
    final activeBackend = probe?['activeRenderer']?.toString() ?? 'gles30';
    setState(() {
      _loading = false;
      _glbLoaded = ok;
      _rendererLabel = activeBackend.startsWith('filament')
          ? 'Filament 1.82.0 PBR'
          : 'GLES30 Fallback';
      _statusNote = ok
          ? 'Drag to orbit · tap + / − to zoom'
          : (fileExists
                ? 'Filament fallback active — GPU could not attach GLB shader.'
                : 'Waiting for world.glb export...');
    });
    if (!_readyCompleter.isCompleted) _readyCompleter.complete(ok);
  }

  /// Waits for `world.glb` to finish loading (bounded to 6s), lets Filament render
  /// warm-up frames, then captures the real establishing vista PNG to [outputPath].
  Future<bool> captureSnapshot(String outputPath) async {
    try {
      await _readyCompleter.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () => false,
      );
    } catch (_) {}
    if (_textureId == null || !mounted) return false;
    // Allow shaders, PCF shadows & skybox to settle before readPixels.
    await Future<void>.delayed(const Duration(milliseconds: 360));
    return LokaraPlatformChannels.captureViewportSnapshot(outputPath);
  }

  void _nudgeZoom(double delta) {
    setState(() {
      _distance = (_distance + delta).clamp(14.0, 155.0);
    });
    unawaited(
      LokaraPlatformChannels.updateOrbit(
        yawRad: _yaw,
        pitchRad: _pitch,
        distanceMeters: _distance,
        targetX: _targetX,
        targetY: _targetY,
        targetZ: _targetZ,
      ),
    );
  }

  @override
  void dispose() {
    final ownedTex = _textureId;
    if (ownedTex != null) {
      unawaited(
        LokaraPlatformChannels.disposeFilamentSurface(textureId: ownedTex),
      );
    }
    if (!_readyCompleter.isCompleted) _readyCompleter.complete(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);

    return LokaraBevelCard(
      highlight: true,
      borderRadius: 20,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: widget.height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(color: c.inputBackground),
                  if (_textureId != null)
                    GestureDetector(
                      onPanUpdate: (d) {
                        setState(() {
                          _yaw -= d.delta.dx * 0.008;
                          _pitch = (_pitch + d.delta.dy * 0.006).clamp(
                            0.10,
                            1.38,
                          );
                        });
                        unawaited(
                          LokaraPlatformChannels.updateOrbit(
                            yawRad: _yaw,
                            pitchRad: _pitch,
                            distanceMeters: _distance,
                            targetX: _targetX,
                            targetY: _targetY,
                            targetZ: _targetZ,
                          ),
                        );
                      },
                      child: Texture(textureId: _textureId!),
                    )
                  else
                    Center(
                      child: Icon(
                        Icons.public_rounded,
                        size: 48,
                        color: c.textMuted.withValues(alpha: 0.45),
                      ),
                    ),
                  if (_loading)
                    Container(
                      color: c.inputBackground.withValues(alpha: 0.55),
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: gold,
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.elevatedSurfaceMiddle.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: (_glbLoaded ? c.success : c.warning)
                              .withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _glbLoaded
                                ? Icons.view_in_ar_rounded
                                : Icons.layers_outlined,
                            size: 12,
                            color: _glbLoaded ? c.success : c.warning,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _rendererLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: c.heading,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_textureId != null)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Row(
                        children: [
                          _zoomBtn(
                            context,
                            Icons.add_rounded,
                            () => _nudgeZoom(-10),
                          ),
                          const SizedBox(width: 6),
                          _zoomBtn(
                            context,
                            Icons.remove_rounded,
                            () => _nudgeZoom(10),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_statusNote != null) ...[
            const SizedBox(height: 6),
            Text(
              _statusNote!,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: c.textMuted, fontSize: 10.2),
            ),
          ],
        ],
      ),
    );
  }

  Widget _zoomBtn(BuildContext context, IconData icon, VoidCallback onTap) {
    final c = LokaraColors.of(context);
    return Material(
      color: c.elevatedSurfaceMiddle.withValues(alpha: 0.86),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 16, color: c.heading),
        ),
      ),
    );
  }
}
