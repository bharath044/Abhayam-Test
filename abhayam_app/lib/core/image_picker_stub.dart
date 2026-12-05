void pickImagePlatform({
  required bool liveCamera,
  required Function(String dataUrl) onSelected,
}) {
  // Mobile/Desktop native fallback avatar selection
  final samplePhoto = liveCamera
      ? 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150'
      : 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150';
  onSelected(samplePhoto);
}

class ImagePickerHelper {
  static Future<String?> pickAndUploadImage({bool liveCamera = false}) async {
    return liveCamera
        ? 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150'
        : 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150';
  }
}
