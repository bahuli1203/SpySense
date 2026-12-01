import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:spy_sense/core/ml/reflection_classifier.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';

/// Result of validating an incoming camera frame before reflection extraction.
class OpticalImageQuality {
  const OpticalImageQuality({
    required this.isAcceptable,
    required this.meanBrightness,
    required this.sharpnessScore,
    required this.qualityScore,
    required this.warnings,
  });

  final bool isAcceptable;
  final double meanBrightness;
  final double sharpnessScore;
  final double qualityScore;
  final List<String> warnings;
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

/// Pure-Dart image quality evaluator and reflection candidate feature extractor.
class OpticalFeatureExtractor {
  const OpticalFeatureExtractor();

  static const int _analysisWidth = 320;

  /// Evaluates brightness and edge-gradient sharpness of a decoded frame.
  OpticalImageQuality checkQuality(img.Image frame) {
    final resized = _resizeForAnalysis(frame);
    final w = resized.width;
    final h = resized.height;
    final luma = _computeLuminanceGrid(resized);

    var sumLuma = 0.0;
    var gradSum = 0.0;
    var gradCount = 0;

    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final idx = y * w + x;
        final val = luma[idx];
        sumLuma += val;
        if (x + 1 < w && y + 1 < h) {
          final dx = (luma[idx + 1] - val).abs();
          final dy = (luma[(y + 1) * w + x] - val).abs();
          gradSum += dx + dy;
          gradCount++;
        }
      }
    }

    final meanLuma = sumLuma / (w * h);
    final meanGrad = gradCount > 0 ? gradSum / gradCount : 0.0;
    final warnings = <String>[];

    if (frame.width < 160 || frame.height < 120) {
      warnings.add('Low frame resolution (${frame.width}x${frame.height}).');
    }
    if (meanLuma < 10.0) {
      warnings.add('Frame is very dark (mean luma ${meanLuma.toStringAsFixed(1)}).');
    } else if (meanLuma > 246.0) {
      warnings.add('Frame is overexposed (mean luma ${meanLuma.toStringAsFixed(1)}).');
    }
    if (meanGrad < 3.0) {
      warnings.add('Low edge sharpness; hold steady or refocus.');
    }

    final exposureScore = (1.0 - ((meanLuma - 120.0).abs() / 135.0)).clamp(0.0, 1.0);
    final sharpNorm = (meanGrad / 24.0).clamp(0.0, 1.0);
    final qualityScore = (0.45 * exposureScore + 0.55 * sharpNorm).clamp(0.0, 1.0);

    return OpticalImageQuality(
      isAcceptable: warnings.isEmpty,
      meanBrightness: meanLuma,
      sharpnessScore: sharpNorm,
      qualityScore: qualityScore,
      warnings: warnings,
    );
  }

  /// Extracts and classifies reflection candidates from one or more encoded
  /// image frames, optionally comparing against a torch-OFF reference frame.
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
    Float64List? offRefLuma;
    if (torchOffReferenceBytes != null) {
      final offDecoded = img.decodeImage(torchOffReferenceBytes);
      if (offDecoded != null) {
        offRefResized = _resizeForAnalysis(offDecoded);
        offRefLuma = _computeLuminanceGrid(offRefResized);
      }
    }

    final primaryFrame = decodedFrames.first;
    final quality = checkQuality(primaryFrame);
    final primaryResized = _resizeForAnalysis(primaryFrame);
    final perFrameRegions = <List<_RawGlintRegion>>[];

    for (var fIdx = 0; fIdx < decodedFrames.length; fIdx++) {
      final resized = fIdx == 0 ? primaryResized : _resizeForAnalysis(decodedFrames[fIdx]);
      perFrameRegions.add(
        _extractRegions(
          resized,
          offRefLuma: fIdx == 0 ? offRefLuma : null,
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
          angleConsistency = (1.0 - (circStd + contrastStd * 0.5)).clamp(0.0, 1.0);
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

      final prediction = classifier?.predict(features);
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

  List<_RawGlintRegion> _extractRegions(
    img.Image image, {
    Float64List? offRefLuma,
    int? offW,
    int? offH,
  }) {
    final w = image.width;
    final h = image.height;
    final luma = _computeLuminanceGrid(image);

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
    final right = math.min(original.width - 1, (region.maxX * scaleX).round() + padX);
    final bottom = math.min(original.height - 1, (region.maxY * scaleY).round() + padY);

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
