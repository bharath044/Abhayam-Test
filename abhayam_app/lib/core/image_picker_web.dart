// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:html' as html;
import 'dart:math' as math;

void pickImagePlatform({
  required bool liveCamera,
  required Function(String dataUrl) onSelected,
}) {
  if (liveCamera) {
    _openLiveCameraModal(
      onSelected: onSelected,
      onFallback: () => _openFilePicker(onSelected),
    );
  } else {
    _openFilePicker(onSelected);
  }
}

/// In-browser WebRTC Live Camera modal overlay.
/// Bypasses the heavy native camera app that causes Android's Low Memory Killer to kill Chrome.
void _openLiveCameraModal({
  required Function(String dataUrl) onSelected,
  required Function() onFallback,
}) async {
  try {
    if (html.window.navigator.mediaDevices == null) {
      onFallback();
      return;
    }

    String facingMode = 'user'; // 'user' (front) or 'environment' (back)
    html.MediaStream? activeStream;

    // 1. Create Dark Backdrop Overlay
    final overlay = html.DivElement();
    overlay.style
      ..position = 'fixed'
      ..top = '0'
      ..left = '0'
      ..width = '100vw'
      ..height = '100vh'
      ..backgroundColor = 'rgba(10, 25, 47, 0.92)'
      ..zIndex = '999999'
      ..display = 'flex'
      ..flexDirection = 'column'
      ..alignItems = 'center'
      ..justifyContent = 'center'
      ..padding = '16px'
      ..boxSizing = 'border-box'
      ..fontFamily = '-apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif';

    // 2. Modal Box
    final modalBox = html.DivElement();
    modalBox.style
      ..backgroundColor = '#FFFFFF'
      ..borderRadius = '20px'
      ..maxWidth = '380px'
      ..width = '100%'
      ..boxShadow = '0 20px 40px rgba(0,0,0,0.5)'
      ..overflow = 'hidden'
      ..display = 'flex'
      ..flexDirection = 'column'
      ..alignItems = 'center';

    // Header Bar
    final headerBar = html.DivElement();
    headerBar.style
      ..backgroundColor = '#0D2B45'
      ..width = '100%'
      ..padding = '14px 18px'
      ..boxSizing = 'border-box'
      ..display = 'flex'
      ..justifyContent = 'space-between'
      ..alignItems = 'center';

    final title = html.HeadingElement.h3();
    title.text = '📷 Capture Photo';
    title.style
      ..color = '#FFFFFF'
      ..margin = '0'
      ..fontSize = '16px'
      ..fontWeight = 'bold';

    final closeBtn = html.ButtonElement();
    closeBtn.text = '✕';
    closeBtn.style
      ..background = 'transparent'
      ..border = 'none'
      ..color = '#FFFFFF'
      ..fontSize = '18px'
      ..cursor = 'pointer'
      ..padding = '4px 8px';

    headerBar.children.addAll([title, closeBtn]);

    // Viewfinder Body
    final bodyContent = html.DivElement();
    bodyContent.style
      ..padding = '20px 16px'
      ..width = '100%'
      ..boxSizing = 'border-box'
      ..display = 'flex'
      ..flexDirection = 'column'
      ..alignItems = 'center';

    final hintText = html.ParagraphElement();
    hintText.text = 'Position face inside the frame';
    hintText.style
      ..margin = '0 0 14px 0'
      ..fontSize = '13px'
      ..fontWeight = '600'
      ..color = '#64748B';

    // Camera Video Container (Circular Viewfinder)
    final videoContainer = html.DivElement();
    videoContainer.style
      ..width = '240px'
      ..height = '240px'
      ..borderRadius = '50%'
      ..overflow = 'hidden'
      ..border = '4px solid #FFB703'
      ..boxShadow = '0 6px 16px rgba(0,0,0,0.2)'
      ..position = 'relative'
      ..backgroundColor = '#000000';

    final videoEl = html.VideoElement();
    videoEl.autoplay = true;
    videoEl.setAttribute('playsinline', 'true');
    videoEl.muted = true;
    videoEl.style
      ..width = '100%'
      ..height = '100%'
      ..objectFit = 'cover';

    videoContainer.children.add(videoEl);

    // Controls Row
    final controlsRow = html.DivElement();
    controlsRow.style
      ..display = 'flex'
      ..alignItems = 'center'
      ..justifyContent = 'center'
      ..gap = '16px'
      ..marginTop = '20px'
      ..width = '100%';

    // Flip Camera Button
    final flipBtn = html.ButtonElement();
    flipBtn.title = 'Switch Camera';
    flipBtn.text = '🔄 Flip';
    flipBtn.style
      ..backgroundColor = '#F1F5F9'
      ..border = '1px solid #CBD5E1'
      ..borderRadius = '10px'
      ..padding = '10px 14px'
      ..fontSize = '12.5px'
      ..fontWeight = 'bold'
      ..color = '#0D2B45'
      ..cursor = 'pointer';

    // Capture Button (Shutter)
    final captureBtn = html.ButtonElement();
    captureBtn.text = '📸 Take Photo';
    captureBtn.style
      ..backgroundColor = '#FFB703'
      ..border = 'none'
      ..borderRadius = '12px'
      ..padding = '12px 24px'
      ..fontSize = '14px'
      ..fontWeight = 'bold'
      ..color = '#0D2B45'
      ..boxShadow = '0 4px 10px rgba(255, 183, 3, 0.4)'
      ..cursor = 'pointer';

    controlsRow.children.addAll([flipBtn, captureBtn]);

    // Fallback file upload link
    final fallbackLink = html.AnchorElement();
    fallbackLink.text = 'Or choose from Gallery / WhatsApp →';
    fallbackLink.style
      ..marginTop = '14px'
      ..fontSize = '12px'
      ..color = '#2563EB'
      ..cursor = 'pointer'
      ..textDecoration = 'none'
      ..fontWeight = '600';

    bodyContent.children.addAll([hintText, videoContainer, controlsRow, fallbackLink]);
    modalBox.children.addAll([headerBar, bodyContent]);
    overlay.children.add(modalBox);

    // Start Camera Stream Helper
    Future<void> startStream(String faceMode) async {
      try {
        if (activeStream != null) {
          for (final track in activeStream!.getTracks()) {
            track.stop();
          }
        }
        final stream = await html.window.navigator.mediaDevices!.getUserMedia({
          'video': {
            'facingMode': faceMode,
            'width': {'ideal': 640},
            'height': {'ideal': 640},
          },
          'audio': false,
        });
        activeStream = stream;
        videoEl.srcObject = stream;
        videoEl.play();
      } catch (e) {
        // If front camera fails or not supported, try generic video
        try {
          final stream = await html.window.navigator.mediaDevices!.getUserMedia({
            'video': true,
            'audio': false,
          });
          activeStream = stream;
          videoEl.srcObject = stream;
          videoEl.play();
        } catch (_) {
          overlay.remove();
          onFallback();
        }
      }
    }

    void cleanUpAndClose() {
      if (activeStream != null) {
        for (final track in activeStream!.getTracks()) {
          track.stop();
        }
      }
      overlay.remove();
    }

    // Event Listeners
    closeBtn.onClick.listen((_) => cleanUpAndClose());

    flipBtn.onClick.listen((_) {
      facingMode = facingMode == 'user' ? 'environment' : 'user';
      startStream(facingMode);
    });

    fallbackLink.onClick.listen((_) {
      cleanUpAndClose();
      onFallback();
    });

    captureBtn.onClick.listen((_) {
      try {
        final vw = videoEl.videoWidth > 0 ? videoEl.videoWidth : 480;
        final vh = videoEl.videoHeight > 0 ? videoEl.videoHeight : 480;

        // Crop to square center
        final size = math.min(vw, vh);
        final sx = (vw - size) ~/ 2;
        final sy = (vh - size) ~/ 2;

        const targetDim = 480;
        final canvas = html.CanvasElement(width: targetDim, height: targetDim);
        final ctx = canvas.context2D;

        // Mirror if front camera for natural selfie orientation
        if (facingMode == 'user') {
          ctx.translate(targetDim, 0);
          ctx.scale(-1, 1);
        }

        ctx.drawImageScaledFromSource(videoEl, sx, sy, size, size, 0, 0, targetDim, targetDim);
        final dataUrl = canvas.toDataUrl('image/jpeg', 0.82);

        cleanUpAndClose();
        onSelected(dataUrl);
      } catch (e) {
        cleanUpAndClose();
        onFallback();
      }
    });

    html.document.body?.children.add(overlay);
    await startStream(facingMode);
  } catch (e) {
    onFallback();
  }
}

/// Robust, DOM-attached File & WhatsApp Image Picker.
/// Uses zero-copy Blob URLs instead of heavy base64 strings in memory.
void _openFilePicker(Function(String dataUrl) onSelected) {
  try {
    // Remove any previous file inputs
    final existingInputs = html.document.querySelectorAll('input[type="file"].abhayam-picker');
    for (final el in existingInputs) {
      el.remove();
    }

    final uploadInput = html.FileUploadInputElement();
    uploadInput.classes.add('abhayam-picker');
    // Enable all standard image extensions + WhatsApp media
    uploadInput.accept = 'image/jpeg,image/png,image/webp,image/jpg,image/*';
    uploadInput.multiple = false;
    uploadInput.style.display = 'none';
    uploadInput.style.position = 'fixed';
    uploadInput.style.left = '-9999px';
    uploadInput.style.top = '-9999px';

    html.document.body?.children.add(uploadInput);

    uploadInput.onChange.listen((e) {
      final files = uploadInput.files;
      if (files != null && files.isNotEmpty) {
        final file = files[0];
        _processFileWithBlobUrl(file, onSelected);
      }
      uploadInput.remove();
    });

    uploadInput.click();
  } catch (_) {
    // Silently handle error
  }
}

/// Process image safely using HTML5 Canvas & Blob URL without memory spikes
void _processFileWithBlobUrl(html.File file, Function(String) onSelected) {
  try {
    final blobUrl = html.Url.createObjectUrl(file);
    final img = html.ImageElement();
    img.src = blobUrl;

    img.onLoad.listen((_) {
      try {
        const maxDim = 500;
        var w = img.naturalWidth;
        var h = img.naturalHeight;

        if (w <= 0 || h <= 0) {
          _fallbackFileReader(file, onSelected);
          html.Url.revokeObjectUrl(blobUrl);
          return;
        }

        if (w > maxDim || h > maxDim) {
          if (w > h) {
            h = (h * (maxDim / w)).round();
            w = maxDim;
          } else {
            w = (w * (maxDim / h)).round();
            h = maxDim;
          }
        }

        final canvas = html.CanvasElement(width: w, height: h);
        final ctx = canvas.context2D;
        ctx.drawImageScaled(img, 0, 0, w, h);
        final compressedDataUrl = canvas.toDataUrl('image/jpeg', 0.82);

        html.Url.revokeObjectUrl(blobUrl);
        onSelected(compressedDataUrl);
      } catch (_) {
        _fallbackFileReader(file, onSelected);
        html.Url.revokeObjectUrl(blobUrl);
      }
    });

    img.onError.listen((_) {
      _fallbackFileReader(file, onSelected);
      html.Url.revokeObjectUrl(blobUrl);
    });
  } catch (_) {
    _fallbackFileReader(file, onSelected);
  }
}

/// Fallback if blob URL is restricted by the browser
void _fallbackFileReader(html.File file, Function(String) onSelected) {
  try {
    final reader = html.FileReader();
    reader.readAsDataUrl(file);
    reader.onLoadEnd.listen((_) {
      final res = reader.result as String?;
      if (res != null && res.isNotEmpty) {
        onSelected(res);
      }
    });
  } catch (_) {}
}

class ImagePickerHelper {
  static Future<String?> pickAndUploadImage({bool liveCamera = false}) {
    final completer = Completer<String?>();
    pickImagePlatform(
      liveCamera: liveCamera,
      onSelected: (dataUrl) {
        if (!completer.isCompleted) completer.complete(dataUrl);
      },
    );
    return completer.future;
  }
}
