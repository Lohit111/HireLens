import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/services/file_picker_service.dart';

class ResumeUploadScreen extends StatefulWidget {
  final String userId;
  final String candidateName;

  const ResumeUploadScreen({
    super.key,
    required this.userId,
    required this.candidateName,
  });

  @override
  State<ResumeUploadScreen> createState() => _ResumeUploadScreenState();
}

class _ResumeUploadScreenState extends State<ResumeUploadScreen> {
  String? _selectedFilePath;
  String? _selectedFileName;
  int? _fileSize;
  bool _isUploading = false;

  Future<void> _pickFile() async {
    try {
      final filePath = await FilePickerService.pickPdfFile();

      if (filePath != null) {
        final fileSize = await FilePickerService.getFileSize(filePath);
        final fileName = FilePickerService.getFileName(filePath);

        setState(() {
          _selectedFilePath = filePath;
          _selectedFileName = fileName;
          _fileSize = fileSize;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error picking file: $e')),
        );
      }
    }
  }

  Future<void> _uploadResume() async {
    if (_selectedFilePath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a PDF file')),
      );
      return;
    }

    setState(() => _isUploading = true);

    try {
      await context.read<UserProvider>().uploadResume(
            widget.userId,
            _selectedFilePath!,
          );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Resume uploaded successfully')),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e')),
        );
      }
    } finally {
      setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Upload Resume')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Upload your resume',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8.0),
            Text(
              'Help employers find you with a professional resume',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 32.0),
            // File selection card
            GestureDetector(
              onTap: _isUploading ? null : _pickFile,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: _selectedFilePath != null
                        ? Colors.green[300]!
                        : Colors.grey[300]!,
                    width: 2.0,
                  ),
                  borderRadius: BorderRadius.circular(12.0),
                  color: _selectedFilePath != null
                      ? Colors.green[50]
                      : Colors.grey[50],
                ),
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (_selectedFilePath == null)
                      Icon(
                        Icons.cloud_upload_outlined,
                        size: 64.0,
                        color: Colors.grey[400],
                      )
                    else
                      Icon(
                        Icons.check_circle,
                        size: 64.0,
                        color: Colors.green[600],
                      ),
                    const SizedBox(height: 16.0),
                    Text(
                      _selectedFilePath == null
                          ? 'Tap to select a PDF file'
                          : _selectedFileName ?? 'File selected',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w500),
                      textAlign: TextAlign.center,
                    ),
                    if (_fileSize != null) ...[
                      const SizedBox(height: 8.0),
                      Text(
                        'Size: ${FilePickerService.formatFileSize(_fileSize!)}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: Colors.grey[600]),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24.0),
            // Info box
            Container(
              padding: const EdgeInsets.all(16.0),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                border: Border.all(color: Colors.blue[200]!),
                borderRadius: BorderRadius.circular(8.0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info, color: Colors.blue[700], size: 20.0),
                      const SizedBox(width: 12.0),
                      Expanded(
                        child: Text(
                          'File requirements',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8.0),
                  Text(
                    '• Format: PDF only\n• Maximum size: 5 MB\n• One file per upload',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32.0),
            // Upload button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isUploading || _selectedFilePath == null
                    ? null
                    : _uploadResume,
                icon: _isUploading ? const SizedBox.shrink() : const Icon(Icons.upload),
                label: _isUploading
                    ? const SizedBox(
                        height: 20.0,
                        width: 20.0,
                        child: CircularProgressIndicator(strokeWidth: 2.0),
                      )
                    : const Text('Upload Resume'),
              ),
            ),
            const SizedBox(height: 12.0),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _isUploading ? null : () => Navigator.of(context).pop(),
                child: const Text('Skip for now'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
