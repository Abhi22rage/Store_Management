import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/document_preview_viewer.dart';

void main() {
  testWidgets('DocumentPreviewViewer keeps PDFs fixed without InteractiveViewer or zoom controls',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 220,
            child: DocumentPreviewViewer(
              fileBytes: Uint8List.fromList([1, 2, 3, 4]),
              fileName: 'supplier_bill.pdf',
              mimeType: 'application/pdf',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PDF BILL'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.byTooltip('Zoom In'), findsNothing);
    expect(find.byTooltip('Zoom Out'), findsNothing);
    expect(find.byTooltip('Rotate 90°'), findsNothing);
    expect(find.byTooltip('Reset Zoom'), findsNothing);
    expect(find.byTooltip('Expand Fullscreen'), findsOneWidget);
  });

  testWidgets('DocumentPreviewViewer enables InteractiveViewer and zoom controls for images',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 220,
            child: DocumentPreviewViewer(
              fileBytes: Uint8List.fromList([1, 2, 3, 4]),
              fileName: 'supplier_bill.jpg',
              mimeType: 'image/jpeg',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('INVOICE IMAGE'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byTooltip('Zoom In'), findsOneWidget);
    expect(find.byTooltip('Zoom Out'), findsOneWidget);
    expect(find.byTooltip('Rotate 90°'), findsOneWidget);
    expect(find.byTooltip('Reset Zoom'), findsOneWidget);
  });
}

