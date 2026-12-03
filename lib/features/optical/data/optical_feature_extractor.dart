import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:spy_sense/core/ml/reflection_classifier.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';

/// Result of validating and normalizing an incoming camera frame before
/// reflection extraction.
class OpticalImageQuality {
  const OpticalImageQuality({
    required this.isAcceptable,
    required this.meanBrightness,
    required this.sharpnessScore,
    required this.qualityScore,
    required this.warnings,
    this.screenGlareDetected = false,
    this.glareCoverage = 0.0,
    this.lightingLabel = 'Good',
  });

  final bool isAcceptable;
  final double meanBrightness;
  final double sharpnessScore;
  final double qualityScore;
  final List<String> warnings;

  /// True when broad, flat specular bloom (such as a torch reflecting off a
  /// TV, monitor, mirror, or glass pane) is detected in the frame.
  final bool screenGlareDetected;

  /// Fraction (0..1) of the frame covered by broad specular glare.
  final double glareCoverage;

  /// Plain-English lighting summary for the user.
  final String lightingLabel;
}

/// Extracted optical glint candidate ready for ML classification and display.
class OpticalCandidateResult {
  const OpticalCandidateResult({
    required this.candidateId,
    required this.features,
    required this.prediction,
    required this.quality,
    required this.centerXNorm,
    required this.centerYNorm,
    required this.cropPngBytes,
    required this.capturedAt,
    required this.angleLabel,
    required this.torchUsed,
    required this.cameraOrientation,
    this.glareSuppressed = false,
  });

  final String candidateId;
  final ReflectionFeatureVector features;
  final ReflectionPrediction? prediction;
  final OpticalImageQuality quality;
  final double centerXNorm;
  final double centerYNorm;
  final Uint8List cropPngBytes;
  final DateTime capturedAt;
  final String angleLabel;
  final bool torchUsed;
  final String cameraOrientation;

  /// Whether broad screen/torch glare was detected and suppressed during
  /// normalization before scoring this candidate.
  final bool glareSuppressed;
}

class _RawGlintRegion {
  const _RawGlintRegion({
    required this.cx,
    required this.cy,
    required this.area,
    required this.circularity,
    required this.aspectRatio,
    required this.meanIntensity,
    required this.brightnessDiff,
    required this.minX,
    required this.minY,
    required this.maxX,
    required this.maxY,
  });

  final double cx;
  final double cy;
  final double area;
  final double circularity;
  final double aspectRatio;
  final double meanIntensity;
  final double brightnessDiff;
  final int minX;
  final int minY;
  final int maxX;
  final int maxY;
}

class _NormalizedFrameData {
  const _NormalizedFrameData({
    required this.rawLuma,
    required this.normalizedLuma,
    required this.glareSuppressedLuma,
    required this.glareCoverage,
    required this.screenGlareDetected,
  });

  final Float64List rawLuma;
  final Float64List normalizedLuma;
  final Float64List glareSuppressedLuma;
  final double glareCoverage;
  final bool screenGlareDetected;
}

/// Pure-Dart image normalizer, glare/screen-reflection compensator, quality
/// evaluator, and reflection candidate feature extractor.
class OpticalFeatureExtractor {
  const OpticalFeatureExtractor();

  static const int _analysisWidth = 320;

  /// Evaluates brightness, sharpness, and broad screen/torch glare of a decoded frame.
  OpticalImageQuality checkQuality(img.Image frame) {
    final resized = _resizeForAnalysis(frame);
    final luma = _computeLuminanceGrid(resized);
    return _checkLumaQuality(
      luma: luma,
      width: resized.width,
      height: resized.height,
      origWidth: frame.width,
      origHeight: frame.height,
    );
  }

  OpticalImageQuality _checkLumaQuality({
    required Float64List luma,
    required int width,
    required int height,
    required int origWidth,
    required int origHeight,
  }) {
    var sumLuma = 0.0;
    var gradSum = 0.0;
    var gradCount = 0;
    var flatBrightPixels = 0;

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final idx = y * width + x;
        final val = luma[idx];
        sumLuma += val;
        if (x + 1 < width && y + 1 < height) {
          final dx = (luma[idx + 1] - val).abs();
          final dy = (luma[(y + 1) * width + x] - val).abs();
          final g = dx + dy;
          gradSum += g;
          gradCount++;
          if (val >= 220.0 && g < 14.0) {
            flatBrightPixels++;
          }
        }
      }
    }

    final totalPixels = width * height;
    final meanLuma = sumLuma / totalPixels;
    final meanGrad = gradCount > 0 ? gradSum / gradCount : 0.0;
    final glareCoverage =
        gradCount > 0 ? (flatBrightPixels / gradCount).clamp(0.0, 1.0) : 0.0;
    final screenGlareDetected = glareCoverage >= 0.035;

    final warnings = <String>[];
    String lightingLabel = 'Good';

    if (origWidth < 160 || origHeight < 120) {
      warnings.add('Image resolution is too low to inspect clearly.');
    }
    if (meanLuma < 10.0) {
      lightingLabel = 'Too Dark';
      warnings.add('Too dark — turn on the flashlight or move closer.');
    } else if (meanLuma > 246.0) {
      lightingLabel = 'Too Bright';
      warnings.add('Too bright — angle slightly away from direct light.');
    } else if (screenGlareDetected) {
      lightingLabel = 'Screen Glare';
      warnings.add(
        'Screen or glass glare detected — tilt your phone slightly to the side.',
      );
    }
    if (meanGrad < 3.0) {
      warnings.add('Image is blurry — hold steady for a moment.');
    }

    final exposureScore =
        (1.0 - ((meanLuma - 120.0).abs() / 135.0)).clamp(0.0, 1.0);
    final sharpNorm = (meanGrad / 24.0).clamp(0.0, 1.0);
    final glarePenalty = screenGlareDetected ? 0.15 : 0.0;
    final qualityScore =
        (0.45 * exposureScore + 0.55 * sharpNorm - glarePenalty).clamp(0.0, 1.0);

    return OpticalImageQuality(
      isAcceptable: warnings.isEmpty,
      meanBrightness: meanLuma,
      sharpnessScore: sharpNorm,
      qualityScore: qualityScore,
      warnings: warnings,
      screenGlareDetected: screenGlareDetected,
      glareCoverage: glareCoverage,
      lightingLabel: lightingLabel,
    );
  }

  /// Normalizes frame luminance (robust percentile stretch) and suppresses broad
  /// torch/screen glare via integral-image local background subtraction so raw
  /// exposure shifts do not distort ML features.
  _NormalizedFrameData _normalizeFrame(
    Float64List rawLuma,
    int width,
    int height,
  ) {
    final n = rawLuma.length;
    if (n == 0) {
      return _NormalizedFrameData(
        rawLuma: rawLuma,
        normalizedLuma: rawLuma,
        glareSuppressedLuma: rawLuma,
        glareCoverage: 0.0,
        screenGlareDetected: false,
      );
    }

    // Build a 256-bin histogram for O(N) percentile calculation.
    final hist = Int32List(256);
    for (var i = 0; i < n; i++) {
      final bin = rawLuma[i].round().clamp(0, 255);
      hist[bin]++;
    }

    final lowTarget = (n * 0.02).round();
    final highTarget = (n * 0.98).round();
    var cum = 0;
    var pLow = 0;
    var pHigh = 255;
    var foundLow = false;
    for (var b = 0; b < 256; b++) {
      cum += hist[b];
      if (!foundLow && cum >= lowTarget) {
        pLow = b;
        foundLow = true;
      }
      if (cum >= highTarget) {
        pHigh = b;
        break;
      }
    }

    // Keep a minimum denominator so uniform pitch-dark frames don't blow up noise.
    final span = math.max(64.0, (pHigh - pLow).toDouble());
    final normalized = Float64List(n);
    for (var i = 0; i < n; i++) {
      normalized[i] = (((rawLuma[i] - pLow) / span) * 255.0).clamp(0.0, 255.0);
    }

    // Compute local mean illumination using a fast summed-area table (radius = 16 px)
    // to separate broad screen/wall torch glare from compact lens glints.
    final localMean = _boxMean(normalized, width, height, radius: 16);
    final glareSuppressed = Float64List(n);
    var broadGlarePixels = 0;

    for (var i = 0; i < n; i++) {
      final bg = localMean[i];
      // Preserve true bright peak when local background is moderate, but subtract
      // broad specular wash where local background itself is very bright.
      final glareExcess = math.max(0.0, bg - 110.0) * 0.85;
      glareSuppressed[i] = (normalized[i] - glareExcess).clamp(0.0, 255.0);
      if (rawLuma[i] >= 220.0 && bg >= 175.0) {
        broadGlarePixels++;
      }
    }

    final glareCoverage = (broadGlarePixels / n).clamp(0.0, 1.0);
    return _NormalizedFrameData(
      rawLuma: rawLuma,
      normalizedLuma: normalized,
      glareSuppressedLuma: glareSuppressed,
      glareCoverage: glareCoverage,
      screenGlareDetected: glareCoverage >= 0.035,
    );
  }

  /// Fast O(W*H) integral-image box filter for local illumination estimation.
  Float64List _boxMean(
    Float64List src,
    int w,
    int h, {
    required int radius,
  }) {
    final stride = w + 1;
    final integral = Float64List((w + 1) * (h + 1));
    for (var y = 1; y <= h; y++) {
      var rowSum = 0.0;
      final srcRow = (y - 1) * w;
      final intRow = y * stride;
      final prevRow = (y - 1) * stride;
      for (var x = 1; x <= w; x++) {
        rowSum += src[srcRow + (x - 1)];
        integral[intRow + x] = integral[prevRow + x] + rowSum;
      }
    }

    final out = Float64List(w * h);
    for (var y = 0; y < h; y++) {
      final y0 = math.max(0, y - radius);
      final y1 = math.min(h - 1, y + radius);
      for (var x = 0; x < w; x++) {
        final x0 = math.max(0, x - radius);
        final x1 = math.min(w - 1, x + radius);
        final count = (x1 - x0 + 1) * (y1 - y0 + 1);
        final sum = integral[(y1 + 1) * stride + (x1 + 1)] -
            integral[y0 * stride + (x1 + 1)] -
            integral[(y1 + 1) * stride + x0] +
            integral[y0 * stride + x0];
        out[y * w + x] = sum / count;
      }
    }
    return out;
  }

  /// Fast live-stream analyzer that works directly on a grayscale/Y-plane buffer
  /// (e.g. from `CameraImage`) without JPEG encoding/decoding overhead.
  Future<OpticalCandidateResult?> analyzeLiveLumaFrame({
    required Uint8List yPlaneBytes,
    required int width,
    required int height,
    required int rowStride,
    ReflectionClassifier? classifier,
    required String angleLabel,
    required bool torchUsed,
    required String cameraOrientation,
    double? motionMagnitude,
  }) async {
    if (width < 32 || height < 32 || yPlaneBytes.isEmpty) {
      return null;
    }

    // Downsample directly into the 320px analysis grid.
    final targetW = math.min(_analysisWidth, width);
    final scale = width / targetW;
    final targetH = math.max(24, (height / scale).round());
    final rawLuma = Float64List(targetW * targetH);

    for (var ty = 0; ty < targetH; ty++) {
      final sy = math.min(height - 1, (ty * scale).floor());
      final rowOffset = sy * rowStride;
      for (var tx = 0; tx < targetW; tx++) {
        final sx = math.min(width - 1, (tx * scale).floor());
        final idx = rowOffset + sx;
        rawLuma[ty * targetW + tx] =
            idx < yPlaneBytes.length ? yPlaneBytes[idx].toDouble() : 0.0;
      }
    }

    final quality = _checkLumaQuality(
      luma: rawLuma,
      width: targetW,
      height: targetH,
      origWidth: width,
      origHeight: height,
    );
    final norm = _normalizeFrame(rawLuma, targetW, targetH);
    final regions = _extractRegionsFromNormalized(
      norm,
      targetW,
      targetH,
    );
    if (regions.isEmpty) {
      return null;
    }

    final region = regions.first;
    final features = ReflectionFeatureVector(
      brightnessDiff: region.brightnessDiff,
      glintArea: region.area,
      glintCircularity: region.circularity,
      glintAspectRatio: region.aspectRatio,
      glintIntensity: region.meanIntensity,
      persistence: null,
      angleConsistency: null,
      motionMagnitude: motionMagnitude,
    );
    ReflectionPrediction? prediction;
    if (classifier != null) {
      final rgbImage = img.Image(width: targetW, height: targetH);
      for (var y = 0; y < targetH; y++) {
        for (var x = 0; x < targetW; x++) {
          final v = rawLuma[y * targetW + x].round().clamp(0, 255);
          rgbImage.setPixelRgb(x, y, v, v, v);
        }
      }
      prediction = await classifier.predictImage(rgbImage);
    }
    final cropPng = _cropFromLumaPng(
      rawLuma,
      targetW,
      targetH,
      region,
    );

    return OpticalCandidateResult(
      candidateId: 'LIVE-${DateTime.now().millisecondsSinceEpoch}',
      features: features,
      prediction: prediction,
      quality: quality,
      centerXNorm: (region.cx / targetW).clamp(0.0, 1.0),
      centerYNorm: (region.cy / targetH).clamp(0.0, 1.0),
      cropPngBytes: cropPng,
      capturedAt: DateTime.now(),
      angleLabel: angleLabel,
      torchUsed: torchUsed,
      cameraOrientation: cameraOrientation,
      glareSuppressed: norm.screenGlareDetected,
    );
  }

  /// Extracts and classifies reflection candidates from one or more encoded
  /// image frames, normalizing each frame and optionally comparing against a
  /// normalized torch-OFF reference frame.
  Future<List<OpticalCandidateResult>> analyzeBurst({
    required List<Uint8List> frameBytesList,
    Uint8List? torchOffReferenceBytes,
    ReflectionClassifier? classifier,
    required String angleLabel,
    required bool torchUsed,
    required String cameraOrientation,
    double? motionMagnitude,
    int maxCandidates = 6,
  }) async {
    if (frameBytesList.isEmpty) {
      return const [];
    }

    final decodedFrames = <img.Image>[];
    for (final bytes in frameBytesList) {
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        decodedFrames.add(decoded);
      }
    }
    if (decodedFrames.isEmpty) {
      return const [];
    }

    img.Image? offRefResized;
    Float64List? offRefNormalizedLuma;
    if (torchOffReferenceBytes != null) {
      final offDecoded = img.decodeImage(torchOffReferenceBytes);
      if (offDecoded != null) {
        offRefResized = _resizeForAnalysis(offDecoded);
        final offRaw = _computeLuminanceGrid(offRefResized);
        offRefNormalizedLuma = _normalizeFrame(
          offRaw,
          offRefResized.width,
          offRefResized.height,
        ).glareSuppressedLuma;
      }
    }

    final primaryFrame = decodedFrames.first;
    final quality = checkQuality(primaryFrame);
    final primaryResized = _resizeForAnalysis(primaryFrame);
    final perFrameRegions = <List<_RawGlintRegion>>[];
    var anyGlareSuppressed = quality.screenGlareDetected;

    for (var fIdx = 0; fIdx < decodedFrames.length; fIdx++) {
      final resized =
          fIdx == 0 ? primaryResized : _resizeForAnalysis(decodedFrames[fIdx]);
      final rawLuma = _computeLuminanceGrid(resized);
      final norm = _normalizeFrame(rawLuma, resized.width, resized.height);
      if (norm.screenGlareDetected) {
        anyGlareSuppressed = true;
      }
      perFrameRegions.add(
        _extractRegionsFromNormalized(
          norm,
          resized.width,
          resized.height,
          offRefLuma: fIdx == 0 ? offRefNormalizedLuma : null,
          offW: offRefResized?.width,
          offH: offRefResized?.height,
        ),
      );
    }

    final primaryRegions = perFrameRegions.first;
    if (primaryRegions.isEmpty) {
      return const [];
    }

    final results = <OpticalCandidateResult>[];
    final totalFrames = perFrameRegions.length;

    for (var i = 0; i < math.min(maxCandidates, primaryRegions.length); i++) {
      final region = primaryRegions[i];

      // Track matching region across frames in the burst.
      double? persistence;
      double? angleConsistency;
      if (totalFrames >= 2) {
        var matchedCount = 1;
        final circularities = <double>[region.circularity];
        final contrasts = <double>[region.brightnessDiff];

        for (var f = 1; f < totalFrames; f++) {
          _RawGlintRegion? bestMatch;
          var bestDist = 20.0;
          for (final other in perFrameRegions[f]) {
            final dx = other.cx - region.cx;
            final dy = other.cy - region.cy;
            final dist = math.sqrt(dx * dx + dy * dy);
            if (dist <= bestDist) {
              bestDist = dist;
              bestMatch = other;
            }
          }
          if (bestMatch != null) {
            matchedCount++;
            circularities.add(bestMatch.circularity);
            contrasts.add(bestMatch.brightnessDiff);
          }
        }

        persistence = (matchedCount / totalFrames).clamp(0.0, 1.0);
        if (circularities.length >= 2) {
          final circStd = _stdDev(circularities);
          final contrastStd = _stdDev(contrasts) / 100.0;
          angleConsistency =
              (1.0 - (circStd + contrastStd * 0.5)).clamp(0.0, 1.0);
        }
      }

      final features = ReflectionFeatureVector(
        brightnessDiff: region.brightnessDiff,
        glintArea: region.area,
        glintCircularity: region.circularity,
        glintAspectRatio: region.aspectRatio,
        glintIntensity: region.meanIntensity,
        persistence: persistence,
        angleConsistency: angleConsistency,
        motionMagnitude: motionMagnitude,
      );

      final prediction = classifier == null
          ? null
          : await classifier.predictImage(primaryFrame);
      final cropPng = _cropCandidatePng(
        primaryFrame,
        primaryResized.width,
        primaryResized.height,
        region,
      );

      results.add(
        OpticalCandidateResult(
          candidateId: 'OPT-${DateTime.now().millisecondsSinceEpoch}-${i + 1}',
          features: features,
          prediction: prediction,
          quality: quality,
          centerXNorm: (region.cx / primaryResized.width).clamp(0.0, 1.0),
          centerYNorm: (region.cy / primaryResized.height).clamp(0.0, 1.0),
          cropPngBytes: cropPng,
          capturedAt: DateTime.now(),
          angleLabel: angleLabel,
          torchUsed: torchUsed,
          cameraOrientation: cameraOrientation,
          glareSuppressed: anyGlareSuppressed,
        ),
      );
    }

    return results;
  }

  img.Image _resizeForAnalysis(img.Image src) {
    if (src.width <= _analysisWidth) {
      return src;
    }
    return img.copyResize(src, width: _analysisWidth);
  }

  Float64List _computeLuminanceGrid(img.Image image) {
    final w = image.width;
    final h = image.height;
    final out = Float64List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = image.getPixel(x, y);
        out[y * w + x] = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      }
    }
    return out;
  }

  List<_RawGlintRegion> _extractRegionsFromNormalized(
    _NormalizedFrameData norm,
    int w,
    int h, {
    Float64List? offRefLuma,
    int? offW,
    int? offH,
  }) {
    final luma = norm.glareSuppressedLuma;

    var sum = 0.0;
    for (final v in luma) {
      sum += v;
    }
    final meanLuma = sum / luma.length;

    var varSum = 0.0;
    for (final v in luma) {
      final d = v - meanLuma;
      varSum += d * d;
    }
    final stdLuma = math.sqrt(varSum / luma.length);
    final threshold = math.max(150.0, math.min(242.0, meanLuma + 1.8 * stdLuma));

    final visited = Uint8List(w * h);
    final regions = <_RawGlintRegion>[];
    final queue = <int>[];

    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final startIdx = y * w + x;
        if (visited[startIdx] != 0 || luma[startIdx] < threshold) continue;

        visited[startIdx] = 1;
        queue.clear();
        queue.add(startIdx);

        var head = 0;
        var area = 0;
        var boundary = 0;
        var sumX = 0.0;
        var sumY = 0.0;
        var sumIntensity = 0.0;
        var minX = x;
        var maxX = x;
        var minY = y;
        var maxY = y;

        while (head < queue.length) {
          final curr = queue[head++];
          final cx = curr % w;
          final cy = curr ~/ w;
          area++;
          sumX += cx;
          sumY += cy;
          sumIntensity += luma[curr];
          if (cx < minX) minX = cx;
          if (cx > maxX) maxX = cx;
          if (cy < minY) minY = cy;
          if (cy > maxY) maxY = cy;

          var isBoundary = false;
          for (final offset in [-1, 1, -w, w]) {
            final nx = cx + (offset == -1 ? -1 : (offset == 1 ? 1 : 0));
            final ny = cy + (offset == -w ? -1 : (offset == w ? 1 : 0));
            if (nx < 0 || nx >= w || ny < 0 || ny >= h) {
              isBoundary = true;
              continue;
            }
            final nIdx = ny * w + nx;
            if (luma[nIdx] < threshold) {
              isBoundary = true;
            } else if (visited[nIdx] == 0) {
              visited[nIdx] = 1;
              queue.add(nIdx);
            }
          }
          if (isBoundary) boundary++;
        }

        // Reject broad screen/lamp glare (> 500 px) and single-pixel noise (< 2 px).
        if (area < 2 || area > 500) continue;

        final meanInt = sumIntensity / area;
        final bgRing = _localRingMean(
          luma: luma,
          w: w,
          h: h,
          minX: minX,
          maxX: maxX,
          minY: minY,
          maxY: maxY,
          threshold: threshold,
        );

        var diff = (meanInt - bgRing).clamp(0.0, 255.0);
        if (offRefLuma != null && offW == w && offH == h) {
          final cxInt = (sumX / area).round().clamp(0, w - 1);
          final cyInt = (sumY / area).round().clamp(0, h - 1);
          final offVal = offRefLuma[cyInt * w + cxInt];
          final offDiff = (meanInt - offVal).clamp(0.0, 255.0);
          if (offDiff > diff) diff = offDiff;
        }

        if (diff < 18.0) continue;

        final bw = (maxX - minX + 1).toDouble();
        final bh = (maxY - minY + 1).toDouble();
        final aspect = bw / math.max(1.0, bh);
        final effectivePerim =
            math.max(boundary.toDouble(), 2.0 * math.sqrt(math.pi * area));
        final circularity =
            ((4.0 * math.pi * area) / (effectivePerim * effectivePerim))
                .clamp(0.0, 1.0);

        regions.add(
          _RawGlintRegion(
            cx: sumX / area,
            cy: sumY / area,
            area: area.toDouble(),
            circularity: circularity,
            aspectRatio: aspect,
            meanIntensity: meanInt,
            brightnessDiff: diff,
            minX: minX,
            minY: minY,
            maxX: maxX,
            maxY: maxY,
          ),
        );
      }
    }

    regions.sort((a, b) => (b.brightnessDiff * b.circularity)
        .compareTo(a.brightnessDiff * a.circularity));
    return regions;
  }

  double _localRingMean({
    required Float64List luma,
    required int w,
    required int h,
    required int minX,
    required int maxX,
    required int minY,
    required int maxY,
    required double threshold,
  }) {
    final x0 = math.max(0, minX - 6);
    final x1 = math.min(w - 1, maxX + 6);
    final y0 = math.max(0, minY - 6);
    final y1 = math.min(h - 1, maxY + 6);

    var sum = 0.0;
    var count = 0;
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        if (x >= minX && x <= maxX && y >= minY && y <= maxY) continue;
        final val = luma[y * w + x];
        if (val < threshold) {
          sum += val;
          count++;
        }
      }
    }
    return count > 0 ? sum / count : 0.0;
  }

  Uint8List _cropCandidatePng(
    img.Image original,
    int analysisW,
    int analysisH,
    _RawGlintRegion region,
  ) {
    final scaleX = original.width / analysisW;
    final scaleY = original.height / analysisH;
    final padX = (18 * scaleX).round();
    final padY = (18 * scaleY).round();

    final left = math.max(0, (region.minX * scaleX).round() - padX);
    final top = math.max(0, (region.minY * scaleY).round() - padY);
    final right =
        math.min(original.width - 1, (region.maxX * scaleX).round() + padX);
    final bottom =
        math.min(original.height - 1, (region.maxY * scaleY).round() + padY);

    final cropW = math.max(24, right - left + 1);
    final cropH = math.max(24, bottom - top + 1);
    final cropped = img.copyCrop(
      original,
      x: left,
      y: top,
      width: math.min(cropW, original.width - left),
      height: math.min(cropH, original.height - top),
    );
    final thumb = img.copyResize(cropped, width: 96);
    return Uint8List.fromList(img.encodePng(thumb));
  }

  Uint8List _cropFromLumaPng(
    Float64List luma,
    int w,
    int h,
    _RawGlintRegion region,
  ) {
    final left = math.max(0, region.minX - 18);
    final top = math.max(0, region.minY - 18);
    final right = math.min(w - 1, region.maxX + 18);
    final bottom = math.min(h - 1, region.maxY + 18);
    final cropW = math.max(16, right - left + 1);
    final cropH = math.max(16, bottom - top + 1);

    final out = img.Image(width: cropW, height: cropH);
    for (var y = 0; y < cropH; y++) {
      final sy = math.min(h - 1, top + y);
      for (var x = 0; x < cropW; x++) {
        final sx = math.min(w - 1, left + x);
        final v = luma[sy * w + sx].round().clamp(0, 255);
        out.setPixelRgb(x, y, v, v, v);
      }
    }
    final thumb = img.copyResize(out, width: 96);
    return Uint8List.fromList(img.encodePng(thumb));
  }

  double _stdDev(List<double> values) {
    if (values.length < 2) return 0.0;
    final mean = values.reduce((a, b) => a + b) / values.length;
    var sq = 0.0;
    for (final v in values) {
      final d = v - mean;
      sq += d * d;
    }
    return math.sqrt(sq / values.length);
  }
}
