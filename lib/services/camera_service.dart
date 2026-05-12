import 'package:camera/camera.dart';

class CameraService {
  CameraController? _controller;
  CameraController? get controller => _controller;

  Future<void> initialize() async {
    final cameras = await availableCameras();
    final targetCamera = cameras.firstWhere(
      (cam) => cam.lensDirection == CameraLensDirection.external,
      orElse: () => cameras.firstWhere(
        (cam) => cam.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      ),
    );

    _controller = CameraController(
      targetCamera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.nv21,
    );

    await _controller!.initialize();
  }

  void startImageStream(Function(CameraImage image) onImage) {
    if (!(_controller?.value.isStreamingImages ?? true)) {
      _controller?.startImageStream(onImage);
    }
  }

  void stopImageStream() {
    if (_controller?.value.isStreamingImages ?? false) {
      _controller?.stopImageStream();
    }
  }

  void dispose() {
    _controller?.dispose();
    _controller = null;
  }
}
