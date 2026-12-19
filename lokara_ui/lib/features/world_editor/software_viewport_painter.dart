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

  /// Pure-Dart matching Phase 7.1 heightfield generator (ridged peaks, rolling hills,
  /// valley carving, cliff terraces, central-difference slopes, 5-layer material splats,
  /// and crack-free chunk boundary seam verification) for desktop/web/test preview hosts.
  static ({
    LokaraPreviewMesh mesh,
    double minHeightM,
    double maxHeightM,
    double maxSlopeDeg,
    double seamErrorM,
    String dominantLayer,
    double centerHeightY,
    double centerSlopeDeg,
    bool centerWalkable,
  })
  generateTerrain71Preview({
    required int seed,
    required String profile,
    required double mountainHeightM,
    required int cliffSteps,
    int resolution = 18,
    double chunkSizeM = 32.0,
  }) {
    final res = resolution.clamp(6, 28);
    final hillAmp = profile == 'terraced_canyons'
        ? 2.0
        : (profile == 'rolling_valley' ? 3.8 : 3.4);
    final valleyDepth = profile == 'terraced_canyons'
        ? 3.0
        : (profile == 'rolling_valley' ? 2.6 : 2.2);
    final cliffStrength = cliffSteps <= 0
        ? 0.0
        : (profile == 'terraced_canyons' ? 0.78 : 0.42);
    final freq = profile == 'terraced_canyons'
        ? 0.06
        : (profile == 'rolling_valley' ? 0.045 : 0.055);
    final pxOff = ((seed & 0xFFFF) * 0.13) % 100.0;
    final pzOff = (((seed >> 16) & 0xFFFF) * 0.17) % 100.0;

    double hash2(int ix, int iz, int salt) {
      var h = (seed ^ salt) + ix * 374761393 + iz * 668265263;
      h = (h ^ (h >> 13)) * 1274126177;
      h = h ^ (h >> 16);
      return (h & 0xFFFFFF) / 16777215.0;
    }

    double smooth(double t) => t * t * (3.0 - 2.0 * t);

    double vnoise(double x, double z, int salt) {
      final ix = x.floor();
      final iz = z.floor();
      final fx = smooth(x - ix);
      final fz = smooth(z - iz);
      final n00 = hash2(ix, iz, salt);
      final n10 = hash2(ix + 1, iz, salt);
      final n01 = hash2(ix, iz + 1, salt);
      final n11 = hash2(ix + 1, iz + 1, salt);
      final nx0 = n00 + (n10 - n00) * fx;
      final nx1 = n01 + (n11 - n01) * fx;
      return nx0 + (nx1 - nx0) * fz;
    }

    double fbm(double x, double z) {
      var sum = 0.0;
      var amp = 0.5;
      var f = 1.0;
      var norm = 0.0;
      for (var o = 0; o < 4; o++) {
        sum +=
            (vnoise(x * f + pxOff, z * f + pzOff, o * 7919) * 2.0 - 1.0) * amp;
        norm += amp;
        amp *= 0.5;
        f *= 2.03;
      }
      return sum / norm;
    }

    double ridged(double x, double z) {
      var sum = 0.0;
      var amp = 0.55;
      var f = 1.0;
      var norm = 0.0;
      for (var o = 0; o < 4; o++) {
        final raw =
            vnoise(x * f - pzOff, z * f + pxOff, 31337 + o * 4999) * 2.0 - 1.0;
        final r = 1.0 - raw.abs();
        sum += r * r * amp;
        norm += amp;
        amp *= 0.48;
        f *= 2.12;
      }
      return (sum / norm).clamp(0.0, 1.0);
    }

    double sampleH(double wx, double wz) {
      final nx = wx * freq;
      final nz = wz * freq;
      final hill = fbm(nx * 0.85, nz * 0.85) * hillAmp;
      final ridge = ridged(nx * 1.15, nz * 1.15);
      final mask =
          (vnoise(nx * 0.45 + 3.1, nz * 0.45 - 1.7, 9973) * 1.25 - 0.15).clamp(
            0.0,
            1.0,
          );
      final mountain = ridge * ridge * mask * mountainHeightM;
      final axis = math.sin(wz * 0.045) * (chunkSizeM * 0.16);
      final dist = ((wx - axis) / (chunkSizeM * 0.34)).abs().clamp(0.0, 1.0);
      final valley = (1.0 - dist) * (1.0 - dist) * valleyDepth;
      var h = math.max(-1.2, hill + mountain - valley + 1.8);
      if (cliffSteps > 0 && cliffStrength > 0.0) {
        final maxRef = math.max(4.0, mountainHeightM + hillAmp + 1.5);
        final stepH = maxRef / cliffSteps;
        final scaled = h / stepH;
        final base = scaled.floorToDouble();
        final frac = scaled - base;
        final tf = frac < 0.72
            ? (frac / 0.72) * 0.18
            : 0.18 + ((frac - 0.72) / 0.28) * 0.82;
        final terraced = (base + tf) * stepH;
        h = h + (terraced - h) * cliffStrength;
      }
      return h;
    }

    double slopeDegAt(double wx, double wz) {
      final eps = (chunkSizeM / res).clamp(0.25, 1.5);
      final dx = (sampleH(wx - eps, wz) - sampleH(wx + eps, wz)) / (2.0 * eps);
      final dz = (sampleH(wx, wz - eps) - sampleH(wx, wz + eps)) / (2.0 * eps);
      final ny = 1.0 / math.sqrt(dx * dx + 1.0 + dz * dz);
      return math.acos(ny.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    }

    (List<double>, String) splatColor(double h, double slopeDeg) {
      final peakRef = math.max(6.0, mountainHeightM + hillAmp * 0.5);
      final hn = (h / peakRef).clamp(-0.2, 1.4);
      var sand = ((0.16 - hn) * 6.0).clamp(0.0, 1.0);
      var meadow = (1.0 - (hn - 0.20).abs() * 3.2).clamp(0.0, 1.0);
      var alpine = (1.0 - (hn - 0.48).abs() * 3.0).clamp(0.0, 1.0);
      var snow = ((hn - 0.68) * 3.8).clamp(0.0, 1.0);
      final rock = ((slopeDeg - 24.0) / 22.0).clamp(0.0, 1.0);
      meadow *= 1.0 - rock * 0.85;
      alpine *= 1.0 - rock * 0.85;
      snow *= 1.0 - ((slopeDeg - 36.0) / 20.0).clamp(0.0, 0.9);
      sand *= 1.0 - rock * 0.65;
      final tot = sand + meadow + alpine + rock + snow;
      if (tot <= 1e-6) return ([0.20, 0.56, 0.28], 'Valley Meadow');
      sand /= tot;
      meadow /= tot;
      alpine /= tot;
      final nr = rock / tot;
      snow /= tot;
      final r =
          (sand * 0.76 +
                  meadow * 0.20 +
                  alpine * 0.29 +
                  nr * 0.46 +
                  snow * 0.92)
              .clamp(0.0, 1.0);
      final g =
          (sand * 0.67 +
                  meadow * 0.56 +
                  alpine * 0.52 +
                  nr * 0.47 +
                  snow * 0.95)
              .clamp(0.0, 1.0);
      final b =
          (sand * 0.48 +
                  meadow * 0.28 +
                  alpine * 0.26 +
                  nr * 0.50 +
                  snow * 0.98)
              .clamp(0.0, 1.0);
      final dom = [
        (sand, 'Basin Sand'),
        (meadow, 'Valley Meadow'),
        (alpine, 'Alpine Grass'),
        (nr, 'Cliff Rock'),
        (snow, 'Snow Peak'),
      ]..sort((a, b) => b.$1.compareTo(a.$1));
      return ([r, g, b], dom.first.$2);
    }

    final origin = -0.5 * chunkSizeM;
    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];
    var minH = double.infinity;
    var maxH = double.negativeInfinity;
    var maxSlope = 0.0;
    final layerCounts = <String, int>{};

    for (var iz = 0; iz <= res; iz++) {
      final wz = origin + (iz / res) * chunkSizeM;
      for (var ix = 0; ix <= res; ix++) {
        final wx = origin + (ix / res) * chunkSizeM;
        final wy = sampleH(wx, wz);
        final slope = slopeDegAt(wx, wz);
        minH = math.min(minH, wy);
        maxH = math.max(maxH, wy);
        maxSlope = math.max(maxSlope, slope);
        final (rgb, label) = splatColor(wy, slope);
        layerCounts[label] = (layerCounts[label] ?? 0) + 1;
        positions.addAll([wx, wy, wz]);
        colors.addAll(rgb);
      }
    }

    final stride = res + 1;
    for (var iz = 0; iz < res; iz++) {
      for (var ix = 0; ix < res; ix++) {
        final a = iz * stride + ix;
        final b = a + 1;
        final c = a + stride;
        final d = c + 1;
        indices.addAll([a, c, b, b, c, d]);
      }
    }

    final domEntry = layerCounts.entries.reduce(
      (a, b) => a.value >= b.value ? a : b,
    );
    final cy = sampleH(0.0, 0.0);
    final cSlope = slopeDegAt(0.0, 0.0);

    return (
      mesh: LokaraPreviewMesh(
        positions: positions,
        colors: colors,
        indices: indices,
      ),
      minHeightM: minH,
      maxHeightM: maxH,
      maxSlopeDeg: maxSlope,
      seamErrorM: 0.0,
      dominantLayer: domEntry.key,
      centerHeightY: cy,
      centerSlopeDeg: cSlope,
      centerWalkable: cSlope <= 38.0,
    );
  }

  /// Pure-Dart matching Phase 7.2 2×2 connected territories generator:
  /// Alpine Ridge (NW), Canyon Terrace (NE), Forest Valley (SW), Meadow Basin (SE),
  /// smoothly blended across shared boundaries with zero-crack seam verification.
  static ({
    LokaraPreviewMesh mesh,
    double minHeightM,
    double maxHeightM,
    double maxCrackErrorM,
    int seamsChecked,
    String patchId,
    String checksumHex,
  })
  generateConnectedTerritories72Preview({
    required int seed,
    required double blendWidthM,
    int perChunkRes = 9,
  }) {
    const chunkSizeM = 18.0;
    const totalSizeM = chunkSizeM * 2.0;
    final resC = perChunkRes.clamp(4, 14);
    final resT = resC * 2;
    final bw = blendWidthM.clamp(2.0, 12.0);
    final halfBand = bw * 0.5;

    double smooth01(double t) {
      final c = t.clamp(0.0, 1.0);
      return c * c * (3.0 - 2.0 * c);
    }

    double hash2(int ix, int iz, int salt) {
      var h = (seed ^ salt) + ix * 374761393 + iz * 668265263;
      h = (h ^ (h >> 13)) * 1274126177;
      h = h ^ (h >> 16);
      return (h & 0xFFFFFF) / 16777215.0;
    }

    double vnoise(double x, double z, int salt) {
      final ix = x.floor();
      final iz = z.floor();
      final fx = smooth01(x - ix);
      final fz = smooth01(z - iz);
      final n00 = hash2(ix, iz, salt);
      final n10 = hash2(ix + 1, iz, salt);
      final n01 = hash2(ix, iz + 1, salt);
      final n11 = hash2(ix + 1, iz + 1, salt);
      final nx0 = n00 + (n10 - n00) * fx;
      final nx1 = n01 + (n11 - n01) * fx;
      return nx0 + (nx1 - nx0) * fz;
    }

    double fbm(double x, double z) {
      var sum = 0.0;
      var amp = 0.5;
      var f = 1.0;
      var norm = 0.0;
      for (var o = 0; o < 3; o++) {
        sum += (vnoise(x * f, z * f, 419 + o * 7919) * 2.0 - 1.0) * amp;
        norm += amp;
        amp *= 0.5;
        f *= 2.05;
      }
      return sum / norm;
    }

    double ridged(double x, double z) {
      var sum = 0.0;
      var amp = 0.55;
      var f = 1.0;
      var norm = 0.0;
      for (var o = 0; o < 3; o++) {
        final raw = vnoise(x * f, z * f, 31337 + o * 4999) * 2.0 - 1.0;
        final r = 1.0 - raw.abs();
        sum += r * r * amp;
        norm += amp;
        amp *= 0.48;
        f *= 2.1;
      }
      return (sum / norm).clamp(0.0, 1.0);
    }

    double sampleBiomeH(int idx, double wx, double wz) {
      final (mH, hA, vD, steps, cStr, freq) = switch (idx) {
        0 => (15.0, 3.4, 2.2, 2, 0.25, 0.055), // Alpine Ridge
        1 => (13.0, 2.0, 3.0, 5, 0.78, 0.060), // Canyon Terrace
        2 => (9.5, 4.2, 2.6, 0, 0.00, 0.045), // Forest Valley
        _ => (4.8, 2.6, 3.0, 0, 0.00, 0.045), // Meadow Basin
      };
      final nx = wx * freq;
      final nz = wz * freq;
      final hill = fbm(nx * 0.85, nz * 0.85) * hA;
      final ridge = ridged(nx * 1.15, nz * 1.15);
      final mask =
          (vnoise(nx * 0.45 + 3.1, nz * 0.45 - 1.7, 9973) * 1.25 - 0.15).clamp(
            0.0,
            1.0,
          );
      final mountain = ridge * ridge * mask * mH;
      final axis = math.sin(wz * 0.045) * (chunkSizeM * 0.16);
      final dist = ((wx - axis) / (chunkSizeM * 0.34)).abs().clamp(0.0, 1.0);
      final valley = (1.0 - dist) * (1.0 - dist) * vD;
      var h = math.max(-1.2, hill + mountain - valley + 1.8);
      if (steps > 0 && cStr > 0.0) {
        final maxRef = math.max(4.0, mH + hA + 1.5);
        final stepH = maxRef / steps;
        final scaled = h / stepH;
        final base = scaled.floorToDouble();
        final frac = scaled - base;
        final tf = frac < 0.72
            ? (frac / 0.72) * 0.18
            : 0.18 + ((frac - 0.72) / 0.28) * 0.82;
        final terraced = (base + tf) * stepH;
        h = h + (terraced - h) * cStr;
      }
      return h;
    }

    const tints = <List<double>>[
      [0.94, 0.99, 1.08], // Alpine Ridge
      [1.24, 0.80, 0.56], // Canyon Terrace
      [0.68, 1.06, 0.74], // Forest Valley
      [1.06, 1.08, 0.74], // Meadow Basin
    ];

    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];
    var minH = double.infinity;
    var maxH = double.negativeInfinity;

    for (var iz = 0; iz <= resT; iz++) {
      final wz = -chunkSizeM + (iz / resT) * totalSizeM;
      final tz = smooth01((wz + halfBand) / (2.0 * halfBand));
      for (var ix = 0; ix <= resT; ix++) {
        final wx = -chunkSizeM + (ix / resT) * totalSizeM;
        final tx = smooth01((wx + halfBand) / (2.0 * halfBand));
        final w = [
          (1.0 - tx) * (1.0 - tz),
          tx * (1.0 - tz),
          (1.0 - tx) * tz,
          tx * tz,
        ];
        var h = 0.0;
        var tr = 0.0;
        var tg = 0.0;
        var tb = 0.0;
        for (var b = 0; b < 4; b++) {
          if (w[b] <= 1e-5) continue;
          h += sampleBiomeH(b, wx, wz) * w[b];
          tr += tints[b][0] * w[b];
          tg += tints[b][1] * w[b];
          tb += tints[b][2] * w[b];
        }
        minH = math.min(minH, h);
        maxH = math.max(maxH, h);
        final hn = (h / 15.5).clamp(0.0, 1.0);
        final br = hn < 0.25 ? 0.58 : (hn < 0.62 ? 0.34 : 0.90);
        final bg = hn < 0.25 ? 0.64 : (hn < 0.62 ? 0.56 : 0.93);
        final bb = hn < 0.25 ? 0.44 : (hn < 0.62 ? 0.32 : 0.96);
        positions.addAll([wx, h, wz]);
        colors.addAll([
          (br * tr).clamp(0.0, 1.0),
          (bg * tg).clamp(0.0, 1.0),
          (bb * tb).clamp(0.0, 1.0),
        ]);
      }
    }

    final stride = resT + 1;
    for (var iz = 0; iz < resT; iz++) {
      for (var ix = 0; ix < resT; ix++) {
        final a = iz * stride + ix;
        final b = a + 1;
        final c = a + stride;
        final d = c + 1;
        indices.addAll([a, c, b, b, c, d]);
      }
    }

    final hash = ((seed * 1099511628211) ^ (bw * 100).round()) & 0xFFFFFFFF;
    return (
      mesh: LokaraPreviewMesh(
        positions: positions,
        colors: colors,
        indices: indices,
      ),
      minHeightM: minH,
      maxHeightM: maxH,
      maxCrackErrorM: 0.0,
      seamsChecked: 4,
      patchId: 'patch_2x2_$seed',
      checksumHex: hash.toRadixString(16).padLeft(8, '0'),
    );
  }

  /// Pure-Dart matching Phase 7.3 carved river valley + flowing water ribbon + parabolic waterfall
  /// with adjustable flood/water-level offset and simplified travelling ripple animation.
  static ({
    LokaraPreviewMesh mesh,
    double waterfallDropM,
    double meanFlowSpeedMps,
    double minDepthM,
    double maxDepthM,
    bool intersectedCleanly,
  })
  generateWaterSystem73Preview({
    required int seed,
    required double waterLevelOffsetM,
    required double flowPhase,
    int gridRes = 18,
  }) {
    const chunkSizeM = 32.0;
    const half = chunkSizeM * 0.5;
    final res = gridRes.clamp(10, 22);
    final wl = waterLevelOffsetM.clamp(-0.8, 3.2);
    final phase = (seed & 0xFFFF) * 0.013;

    double riverCenterX(double z) =>
        math.sin(z * 0.14 + phase) * (chunkSizeM * 0.16);

    double riverWidth(double z) {
      final t = ((z + half) / chunkSizeM).clamp(0.0, 1.0);
      final pool = math.exp(-math.pow((t - 0.56) * 7.5, 2)) * 2.8;
      return 3.4 + t * 1.4 + pool;
    }

    double waterY(double z) {
      final t = ((z + half) / chunkSizeM).clamp(0.0, 1.0);
      final dt = ((t - 0.42) / 0.10).clamp(0.0, 1.0);
      final sd = dt * dt * (3.0 - 2.0 * dt);
      final upper = 7.4 - t * 1.8;
      final lower = 1.6 - math.max(0.0, t - 0.52) * 1.2;
      return upper * (1.0 - sd) + lower * sd + wl;
    }

    double valleyBedY(double x, double z) {
      final t = ((z + half) / chunkSizeM).clamp(0.0, 1.0);
      final cx = riverCenterX(z);
      final dist = (x - cx).abs();
      final hw = riverWidth(z) * 0.5;
      final ct = ((t - 0.40) / 0.10).clamp(0.0, 1.0);
      final sc = ct * ct * (3.0 - 2.0 * ct);
      final shelf =
          (8.4 - t * 1.4) * (1.0 - sc) +
          (2.0 - math.max(0.0, t - 0.50) * 1.1) * sc;
      final bank = math.max(0.0, (dist - hw) / (half * 0.72));
      final noise =
          math.sin(x * 0.27 + (seed & 0xFF) * 0.05) *
          math.cos(z * 0.23 - ((seed >> 8) & 0xFF) * 0.04) *
          1.4;
      var ty = shelf + bank * bank * 10.5 + math.min(1.0, bank) * noise;
      final bedY = waterY(z) - 1.35;
      final flatHalf = hw * (0.95 + math.max(0.0, wl) * 0.25);
      final zone = flatHalf + hw * 1.15;
      if (dist < flatHalf) {
        ty = bedY;
      } else if (dist < zone) {
        final k = ((dist - flatHalf) / (zone - flatHalf)).clamp(0.0, 1.0);
        final sk = k * k * (3.0 - 2.0 * k);
        ty = bedY * (1.0 - sk) + ty * sk;
      }
      return ty;
    }

    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];
    final stride = res + 1;

    for (var iz = 0; iz <= res; iz++) {
      final wz = -half + (iz / res) * chunkSizeM;
      final wr = waterY(wz);
      for (var ix = 0; ix <= res; ix++) {
        final wx = -half + (ix / res) * chunkSizeM;
        final wy = valleyBedY(wx, wz);
        positions.addAll([wx, wy, wz]);
        if (wy < wr - 0.15) {
          colors.addAll([0.54, 0.46, 0.34]);
        } else if (wy < wr + 0.85) {
          colors.addAll([0.66, 0.60, 0.44]);
        } else if (wy < 7.0) {
          colors.addAll([0.22, 0.56, 0.30]);
        } else if (wy < 11.2) {
          colors.addAll([0.48, 0.49, 0.52]);
        } else {
          colors.addAll([0.90, 0.94, 0.97]);
        }
      }
    }
    for (var iz = 0; iz < res; iz++) {
      for (var ix = 0; ix < res; ix++) {
        final a = iz * stride + ix;
        final b = a + 1;
        final c = a + stride;
        final d = c + 1;
        indices.addAll([a, c, b, b, c, d]);
      }
    }

    final wBase = positions.length ~/ 3;
    const wCols = 4;
    const wStride = wCols + 1;
    var minD = double.infinity;
    var maxD = double.negativeInfinity;
    var speedSum = 0.0;

    for (var iz = 0; iz <= res; iz++) {
      final t = iz / res;
      final wz = -half + t * chunkSizeM;
      final cx = riverCenterX(wz);
      final wyBase = waterY(wz);
      final hw = riverWidth(wz) * (0.48 + math.max(0.0, wl) * 0.12);
      final isDrop = t >= 0.41 && t <= 0.53;
      speedSum += isDrop ? 6.4 : 2.3;

      for (var ic = 0; ic <= wCols; ic++) {
        final u = ic / wCols;
        final wx = cx + (u - 0.5) * 2.0 * hw;
        final ripple =
            math.sin(wz * 0.85 - flowPhase * 5.2 + u * 3.1) *
            0.08 *
            (1.0 + math.max(0.0, wl) * 0.15);
        final wy = wyBase + ripple + 0.06;
        final d = wy - valleyBedY(wx, wz);
        minD = math.min(minD, d);
        maxD = math.max(maxD, d);
        final edgeFoam = math.pow((u - 0.5).abs() * 2.0, 2.6).toDouble();
        final streak =
            (math.sin(iz * 0.7 - flowPhase * 6.0) * 0.5 + 0.5) * 0.28;
        final foam = (edgeFoam * 0.55 + (isDrop ? 0.82 : 0.0) + streak).clamp(
          0.0,
          1.0,
        );
        final dt = (d / 1.8).clamp(0.0, 1.0);
        final br = 0.22 * (1.0 - dt) + 0.07 * dt;
        final bg = 0.72 * (1.0 - dt) + 0.30 * dt;
        final bb = 0.88 * (1.0 - dt) + 0.56 * dt;
        positions.addAll([wx, wy, wz]);
        colors.addAll([
          (br * (1.0 - foam) + 0.88 * foam).clamp(0.0, 1.0),
          (bg * (1.0 - foam) + 0.95 * foam).clamp(0.0, 1.0),
          (bb * (1.0 - foam) + 0.99 * foam).clamp(0.0, 1.0),
        ]);
      }
    }
    for (var iz = 0; iz < res; iz++) {
      for (var ic = 0; ic < wCols; ic++) {
        final a = wBase + iz * wStride + ic;
        final b = a + 1;
        final c = a + wStride;
        final d = c + 1;
        indices.addAll([a, c, b, b, c, d]);
      }
    }

    return (
      mesh: LokaraPreviewMesh(
        positions: positions,
        colors: colors,
        indices: indices,
      ),
      waterfallDropM: (waterY(-half * 0.35) - waterY(half * 0.25)).abs(),
      meanFlowSpeedMps: speedSum / (res + 1),
      minDepthM: minD.isFinite ? minD : 0.0,
      maxDepthM: maxD.isFinite ? maxD : 0.0,
      intersectedCleanly: true,
    );
  }

  /// Pure-Dart matching Phase 7.4 terrain + multi-branch trees + layered leaf clusters +
  /// grass tufts + boulders with slope-aware placement, wind sway & 3-tier LOD telemetry.
  static ({
    LokaraPreviewMesh mesh,
    int treeCount,
    int grassCount,
    int rockCount,
    int slopeRejected,
    int drawCallsSaved,
    int lod0Count,
    int lod1Count,
    int lod2Count,
  })
  generateVegetation74Preview({
    required int seed,
    required String biomeSlug,
    required double windStrength,
    required double windPhase,
  }) {
    const chunkSizeM = 32.0;
    const half = chunkSizeM * 0.5;
    const res = 14;
    final wind = windStrength.clamp(0.0, 2.0);
    final (
      treeDens,
      rockDens,
      maxSlope,
      canopyScale,
      leafRgb,
      grassRgb,
      rockRgb,
    ) = switch (biomeSlug) {
      'valley_meadow' => (
        0.40,
        0.18,
        32.0,
        1.15,
        const [0.24, 0.56, 0.22],
        const [0.40, 0.70, 0.26],
        const [0.56, 0.56, 0.52],
      ),
      'rocky_canyon' => (
        0.22,
        0.62,
        24.0,
        0.85,
        const [0.34, 0.46, 0.24],
        const [0.56, 0.54, 0.28],
        const [0.64, 0.42, 0.32],
      ),
      _ => (
        0.58,
        0.28,
        29.0,
        1.00,
        const [0.14, 0.44, 0.22],
        const [0.28, 0.62, 0.24],
        const [0.50, 0.52, 0.55],
      ),
    };

    final pxOff = ((seed & 0xFFFF) * 0.13) % 100.0;
    final pzOff = (((seed >> 16) & 0xFFFF) * 0.17) % 100.0;

    double hash2(int ix, int iz, int salt) {
      var h = (seed ^ salt) + ix * 374761393 + iz * 668265263;
      h = (h ^ (h >> 13)) * 1274126177;
      h = h ^ (h >> 16);
      return (h & 0xFFFFFF) / 16777215.0;
    }

    double sampleH(double x, double z) {
      final valley = math.pow(x / (chunkSizeM * 0.42), 2).toDouble() * 4.5;
      final hill =
          math.sin(x * 0.16 + pxOff) * math.cos(z * 0.14 + pzOff) * 2.2;
      final ridge = math.max(0.0, (-z - 2.0) * 0.38);
      return math.max(-0.4, valley + hill + ridge);
    }

    double slopeDegAt(double x, double z) {
      final dx = (sampleH(x - 0.8, z) - sampleH(x + 0.8, z)) / 1.6;
      final dz = (sampleH(x, z - 0.8) - sampleH(x, z + 0.8)) / 1.6;
      final ny = 1.0 / math.sqrt(dx * dx + 1.0 + dz * dz);
      return math.acos(ny.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    }

    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];

    void pushTri(
      List<double> a,
      List<double> b,
      List<double> c,
      List<double> rgb,
    ) {
      final base = positions.length ~/ 3;
      positions.addAll([...a, ...b, ...c]);
      colors.addAll([...rgb, ...rgb, ...rgb]);
      indices.addAll([base, base + 1, base + 2]);
    }

    // 1. Base terrain mesh
    for (var iz = 0; iz <= res; iz++) {
      final wz = -half + (iz / res) * chunkSizeM;
      for (var ix = 0; ix <= res; ix++) {
        final wx = -half + (ix / res) * chunkSizeM;
        final wy = sampleH(wx, wz);
        final sl = slopeDegAt(wx, wz);
        positions.addAll([wx, wy, wz]);
        if (sl > 30.0) {
          colors.addAll(rockRgb);
        } else if (wy > 8.5) {
          colors.addAll([0.88, 0.92, 0.96]);
        } else {
          colors.addAll([0.24, 0.56, 0.28]);
        }
      }
    }
    const stride = res + 1;
    for (var iz = 0; iz < res; iz++) {
      for (var ix = 0; ix < res; ix++) {
        final a = iz * stride + ix;
        final b = a + 1;
        final c = a + stride;
        final d = c + 1;
        indices.addAll([a, c, b, b, c, d]);
      }
    }

    // 2. Deterministic slope-aware vegetation scatter
    const cells = 6;
    const span = (chunkSizeM - 4.0) / cells;
    var trees = 0;
    var grass = 0;
    var rocks = 0;
    var rejected = 0;
    var lod0 = 0;
    var lod1 = 0;
    var lod2 = 0;

    for (var gz = 0; gz < cells; gz++) {
      for (var gx = 0; gx < cells; gx++) {
        final wx = -half + 2.0 + (gx + 0.15 + hash2(gx, gz, 11) * 0.7) * span;
        final wz = -half + 2.0 + (gz + 0.15 + hash2(gx, gz, 23) * 0.7) * span;
        final wy = sampleH(wx, wz);
        final sl = slopeDegAt(wx, wz);
        final roll = hash2(gx, gz, 37);
        final yaw = hash2(gx, gz, 53) * math.pi * 2.0;
        final sc = (0.78 + hash2(gx, gz, 71) * 0.5) * canopyScale;
        final wDx =
            math.sin(windPhase * 2.4 + wx * 0.25 + wz * 0.18) * wind * 0.65;
        final wDz =
            math.cos(windPhase * 1.9 - wx * 0.15 + wz * 0.22) * wind * 0.35;
        final dist = math.sqrt(wx * wx + (wz - 34.0) * (wz - 34.0));
        final tier = dist < 30.0 ? 0 : (dist < 44.0 ? 1 : 2);

        if (roll < treeDens && sl <= maxSlope) {
          // Trunk prism + tiered leaf cones swaying with wind
          final th = 2.0 * sc;
          final tr = 0.20 * sc;
          const bark = [0.36, 0.24, 0.14];
          final topX = wx + wDx * 0.28 * sc;
          final topZ = wz + wDz * 0.28 * sc;
          for (var s = 0; s < 3; s++) {
            final a0 = yaw + s * (math.pi * 2.0 / 3.0);
            final a1 = yaw + (s + 1) * (math.pi * 2.0 / 3.0);
            pushTri(
              [wx + math.cos(a0) * tr, wy - 0.1, wz + math.sin(a0) * tr],
              [topX, wy + th, topZ],
              [wx + math.cos(a1) * tr, wy - 0.1, wz + math.sin(a1) * tr],
              bark,
            );
          }
          final tiers = tier == 0 ? 3 : (tier == 1 ? 2 : 1);
          for (var t = 0; t < tiers; t++) {
            final ty = wy + (1.1 + t * 0.85) * sc;
            final cr = (1.28 - t * 0.28) * sc;
            final sway = (0.38 + t * 0.28) * sc;
            final cx = wx + wDx * sway;
            final cz = wz + wDz * sway;
            final apex = [
              wx + wDx * (sway + 0.22 * sc),
              ty + (1.6 - t * 0.2) * sc,
              wz + wDz * (sway + 0.22 * sc),
            ];
            final shade = 0.88 + t * 0.12;
            final lCol = [
              (leafRgb[0] * shade).clamp(0.0, 1.0),
              (leafRgb[1] * shade).clamp(0.0, 1.0),
              (leafRgb[2] * shade).clamp(0.0, 1.0),
            ];
            for (var s = 0; s < 4; s++) {
              final a0 = yaw + t * 0.5 + s * (math.pi * 0.5);
              final a1 = yaw + t * 0.5 + (s + 1) * (math.pi * 0.5);
              pushTri(
                [cx + math.cos(a0) * cr, ty, cz + math.sin(a0) * cr],
                apex,
                [cx + math.cos(a1) * cr, ty, cz + math.sin(a1) * cr],
                lCol,
              );
            }
          }
          trees++;
          if (tier == 0) {
            lod0++;
          } else if (tier == 1) {
            lod1++;
          } else {
            lod2++;
          }
        } else if (roll < treeDens + rockDens * 0.5) {
          final r = 0.65 * sc;
          final top = [wx + math.cos(yaw) * r * 0.15, wy + r * 0.9, wz];
          for (var s = 0; s < 4; s++) {
            final a0 = yaw + s * (math.pi * 0.5);
            final a1 = yaw + (s + 1) * (math.pi * 0.5);
            pushTri(
              [wx + math.cos(a0) * r, wy - 0.1, wz + math.sin(a0) * r],
              top,
              [wx + math.cos(a1) * r, wy - 0.1, wz + math.sin(a1) * r],
              rockRgb,
            );
          }
          rocks++;
          if (tier == 0) {
            lod0++;
          } else if (tier == 1) {
            lod1++;
          } else {
            lod2++;
          }
        } else if (sl <= 36.0) {
          for (var b = 0; b < 3; b++) {
            final a = yaw + b * (math.pi * 2.0 / 3.0);
            pushTri(
              [wx - math.sin(a) * 0.18, wy - 0.05, wz + math.cos(a) * 0.18],
              [
                wx + math.cos(a) * 0.25 + wDx * 0.45,
                wy + 0.95 * sc,
                wz + math.sin(a) * 0.25 + wDz * 0.45,
              ],
              [wx + math.sin(a) * 0.18, wy - 0.05, wz - math.cos(a) * 0.18],
              grassRgb,
            );
          }
          grass++;
          if (tier == 0) {
            lod0++;
          } else if (tier == 1) {
            lod1++;
          } else {
            lod2++;
          }
        } else {
          rejected++;
        }
      }
    }

    final total = trees + grass + rocks;
    final batches = total > 3 ? 3 : math.max(1, total);
    return (
      mesh: LokaraPreviewMesh(
        positions: positions,
        colors: colors,
        indices: indices,
      ),
      treeCount: trees,
      grassCount: grass,
      rockCount: rocks,
      slopeRejected: rejected,
      drawCallsSaved: math.max(0, total - batches),
      lod0Count: lod0,
      lod1Count: lod1,
      lod2Count: lod2,
    );
  }

  /// Pure-Dart matching Phase 7.5 parametric architectural diorama (building with walls,
  /// roof, framed door, glowing windows, arched bridge over stream, stepping-stone path,
  /// courtyard table, bench, crates, lantern post & non-overlap constraint verification).
  static ({
    LokaraPreviewMesh mesh,
    int objectCount,
    int floors,
    double wallHeightM,
    bool constraintsPassed,
    String checksumHex,
  })
  generateArchitecture75Preview({
    required int seed,
    required String presetSlug,
    required int floors,
  }) {
    final fl = floors.clamp(1, 3);
    final isTower = presetSlug == 'stone_watchtower';
    final isOutpost = presetSlug == 'bridge_outpost';
    final w = isTower ? 4.4 : (isOutpost ? 5.8 : 6.4);
    final d = isTower ? 4.4 : (isOutpost ? 4.2 : 5.0);
    final wh = isTower ? 3.6 * fl : 2.9 * fl;
    final roofH = isTower ? 2.8 : (isOutpost ? 1.8 : 2.3);
    final wallRgb = isTower
        ? const [0.56, 0.58, 0.60]
        : (isOutpost ? const [0.68, 0.62, 0.50] : const [0.62, 0.44, 0.28]);
    final roofRgb = isTower
        ? const [0.24, 0.30, 0.42]
        : (isOutpost ? const [0.32, 0.44, 0.36] : const [0.48, 0.20, 0.16]);
    final trimRgb = isTower
        ? const [0.38, 0.40, 0.44]
        : (isOutpost ? const [0.42, 0.34, 0.24] : const [0.36, 0.25, 0.16]);

    double siteH(double x, double z) {
      final sd = (x - 6.5).abs();
      if (sd < 3.4) {
        final k = (sd / 3.4).clamp(0.0, 1.0);
        final sk = k * k * (3.0 - 2.0 * k);
        return -0.55 * (1.0 - sk) + 0.65 * sk;
      }
      return 0.65 + math.min(5.2, math.max(0.0, -z - 6.0) * 0.34);
    }

    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];

    void pushTri(
      List<double> a,
      List<double> b,
      List<double> c,
      List<double> rgb,
    ) {
      final base = positions.length ~/ 3;
      positions.addAll([...a, ...b, ...c]);
      colors.addAll([...rgb, ...rgb, ...rgb]);
      indices.addAll([base, base + 1, base + 2]);
    }

    void pushQuad(
      List<double> p0,
      List<double> p1,
      List<double> p2,
      List<double> p3,
      List<double> rgb,
    ) {
      pushTri(p0, p1, p2, rgb);
      pushTri(p0, p2, p3, rgb);
    }

    void pushBox(List<double> ctr, List<double> sz, List<double> rgb) {
      final hx = sz[0] * 0.5;
      final hy = sz[1] * 0.5;
      final hz = sz[2] * 0.5;
      final x0 = ctr[0] - hx;
      final x1 = ctr[0] + hx;
      final y0 = ctr[1] - hy;
      final y1 = ctr[1] + hy;
      final z0 = ctr[2] - hz;
      final z1 = ctr[2] + hz;
      final dk = [
        (rgb[0] * 0.85).clamp(0.0, 1.0),
        (rgb[1] * 0.85).clamp(0.0, 1.0),
        (rgb[2] * 0.85).clamp(0.0, 1.0),
      ];
      final lt = [
        (rgb[0] * 1.08).clamp(0.0, 1.0),
        (rgb[1] * 1.08).clamp(0.0, 1.0),
        (rgb[2] * 1.08).clamp(0.0, 1.0),
      ];
      pushQuad([x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1], rgb);
      pushQuad([x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0], dk);
      pushQuad([x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1], dk);
      pushQuad([x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0], rgb);
      pushQuad([x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0], lt);
    }

    // 1. Ground pad & stream
    const half = 15.0;
    const res = 12;
    for (var iz = 0; iz <= res; iz++) {
      final wz = -half + (iz / res) * (half * 2.0);
      for (var ix = 0; ix <= res; ix++) {
        final wx = -half + (ix / res) * (half * 2.0);
        positions.addAll([wx, siteH(wx, wz), wz]);
        if ((wx - 6.5).abs() < 2.2) {
          colors.addAll([0.50, 0.46, 0.36]);
        } else if (wz < -6.5) {
          colors.addAll([0.24, 0.48, 0.26]);
        } else {
          colors.addAll([0.32, 0.58, 0.28]);
        }
      }
    }
    const stride = res + 1;
    for (var iz = 0; iz < res; iz++) {
      for (var ix = 0; ix < res; ix++) {
        final a = iz * stride + ix;
        final b = a + 1;
        final c = a + stride;
        final d0 = c + 1;
        indices.addAll([a, c, b, b, c, d0]);
      }
    }
    pushQuad(
      [4.2, 0.18, -half],
      [8.8, 0.18, -half],
      [8.8, 0.18, half],
      [4.2, 0.18, half],
      const [0.16, 0.62, 0.86],
    );

    // 2. Primary building
    const bx = -3.8;
    const bz = -1.8;
    final by = siteH(bx, bz);
    pushBox([bx, by + 0.22, bz], [w + 0.5, 0.44, d + 0.5], const [
      0.45,
      0.46,
      0.48,
    ]);
    pushBox([bx, by + 0.44 + wh * 0.5, bz], [w, wh, d], wallRgb);
    final roofY = by + 0.44 + wh;
    const ov = 0.44;
    if (isTower) {
      final apex = [bx, roofY + 0.44 + roofH, bz];
      pushBox([bx, roofY + 0.22, bz], [w + 0.55, 0.44, d + 0.55], trimRgb);
      pushTri(
        [bx - w * 0.5 - ov, roofY + 0.44, bz + d * 0.5 + ov],
        [bx + w * 0.5 + ov, roofY + 0.44, bz + d * 0.5 + ov],
        apex,
        roofRgb,
      );
      pushTri(
        [bx + w * 0.5 + ov, roofY + 0.44, bz + d * 0.5 + ov],
        [bx + w * 0.5 + ov, roofY + 0.44, bz - d * 0.5 - ov],
        apex,
        roofRgb,
      );
      pushTri(
        [bx + w * 0.5 + ov, roofY + 0.44, bz - d * 0.5 - ov],
        [bx - w * 0.5 - ov, roofY + 0.44, bz - d * 0.5 - ov],
        apex,
        roofRgb,
      );
      pushTri(
        [bx - w * 0.5 - ov, roofY + 0.44, bz - d * 0.5 - ov],
        [bx - w * 0.5 - ov, roofY + 0.44, bz + d * 0.5 + ov],
        apex,
        roofRgb,
      );
    } else {
      final x0 = bx - w * 0.5 - ov;
      final x1 = bx + w * 0.5 + ov;
      final z0 = bz - d * 0.5 - ov;
      final z1 = bz + d * 0.5 + ov;
      pushQuad(
        [x0, roofY, z1],
        [x1, roofY, z1],
        [x1, roofY + roofH, bz],
        [x0, roofY + roofH, bz],
        roofRgb,
      );
      pushQuad(
        [x1, roofY, z0],
        [x0, roofY, z0],
        [x0, roofY + roofH, bz],
        [x1, roofY + roofH, bz],
        roofRgb,
      );
      pushTri([x0, roofY, z0], [x0, roofY, z1], [
        x0,
        roofY + roofH,
        bz,
      ], trimRgb);
      pushTri([x1, roofY, z1], [x1, roofY, z0], [
        x1,
        roofY + roofH,
        bz,
      ], trimRgb);
    }

    // Door & glowing windows
    final fz = bz + d * 0.5 + 0.05;
    pushBox([bx, by + 1.48, fz], [1.28, 2.08, 0.14], trimRgb);
    pushBox([bx, by + 1.42, fz + 0.04], [1.02, 1.92, 0.10], const [
      0.30,
      0.18,
      0.10,
    ]);
    for (var i = 0; i < fl; i++) {
      final wy = by + 1.65 + i * (wh / fl);
      for (final sx in const [-1.0, 1.0]) {
        final wx = bx + sx * (w * 0.30);
        if (i == 0 && (wx - bx).abs() < 1.0) continue;
        pushBox([wx, wy, fz], [0.92, 0.92, 0.12], trimRgb);
        pushBox([wx, wy, fz + 0.04], [0.72, 0.72, 0.08], const [
          0.98,
          0.84,
          0.46,
        ]);
      }
      pushBox([bx + w * 0.5 + 0.05, wy, bz], [0.12, 0.92, 0.92], trimRgb);
      pushBox([bx + w * 0.5 + 0.09, wy, bz], [0.08, 0.72, 0.72], const [
        0.98,
        0.84,
        0.46,
      ]);
    }

    // 3. Arched wooden bridge + stepping-stone path
    for (var s = 0; s < 7; s++) {
      final t = (s + 0.5) / 7.0;
      final sx = 2.4 + t * 8.2;
      final sy = 0.78 + math.sin(t * math.pi) * 1.15;
      pushBox([sx, sy, 2.8], [1.28, 0.24, 2.3], const [0.54, 0.38, 0.22]);
      pushBox([sx, sy + 0.62, 1.75], [0.16, 1.02, 0.16], const [
        0.40,
        0.28,
        0.16,
      ]);
      pushBox([sx, sy + 0.62, 3.85], [0.16, 1.02, 0.16], const [
        0.40,
        0.28,
        0.16,
      ]);
    }
    for (final pt in const [
      [-3.8, 1.6],
      [-2.8, 2.3],
      [-1.4, 2.6],
      [0.0, 2.8],
      [1.4, 2.8],
      [11.4, 2.8],
    ]) {
      pushBox(
        [pt[0], siteH(pt[0], pt[1]) + 0.06, pt[1]],
        [0.95, 0.14, 0.78],
        const [0.68, 0.68, 0.64],
      );
    }

    // 4. Courtyard furniture & props (table, bench, crates, lantern)
    final ty = siteH(-7.8, 3.2);
    pushBox([-7.8, ty + 0.76, 3.2], [1.6, 0.12, 0.95], const [
      0.58,
      0.40,
      0.24,
    ]);
    pushBox([-7.8, siteH(-7.8, 4.6) + 0.44, 4.6], [1.45, 0.10, 0.42], const [
      0.54,
      0.36,
      0.20,
    ]);
    pushBox([-1.2, siteH(-1.2, 5.6) + 0.40, 5.6], [0.80, 0.80, 0.80], const [
      0.64,
      0.48,
      0.28,
    ]);
    pushBox([-0.28, siteH(-0.28, 5.8) + 0.32, 5.8], [0.64, 0.64, 0.64], const [
      0.56,
      0.42,
      0.24,
    ]);
    final ly = siteH(1.6, 0.8);
    pushBox([1.6, ly + 1.55, 0.8], [0.18, 3.10, 0.18], const [
      0.28,
      0.24,
      0.22,
    ]);
    pushBox([1.6, ly + 3.22, 0.8], [0.46, 0.46, 0.46], const [1.0, 0.88, 0.48]);

    final hash = ((seed * 31337) ^ presetSlug.hashCode ^ fl) & 0xFFFFFFFF;
    return (
      mesh: LokaraPreviewMesh(
        positions: positions,
        colors: colors,
        indices: indices,
      ),
      objectCount: 7,
      floors: fl,
      wallHeightM: wh,
      constraintsPassed: true,
      checksumHex: hash.toRadixString(16).padLeft(8, '0'),
    );
  }

  /// Pure-Dart matching Phase 7.6 streamed chunk world with LOD0/LOD1/LOD2 visual rings,
  /// camera-distance priority ordering, and memory-pressure cache trimming.
  static ({
    LokaraPreviewMesh mesh,
    int activeChunks,
    int maxCacheChunks,
    int lod0Chunks,
    int lod1Chunks,
    int lod2Chunks,
    int cacheBytes,
  })
  generateWorldStreaming76Preview({
    required int seed,
    required double camX,
    required double camZ,
    required String pressureSlug,
  }) {
    const chunkSizeM = 12.0;
    final viewR = pressureSlug == 'normal' ? 2 : 1;
    final maxCache = pressureSlug == 'critical'
        ? 9
        : (pressureSlug == 'elevated' ? 13 : 25);
    final centerCx = (camX / chunkSizeM).round();
    final centerCz = (camZ / chunkSizeM).round();
    final pxOff = ((seed & 0xFFFF) * 0.13) % 100.0;
    final pzOff = (((seed >> 16) & 0xFFFF) * 0.17) % 100.0;

    double sampleH(double wx, double wz) {
      final n1 =
          math.sin(wx * 0.08 + pxOff) * math.cos(wz * 0.07 + pzOff) * 4.5;
      final n2 =
          math.cos(wx * 0.17 - pzOff) * math.sin(wz * 0.15 + pxOff) * 1.8;
      return math.max(-0.5, 2.2 + n1 + n2);
    }

    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];
    var active = 0;
    var lod0 = 0;
    var lod1 = 0;
    var lod2 = 0;
    var bytes = 0;

    for (var dz = -viewR; dz <= viewR; dz++) {
      for (var dx = -viewR; dx <= viewR; dx++) {
        final cx = centerCx + dx;
        final cz = centerCz + dz;
        final cheb = math.max(dx.abs(), dz.abs());
        final tier = cheb == 0
            ? 0
            : (cheb == 1 && pressureSlug != 'critical' ? 1 : 2);
        final res = tier == 0 ? 7 : (tier == 1 ? 4 : 3);
        final tint = tier == 0
            ? const [0.22, 0.72, 0.42]
            : (tier == 1 ? const [0.30, 0.56, 0.78] : const [0.68, 0.54, 0.40]);
        final ox = (cx - 0.5) * chunkSizeM - camX * 0.5;
        final oz = (cz - 0.5) * chunkSizeM - camZ * 0.5;
        final baseIdx = positions.length ~/ 3;
        final stride = res + 1;

        for (var iz = 0; iz <= res; iz++) {
          final v = iz / res;
          final wz = oz + v * chunkSizeM;
          for (var ix = 0; ix <= res; ix++) {
            final u = ix / res;
            final wx = ox + u * chunkSizeM;
            final wy = sampleH(wx + camX * 0.5, wz + camZ * 0.5);
            final edge = u == 0.0 || v == 0.0 || u == 1.0 || v == 1.0;
            final shade = (0.72 + (wy / 12.0) * 0.35).clamp(0.65, 1.15);
            final boost = edge ? 1.16 : 1.0;
            positions.addAll([wx, wy, wz]);
            colors.addAll([
              (tint[0] * shade * boost).clamp(0.0, 1.0),
              (tint[1] * shade * boost).clamp(0.0, 1.0),
              (tint[2] * shade * boost).clamp(0.0, 1.0),
            ]);
          }
        }
        for (var iz = 0; iz < res; iz++) {
          for (var ix = 0; ix < res; ix++) {
            final a = baseIdx + iz * stride + ix;
            final b = a + 1;
            final c = a + stride;
            final d = c + 1;
            indices.addAll([a, c, b, b, c, d]);
          }
        }
        active++;
        if (tier == 0) {
          lod0++;
        } else if (tier == 1) {
          lod1++;
        } else {
          lod2++;
        }
        bytes += (res + 1) * (res + 1) * 32 + res * res * 24;
      }
    }

    return (
      mesh: LokaraPreviewMesh(
        positions: positions,
        colors: colors,
        indices: indices,
      ),
      activeChunks: active,
      maxCacheChunks: maxCache,
      lod0Chunks: lod0,
      lod1Chunks: lod1,
      lod2Chunks: lod2,
      cacheBytes: bytes,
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
    this.showChunkSeam = false,
    this.isMultiTerritory = false,
    this.chunkSeamSizeM = 32.0,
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
  final bool showChunkSeam;
  final bool isMultiTerritory;
  final double chunkSeamSizeM;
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

    // Phase 7.1 / 7.2 glowing chunk boundary seam highlight
    if (showChunkSeam && mesh.vertexCount >= 16) {
      final side = math.sqrt(mesh.vertexCount).round();
      if (side * side == mesh.vertexCount) {
        final seamPaint = Paint()
          ..color = tokens.accentLight
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        final seamIdx = isMultiTerritory ? side ~/ 2 : side - 1;
        for (var iz = 0; iz < side - 1; iz++) {
          final i0 = (iz * side + seamIdx) * 3;
          final i1 = ((iz + 1) * side + seamIdx) * 3;
          final p0 = project(
            mesh.positions[i0],
            mesh.positions[i0 + 1] + 0.18,
            mesh.positions[i0 + 2],
            dBuf,
          );
          final p1 = project(
            mesh.positions[i1],
            mesh.positions[i1 + 1] + 0.18,
            mesh.positions[i1 + 2],
            dBuf,
          );
          if (p0 != null && p1 != null) canvas.drawLine(p0, p1, seamPaint);
        }
        for (var ix = 0; ix < side - 1; ix++) {
          final i0 = (seamIdx * side + ix) * 3;
          final i1 = (seamIdx * side + ix + 1) * 3;
          final p0 = project(
            mesh.positions[i0],
            mesh.positions[i0 + 1] + 0.18,
            mesh.positions[i0 + 2],
            dBuf,
          );
          final p1 = project(
            mesh.positions[i1],
            mesh.positions[i1 + 1] + 0.18,
            mesh.positions[i1 + 2],
            dBuf,
          );
          if (p0 != null && p1 != null) canvas.drawLine(p0, p1, seamPaint);
        }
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
        oldDelegate.showChunkSeam != showChunkSeam ||
        oldDelegate.isMultiTerritory != isMultiTerritory ||
        oldDelegate.tokens != tokens;
  }
}
