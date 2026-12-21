import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class FilePickerService {
  static const platform = MethodChannel('com.hirelens/file_picker');

  /// Open Android file picker for PDF files
  /// Returns the file path if selected, null if cancelled
  static Future<String?> pickPdfFile() async {
    try {
      final String? result = await platform.invokeMethod<String>('pickPdfFile');
      return result;
    } on PlatformException catch (e) {
      debugPrint('Error picking file: ${e.message}');
      return null;
    }
  }

  /// Get file size in bytes
  static Future<int?> getFileSize(String filePath) async {
    try {
      final int? result = await platform.invokeMethod<int>('getFileSize', {
        'filePath': filePath,
      });
      return result;
    } on PlatformException catch (e) {
      debugPrint('Error getting file size: ${e.message}');
      return null;
    }
  }

  /// Get file name from path
  static String getFileName(String filePath) {
    return filePath.split('/').last;
  }

  /// Format file size for display
  static String formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    } else {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
  }
}
