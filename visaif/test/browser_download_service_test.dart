import 'package:flutter_test/flutter_test.dart';
import 'package:Visaif/src/features/browser/browser_download_service.dart';

void main() {
  test('download filenames cannot escape the selected directory', () {
    expect(
      BrowserDownloadService.sanitizeFileName('../../report.pdf'),
      'report.pdf',
    );
    expect(
      BrowserDownloadService.sanitizeFileName(r'..\..\report.pdf'),
      'report.pdf',
    );
  });

  test('invalid download filenames receive a safe fallback', () {
    expect(BrowserDownloadService.sanitizeFileName('..'), 'download');
    expect(
      BrowserDownloadService.sanitizeFileName('report?.pdf'),
      'report_.pdf',
    );
  });

  test('blob previews are limited to renderable content, not archives', () {
    expect(
      BrowserDownloadService.isPreviewableBlob(
        mimeType: 'application/pdf',
        fileName: '',
      ),
      isTrue,
    );
    expect(
      BrowserDownloadService.isPreviewableBlob(
        mimeType: 'application/octet-stream',
        fileName: 'report.PDF',
      ),
      isTrue,
    );
    for (final name in ['report.zip', 'report.rar']) {
      expect(
        BrowserDownloadService.isPreviewableBlob(
          mimeType: 'application/pdf',
          fileName: name,
        ),
        isFalse,
      );
    }
  });

  test('blob chunks preserve raw PDF bytes', () {
    expect(
      BrowserDownloadService.decodeBlobChunkBytes(
        [0x25, 0x50, 0x44, 0x46, 0x2d],
      ),
      [0x25, 0x50, 0x44, 0x46, 0x2d],
    );
  });

  test('blob chunks reject non-byte data', () {
    expect(
      () => BrowserDownloadService.decodeBlobChunkBytes([0, 256]),
      throwsFormatException,
    );
  });
}
