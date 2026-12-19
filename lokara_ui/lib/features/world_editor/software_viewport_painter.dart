import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/design_system/theme/lokara_color_tokens.dart';

/// Pure-Dart 3D mesh buffer used by the cross-platform software preview rasterizer
/// (laptop, desktop, web, and Android fallback when native GLES3/Filament Texture is absent).
class LokaraPreviewMesh {
  const LokaraPreviewMesh({
    required this.positions,
    required this.colors,
    required this.indices,
  });

  /// Flat `[x0, y0, z0, x1, y1, z1, ...]` vertices in metres (`+Y` up).
  final List<double> positions;

  /// Flat `[r0, g0, b0, ...]` linear RGB values in `[0.0..1.0]`.
  final List<double> colors;

  /// Triangle list indices (`length % 3 == 0`).
  final List<int> indices;

  int get vertexCount => positions.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;

  /// Builds a deterministic miniature Mountain Valley + golden marker cube when
  /// Rust FFI (`lokara_get_probe_mesh`) is unavailable on pure-Dart/Web hosts.
  factory LokaraPreviewMesh.generateFallbackValley(
    int seed, {
    int subdivisions = 16,
    double sizeM = 28.0,
  }) {
    final sx = subdivisions.clamp(4, 24);
    final phaseX = (seed & 0xFFFF) * 0.017;
    final phaseZ = ((seed >> 16) & 0xFFFF) * 0.019;

    double sampleH(double x, double z) {
      final nx = x / (sizeM * 0.5);
      final nz = z / (sizeM * 0.5);
      final valley = (nx * nx) * 5.2;
      final ridge =
          math.sin(nx * 2.6 + phaseX) * math.cos(nz * 2.4 + phaseZ) * 2.6;
      final detail =
          math.cos(nx * 5.2 - phaseZ) * math.sin(nz * 4.8 + phaseX) * 0.85;
      final slope = (-nz) * 2.0;
      return math.max(-0.2, valley + ridge + detail + slope);
    }

    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];

    for (var iz = 0; iz <= sx; iz++) {
      final v = iz / sx;
      final z = (v - 0.5) * sizeM;
      for (var ix = 0; ix <= sx; ix++) {
        final u = ix / sx;
        final x = (u - 0.5) * sizeM;
        final y = sampleH(x, z);
        positions.addAll([x, y, z]);
        if (y < 0.45) {
          colors.addAll([0.16, 0.64, 0.90]); // river & pool
        } else if (y < 4.2) {
          colors.addAll([0.18, 0.62, 0.34]); // mountain forest
        } else if (y < 7.8) {
          colors.addAll([0.48, 0.50, 0.56]); // granite cliff
        } else {
          colors.addAll([0.92, 0.95, 0.98]); // peak ridge
        }
      }
    }

    final stride = sx + 1;
    for (var iz = 0; iz < sx; iz++) {
      for (var ix = 0; ix < sx; ix++) {
        final a = iz * stride + ix;
        final b = a + 1;
        final c = a + stride;
        final d = c + 1;
        indices.addAll([a, c, b, b, c, d]);
      }
    }

    // Add golden marker cube at valley center (matching Rust build_probe_mesh).
    final baseIdx = positions.length ~/ 3;
    final cy = sampleH(0.0, 0.0) + 1.1;
    const h = 0.9;
    final cubeCorners = <List<double>>[
      [-h, -h, h],
      [h, -h, h],
      [h, h, h],
      [-h, h, h],
      [-h, -h, -h],
      [h, -h, -h],
      [h, h, -h],
      [-h, h, -h],
    ];
    for (final pt in cubeCorners) {
      positions.addAll([pt[0], pt[1] + cy, pt[2]]);
      colors.addAll([0.96, 0.72, 0.18]);
    }
    const cubeFaces = <int>[
      0,
      1,
      2,
      0,
      2,
      3,
      5,
      4,
      7,
      5,
      7,
      6,
      1,
      5,
      6,
      1,
      6,
      2,
      4,
      0,
      3,
      4,
      3,
      7,
      3,
      2,
      6,
      3,
      6,
      7,
      4,
      5,
      1,
      4,
      1,
      0,
    ];
    for (final idx in cubeFaces) {
      indices.add(baseIdx + idx);
    }

    return LokaraPreviewMesh(
      positions: positions,
      colors: colors,
      indices: indices,
    );
  }
}

class _ProjectedTri {
  _ProjectedTri({
    required this.p0,
    required this.p1,
    required this.p2,
    required this.depth,
    required this.color,
  });

  final Offset p0;
  final Offset p1;
  final Offset p2;
  final double depth;
  final Color color;
}

/// Real interactive 3D perspective software rasterizer for laptops, desktops,
/// web browsers, and fallback Android hosts. Mirrors Phase 6.2 directional, point,
/// and spot lights, environment moods, and basic materials using theme tokens only.
class LokaraSoftware3dPainter extends CustomPainter {
  LokaraSoftware3dPainter({
    required this.mesh,
    required this.yawRad,
    required this.pitchRad,
    required this.distanceM,
    required this.showGrid,
    required this.wireframe,
    required this.tokens,
    this.targetX = 0.0,
    this.targetY = 2.5,
    this.targetZ = 0.0,
    this.showAxes = true,
    this.showGizmo = true,
    this.gizmoMode = 'move',
    this.gizmoX = 0.0,
    this.gizmoY = 4.2,
    this.gizmoZ = 0.0,
    this.debugView = 'shaded',
    this.sunElevationDeg = 32.0,
    this.sunAzimuthDeg = 42.0,
    this.pointLightEnabled = true,
    this.spotLightEnabled = false,
    this.environmentMood = 'golden_hour',
    this.materialPreset = 'terrain_pbr',
    this.qualityPreset = 'final',
    this.toneMappingMode = 'aces_filmic',
    this.fogEnabled = true,
    this.fogDensity = 0.20,
    this.shadowsEnabled = true,
    this.onFrameStats,
  });

  final LokaraPreviewMesh mesh;
  final double yawRad;
  final double pitchRad;
  final double distanceM;
  final bool showGrid;
  final bool wireframe;
  final LokaraColorTokens tokens;
  final double targetX;
  final double targetY;
  final double targetZ;
  final bool showAxes;
  final bool showGizmo;
  final String gizmoMode;
  final double gizmoX;
  final double gizmoY;
  final double gizmoZ;
  final String debugView;
  final double sunElevationDeg;
  final double sunAzimuthDeg;
  final bool pointLightEnabled;
  final bool spotLightEnabled;
  final String environmentMood;
  final String materialPreset;
  final String qualityPreset;
  final String toneMappingMode;
  final bool fogEnabled;
  final double fogDensity;
  final bool shadowsEnabled;
  final void Function(double frameMs)? onFrameStats;

  @override
  void paint(Canvas canvas, Size size) {
    final sw = Stopwatch()..start();

    // Environment mood sky backdrop strictly blended from theme tokens
    final (topSky, bottomSky, ambientFill, sunTint) = switch (environmentMood) {
      'daylight' => (
        Color.lerp(tokens.backgroundStart, tokens.info, 0.36)!,
        Color.lerp(tokens.backgroundEnd, tokens.accentLight, 0.16)!,
        0.42,
        Color.lerp(tokens.heading, tokens.warning, 0.15)!,
      ),
      'dusk' => (
        Color.lerp(tokens.backgroundStart, tokens.accent, 0.25)!,
        Color.lerp(tokens.backgroundEnd, tokens.error, 0.18)!,
        0.26,
        Color.lerp(tokens.warning, tokens.error, 0.40)!,
      ),
      'alpine_mist' => (
        Color.lerp(tokens.backgroundStart, tokens.textMuted, 0.38)!,
        Color.lerp(tokens.backgroundEnd, tokens.textSecondary, 0.24)!,
        0.48,
        Color.lerp(tokens.heading, tokens.info, 0.22)!,
      ),
      _ => (
        tokens.backgroundStart,
        Color.lerp(tokens.backgroundEnd, tokens.warning, 0.10)!,
        0.32,
        tokens.warning,
      ),
    };

    final bgRect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topSky, bottomSky],
      ).createShader(bgRect);
    canvas.drawRect(bgRect, bgPaint);

    if (size.width <= 1 || size.height <= 1) return;

    // Camera basis in right-handed +Y up coordinates looking at (targetX, targetY, targetZ)
    final dist = distanceM.clamp(8.0, 120.0);
    final camX = targetX + dist * math.cos(pitchRad) * math.sin(yawRad);
    final camY = (targetY + dist * math.sin(pitchRad)).clamp(1.2, 120.0);
    final camZ = targetZ + dist * math.cos(pitchRad) * math.cos(yawRad);
    final tgtX = targetX;
    final tgtY = targetY;
    final tgtZ = targetZ;

    var fx = tgtX - camX;
    var fy = tgtY - camY;
    var fz = tgtZ - camZ;
    final fLen = math.sqrt(fx * fx + fy * fy + fz * fz);
    if (fLen < 1e-6) return;
    fx /= fLen;
    fy /= fLen;
    fz /= fLen;

    var rx = -fz;
    var rz = fx;
    final rLen = math.sqrt(rx * rx + rz * rz);
    if (rLen < 1e-6) {
      rx = 1.0;
      rz = 0.0;
    } else {
      rx /= rLen;
      rz /= rLen;
    }

    final ux = -rz * fy;
    final uy = rz * fx - rx * fz;
    final uz = rx * fy;

    final focal = math.min(size.width, size.height) * 0.92;
    final cx = size.width * 0.5;
    final cy = size.height * 0.52;

    Offset? project(double x, double y, double z, List<double> outDepth) {
      final dx = x - camX;
      final dy = y - camY;
      final dz = z - camZ;
      final zCam = dx * fx + dy * fy + dz * fz;
      if (zCam <= 0.3) return null;
      final xCam = dx * rx + dz * rz;
      final yCam = dx * ux + dy * uy + dz * uz;
      outDepth[0] = zCam;
      final inv = focal / zCam;
      return Offset(cx + xCam * inv, cy - yCam * inv);
    }

    final dBuf = [0.0];

    if (showGrid) {
      final gridPaint = Paint()
        ..color = tokens.divider.withValues(alpha: 0.45)
        ..strokeWidth = 1.0;
      final axisPaint = Paint()
        ..color = tokens.accentLight.withValues(alpha: 0.72)
        ..strokeWidth = 1.3;
      const half = 16.0;
      for (var i = -16; i <= 16; i += 4) {
        final f = i.toDouble();
        final p = i == 0 ? axisPaint : gridPaint;
        final a1 = project(f, -0.05, -half, dBuf);
        final a2 = project(f, -0.05, half, dBuf);
        if (a1 != null && a2 != null) canvas.drawLine(a1, a2, p);
        final b1 = project(-half, -0.05, f, dBuf);
        final b2 = project(half, -0.05, f, dBuf);
        if (b1 != null && b2 != null) canvas.drawLine(b1, b2, p);
      }
    }

    // Directional key sun vector driven by user sliders (LIGHT-001 >= 8 deg)
    final elRad = sunElevationDeg.clamp(8.0, 85.0) * math.pi / 180.0;
    final azRad = sunAzimuthDeg * math.pi / 180.0;
    final lx = math.cos(elRad) * math.sin(azRad);
    final ly = math.sin(elRad);
    final lz = math.cos(elRad) * math.cos(azRad);

    // Precompute spot light cone direction toward valley center
    const spX = 6.0;
    const spY = 12.0;
    const spZ = 8.0;
    var sdX = 0.0 - spX;
    var sdY = 2.5 - spY;
    var sdZ = 0.0 - spZ;
    final sdLen = math.sqrt(sdX * sdX + sdY * sdY + sdZ * sdZ);
    sdX /= sdLen;
    sdY /= sdLen;
    sdZ /= sdLen;

    final positions = mesh.positions;
    final colors = mesh.colors;
    final indices = mesh.indices;
    final triCount = indices.length ~/ 3;
    final projected = <_ProjectedTri>[];
    final d0 = [0.0];
    final d1 = [0.0];
    final d2 = [0.0];

    for (var t = 0; t < triCount; t++) {
      final i0 = indices[t * 3] * 3;
      final i1 = indices[t * 3 + 1] * 3;
      final i2 = indices[t * 3 + 2] * 3;
      if (i0 + 2 >= positions.length ||
          i1 + 2 >= positions.length ||
          i2 + 2 >= positions.length) {
        continue;
      }

      final x0 = positions[i0];
      final y0 = positions[i0 + 1];
      final z0 = positions[i0 + 2];
      final x1 = positions[i1];
      final y1 = positions[i1 + 1];
      final z1 = positions[i1 + 2];
      final x2 = positions[i2];
      final y2 = positions[i2 + 1];
      final z2 = positions[i2 + 2];

      final p0 = project(x0, y0, z0, d0);
      final p1 = project(x1, y1, z1, d1);
      final p2 = project(x2, y2, z2, d2);
      if (p0 == null || p1 == null || p2 == null) continue;

      // Face centroid & normal
      final midX = (x0 + x1 + x2) / 3.0;
      final midY = (y0 + y1 + y2) / 3.0;
      final midZ = (z0 + z1 + z2) / 3.0;
      final ex1 = x1 - x0;
      final ey1 = y1 - y0;
      final ez1 = z1 - z0;
      final ex2 = x2 - x0;
      final ey2 = y2 - y0;
      final ez2 = z2 - z0;
      var nx = ey1 * ez2 - ez1 * ey2;
      var ny = ez1 * ex2 - ex1 * ez2;
      var nz = ex1 * ey2 - ey1 * ex2;
      final nLen = math.sqrt(nx * nx + ny * ny + nz * nz);
      var shade = ambientFill;
      var pointBoost = 0.0;
      var spotBoost = 0.0;
      var specBoost = 0.0;
      if (nLen > 1e-6) {
        nx /= nLen;
        ny /= nLen;
        nz /= nLen;
        final ndl = (nx * lx + ny * ly + nz * lz).abs();
        shade = ambientFill + (1.0 - ambientFill) * ndl;

        // Warm local point light at (0, 8.5, 0)
        if (pointLightEnabled) {
          final px = 0.0 - midX;
          final py = 8.5 - midY;
          final pz = 0.0 - midZ;
          final pDist = math.sqrt(px * px + py * py + pz * pz);
          if (pDist > 0.05) {
            final att = 1.0 / (1.0 + 0.04 * pDist + 0.008 * pDist * pDist);
            final pNdl = ((nx * px + ny * py + nz * pz) / pDist).abs();
            pointBoost = pNdl * att * 0.55;
          }
        }

        // Focused cool spot light toward valley center
        if (spotLightEnabled) {
          final tx = midX - spX;
          final ty = midY - spY;
          final tz = midZ - spZ;
          final tDist = math.sqrt(tx * tx + ty * ty + tz * tz);
          if (tDist > 0.05) {
            final cosAng = (tx * sdX + ty * sdY + tz * sdZ) / tDist;
            if (cosAng > 0.80) {
              final cone = ((cosAng - 0.80) / 0.14).clamp(0.0, 1.0);
              spotBoost = cone * 0.65;
            }
          }
        }

        // Metallic specular glint
        if (materialPreset == 'metallic') {
          var vx = camX - midX;
          var vy = camY - midY;
          var vz = camZ - midZ;
          final vLen = math.sqrt(vx * vx + vy * vy + vz * vz);
          if (vLen > 0.05) {
            vx /= vLen;
            vy /= vLen;
            vz /= vLen;
            var hx = lx + vx;
            var hy = ly + vy;
            var hz = lz + vz;
            final hLen = math.sqrt(hx * hx + hy * hy + hz * hz);
            if (hLen > 0.05) {
              hx /= hLen;
              hy /= hLen;
              hz /= hLen;
              final ndh = (nx * hx + ny * hy + nz * hz).abs();
              specBoost = math.pow(ndh, 16).toDouble() * 0.45;
            }
          }
        }
      }

      // Base albedo driven by debug view, material preset & semantic theme tokens
      Color litColor;
      if (debugView == 'normals' && nLen > 1e-6) {
        final cX = Color.lerp(tokens.backgroundEnd, tokens.error, nx.abs())!;
        final cY = Color.lerp(cX, tokens.success, ny.abs() * 0.75)!;
        litColor = Color.lerp(cY, tokens.info, nz.abs() * 0.55)!;
      } else {
        Color baseColor;
        if (materialPreset == 'clay_matte') {
          baseColor = tokens.textSecondary;
        } else {
          final r = i0 + 2 < colors.length
              ? (colors[i0] + colors[i1] + colors[i2]) / 3.0
              : 0.5;
          final g = i0 + 2 < colors.length
              ? (colors[i0 + 1] + colors[i1 + 1] + colors[i2 + 1]) / 3.0
              : 0.6;
          final b = i0 + 2 < colors.length
              ? (colors[i0 + 2] + colors[i1 + 2] + colors[i2 + 2]) / 3.0
              : 0.5;

          if (r > 0.8 && g > 0.6 && b < 0.35) {
            baseColor = tokens.warning;
          } else if (b > g && b > r) {
            baseColor = tokens.info;
          } else if (g > r && g >= b) {
            baseColor = tokens.success;
          } else if (r > 0.8 && g > 0.8 && b > 0.8) {
            baseColor = tokens.heading;
          } else {
            baseColor = tokens.textMuted;
          }
          if (materialPreset == 'metallic') {
            baseColor = Color.lerp(baseColor, tokens.accentLight, 0.42)!;
          }
        }

        litColor = Color.lerp(bottomSky, baseColor, shade.clamp(0.22, 1.0))!;
        if (pointBoost > 0.01) {
          litColor = Color.lerp(
            litColor,
            tokens.warning,
            pointBoost.clamp(0.0, 0.55),
          )!;
        }
        if (spotBoost > 0.01) {
          litColor = Color.lerp(
            litColor,
            tokens.info,
            spotBoost.clamp(0.0, 0.60),
          )!;
        }
        if (specBoost > 0.01) {
          litColor = Color.lerp(litColor, sunTint, specBoost.clamp(0.0, 0.65))!;
        }
        // Soft valley shadow attenuation baseline (6.4.2)
        if (shadowsEnabled) {
          final valleyAo = (0.64 + midY * 0.055).clamp(0.64, 1.0);
          litColor = Color.lerp(bottomSky, litColor, valleyAo)!;
        }
        // Distance exponential fog baseline (6.4.6 / WEAT-001)
        final avgDepth = (d0[0] + d1[0] + d2[0]) / 3.0;
        if (fogEnabled) {
          final fogArg = avgDepth * fogDensity * 0.09;
          final fogAmt = (1.0 - math.exp(-math.pow(fogArg, 1.55))).clamp(
            0.0,
            0.82,
          );
          litColor = Color.lerp(litColor, bottomSky, fogAmt)!;
        }
        // Display tone-mapping curve (6.4.3)
        double mapChannel(double v) {
          if (toneMappingMode == 'aces_filmic') {
            final x = v * 1.15;
            return ((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14))
                .clamp(0.0, 1.0);
          } else if (toneMappingMode == 'reinhard') {
            final x = v * 1.10;
            return (x / (x + 1.0)).clamp(0.0, 1.0);
          }
          return v.clamp(0.0, 1.0);
        }

        if (toneMappingMode != 'linear') {
          litColor = Color.fromARGB(
            255,
            (mapChannel(litColor.r) * 255).round(),
            (mapChannel(litColor.g) * 255).round(),
            (mapChannel(litColor.b) * 255).round(),
          );
        }
      }

      projected.add(
        _ProjectedTri(
          p0: p0,
          p1: p1,
          p2: p2,
          depth: (d0[0] + d1[0] + d2[0]) / 3.0,
          color: litColor,
        ),
      );
    }

    projected.sort((a, b) => b.depth.compareTo(a.depth));

    final isFinal = qualityPreset == 'final';
    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = isFinal;
    final wirePaint = Paint()
      ..style = PaintingStyle.stroke
      ..isAntiAlias = isFinal
      ..strokeWidth = wireframe ? 1.0 : 0.45;

    final path = Path();
    for (final tri in projected) {
      path
        ..reset()
        ..moveTo(tri.p0.dx, tri.p0.dy)
        ..lineTo(tri.p1.dx, tri.p1.dy)
        ..lineTo(tri.p2.dx, tri.p2.dy)
        ..close();
      if (wireframe || debugView == 'wireframe') {
        wirePaint.color = tri.color;
        canvas.drawPath(path, wirePaint);
      } else {
        fillPaint.color = tri.color;
        canvas.drawPath(path, fillPaint);
        wirePaint.color = tri.color.withValues(alpha: 0.35);
        canvas.drawPath(path, wirePaint);
      }
    }

    // World origin XYZ axes overlay
    if (showAxes) {
      final origin = project(0, 0, 0, dBuf);
      if (origin != null) {
        final px = project(8, 0, 0, dBuf);
        final py = project(0, 8, 0, dBuf);
        final pz = project(0, 0, -8, dBuf);
        final axPaint = Paint()..strokeWidth = 2.0;
        if (px != null) {
          axPaint.color = tokens.error;
          canvas.drawLine(origin, px, axPaint);
        }
        if (py != null) {
          axPaint.color = tokens.success;
          canvas.drawLine(origin, py, axPaint);
        }
        if (pz != null) {
          axPaint.color = tokens.info;
          canvas.drawLine(origin, pz, axPaint);
        }
      }
    }

    // Selected-object 3D transform gizmo overlay
    if (showGizmo) {
      const gLen = 3.4;
      final center = project(gizmoX, gizmoY, gizmoZ, dBuf);
      if (center != null) {
        final gx = project(gizmoX + gLen, gizmoY, gizmoZ, dBuf);
        final gy = project(gizmoX, gizmoY + gLen, gizmoZ, dBuf);
        final gz = project(gizmoX, gizmoY, gizmoZ + gLen, dBuf);
        final gPaint = Paint()
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        final handleFill = Paint()..style = PaintingStyle.fill;
        void drawAxis(Offset? tip, Color col) {
          if (tip == null) return;
          gPaint.color = col;
          canvas.drawLine(center, tip, gPaint);
          handleFill.color = col;
          if (gizmoMode == 'scale') {
            canvas.drawRect(
              Rect.fromCenter(center: tip, width: 7, height: 7),
              handleFill,
            );
          } else {
            canvas.drawCircle(tip, 4.0, handleFill);
          }
        }

        drawAxis(gx, tokens.error);
        drawAxis(gy, tokens.success);
        drawAxis(gz, tokens.info);
        if (gizmoMode == 'rotate') {
          gPaint
            ..color = tokens.warning.withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6;
          canvas.drawCircle(center, 22, gPaint);
        }
      }
    }

    sw.stop();
    onFrameStats?.call(sw.elapsedMicroseconds / 1000.0);
  }

  @override
  bool shouldRepaint(covariant LokaraSoftware3dPainter oldDelegate) {
    return oldDelegate.mesh != mesh ||
        oldDelegate.yawRad != yawRad ||
        oldDelegate.pitchRad != pitchRad ||
        oldDelegate.distanceM != distanceM ||
        oldDelegate.showGrid != showGrid ||
        oldDelegate.wireframe != wireframe ||
        oldDelegate.targetX != targetX ||
        oldDelegate.targetY != targetY ||
        oldDelegate.targetZ != targetZ ||
        oldDelegate.showAxes != showAxes ||
        oldDelegate.showGizmo != showGizmo ||
        oldDelegate.gizmoMode != gizmoMode ||
        oldDelegate.gizmoX != gizmoX ||
        oldDelegate.gizmoY != gizmoY ||
        oldDelegate.gizmoZ != gizmoZ ||
        oldDelegate.debugView != debugView ||
        oldDelegate.sunElevationDeg != sunElevationDeg ||
        oldDelegate.sunAzimuthDeg != sunAzimuthDeg ||
        oldDelegate.pointLightEnabled != pointLightEnabled ||
        oldDelegate.spotLightEnabled != spotLightEnabled ||
        oldDelegate.environmentMood != environmentMood ||
        oldDelegate.materialPreset != materialPreset ||
        oldDelegate.qualityPreset != qualityPreset ||
        oldDelegate.toneMappingMode != toneMappingMode ||
        oldDelegate.fogEnabled != fogEnabled ||
        oldDelegate.fogDensity != fogDensity ||
        oldDelegate.shadowsEnabled != shadowsEnabled ||
        oldDelegate.tokens != tokens;
  }
}
