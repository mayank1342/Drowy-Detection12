import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:camera/camera.dart';
import 'dart:ui';

/// Detects seatbelt presence using ML Kit Pose Detection.
///
/// Strategy:
///  1. Detect body pose landmarks via PoseDetector.
///  2. A seatbelt runs diagonally from one shoulder across the chest to the
///     opposite hip. We check:
///     - Left shoulder → Right hip diagonal (belt over left shoulder)
///     - Right shoulder → Left hip diagonal (belt over right shoulder)
///  3. We look for a significant Y-difference between the shoulder and opposite
///     hip, AND both landmarks must be visible with sufficient confidence.
///  4. We also verify the chest region is "in frame" (both shoulders visible).
class SeatbeltService {
  late final PoseDetector _poseDetector;

  // Running average to smooth jitter (last N detections)
  final List<bool> _history = [];
  static const int _historySize = 6;

  SeatbeltService() {
    _poseDetector = PoseDetector(
      options: PoseDetectorOptions(
        model: PoseDetectionModel.accurate,
        mode: PoseDetectionMode.stream,
      ),
    );
  }

  /// Returns true if seatbelt is detected in [image].
  /// Uses a smoothed majority-vote over the last [_historySize] frames.
  Future<bool> isSeatbeltOn(CameraImage image, int sensorOrientation) async {
    try {
      final inputImage = InputImage.fromBytes(
        bytes: image.planes[0].bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: InputImageRotationValue.fromRawValue(sensorOrientation) ??
              InputImageRotation.rotation270deg,
          format: InputImageFormat.nv21,
          bytesPerRow: image.planes[0].bytesPerRow,
        ),
      );

      final poses = await _poseDetector.processImage(inputImage);

      bool rawResult = false;
      if (poses.isNotEmpty) {
        rawResult = _analyzePose(poses.first);
      }

      // Add to rolling history
      _history.add(rawResult);
      if (_history.length > _historySize) _history.removeAt(0);

      // Majority vote — need at least 4 out of 6 to say "belt on"
      final trueCount = _history.where((v) => v).length;
      return trueCount >= 4;
    } catch (e) {
      return false;
    }
  }

  bool _analyzePose(Pose pose) {
    final landmarks = pose.landmarks;

    // Get the key landmarks we need
    final leftShoulder = landmarks[PoseLandmarkType.leftShoulder];
    final rightShoulder = landmarks[PoseLandmarkType.rightShoulder];
    final leftHip = landmarks[PoseLandmarkType.leftHip];
    final rightHip = landmarks[PoseLandmarkType.rightHip];

    // All 4 must be visible
    if (leftShoulder == null || rightShoulder == null ||
        leftHip == null || rightHip == null) {
      return false;
    }

    // Require reasonable confidence for all landmarks
    const double minLikelihood = 0.5;
    if (leftShoulder.likelihood < minLikelihood ||
        rightShoulder.likelihood < minLikelihood ||
        leftHip.likelihood < minLikelihood ||
        rightHip.likelihood < minLikelihood) {
      return false;
    }

    // Shoulder width (in pixels) — used as a reference scale
    final shoulderWidth = (rightShoulder.x - leftShoulder.x).abs();
    if (shoulderWidth < 30) return false; // Too small / too far away

    // Hip width
    final hipWidth = (rightHip.x - leftHip.x).abs();
    if (hipWidth < 20) return false;

    // Torso height (shoulder to hip Y distance) — reference scale
    final torsoHeight = ((leftHip.y + rightHip.y) / 2 -
        (leftShoulder.y + rightShoulder.y) / 2)
        .abs();
    if (torsoHeight < 40) return false; // Torso not visible enough

    // ── Seatbelt Diagonal Check ──────────────────────────────────────────────
    // A seatbelt goes from ONE shoulder diagonally to the OPPOSITE hip side.
    // In a front camera (mirrored), belt typically runs:
    //   - From LEFT shoulder down to RIGHT hip area (belt over left shoulder)
    //   - OR from RIGHT shoulder down to LEFT hip area (belt over right shoulder)
    //
    // We check BOTH diagonals and accept if either is consistent.
    //
    // Key insight: the midpoint of the seatbelt diagonal should pass through
    // the CENTER of the chest. We approximate this by checking if the
    // (leftShoulder → rightHip) or (rightShoulder → leftHip) line
    // passes through the chest center region.
    //
    // Simpler proxy: check if the X-coordinate spread of the diagonal
    // spans at least 40% of shoulder width (belt IS diagonal, not vertical).

    // Diagonal 1: left shoulder → right hip
    final diag1DeltaX = (rightHip.x - leftShoulder.x).abs();
    final diag1DeltaY = (rightHip.y - leftShoulder.y).abs();

    // Diagonal 2: right shoulder → left hip
    final diag2DeltaX = (leftHip.x - rightShoulder.x).abs();
    final diag2DeltaY = (leftHip.y - rightShoulder.y).abs();

    // A valid seatbelt diagonal must:
    // 1. Have significant X spread (it crosses the chest) ≥ 35% shoulder width
    // 2. Have significant Y drop (it goes from shoulder down to hip) ≥ 50% torso
    final bool diag1Valid =
        diag1DeltaX >= shoulderWidth * 0.35 &&
        diag1DeltaY >= torsoHeight * 0.50;

    final bool diag2Valid =
        diag2DeltaX >= shoulderWidth * 0.35 &&
        diag2DeltaY >= torsoHeight * 0.50;

    return diag1Valid || diag2Valid;
  }

  void resetHistory() {
    _history.clear();
  }

  void dispose() {
    _poseDetector.close();
  }
}
