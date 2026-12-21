import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';

/// Scans a product barcode and pops with the code, or lets the user type it.
/// Typing always works, including when camera permission is denied.
class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key, this.cameraEnabled = true});

  /// Tests turn the camera off so no platform channel is touched.
  final bool cameraEnabled;

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  MobileScannerController? _controller;
  final _manual = TextEditingController();
  bool _done = false;
  String? _manualError;

  @override
  void initState() {
    super.initState();
    if (widget.cameraEnabled) {
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [
          BarcodeFormat.ean13,
          BarcodeFormat.ean8,
          BarcodeFormat.upcA,
          BarcodeFormat.upcE,
          BarcodeFormat.code128,
        ],
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _manual.dispose();
    super.dispose();
  }

  void _finish(String code) {
    if (_done) return;
    _done = true;
    Haptics.medium();
    Navigator.of(context).pop(code);
  }

  void _submitManual() {
    final code = _manual.text.trim();
    if (!RegExp(r'^\d{6,14}$').hasMatch(code)) {
      setState(
        () => _manualError = 'Enter the 8 to 13 digits under the barcode',
      );
      return;
    }
    _finish(code);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final controller = _controller;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan barcode'),
        actions: [
          if (controller != null)
            IconButton(
              tooltip: 'Toggle flashlight',
              icon: const Icon(LucideIcons.flashlight),
              onPressed: () => controller.toggleTorch(),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: controller == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(Gap.xl),
                        child: Text(
                          'Camera is off. Type the barcode below.',
                          style: text.bodyMedium,
                        ),
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        MobileScanner(
                          controller: controller,
                          onDetect: (capture) {
                            for (final b in capture.barcodes) {
                              final v = b.rawValue;
                              if (v != null &&
                                  RegExp(r'^\d{6,14}$').hasMatch(v)) {
                                _finish(v);
                                return;
                              }
                            }
                          },
                          errorBuilder: (context, error) => Center(
                            child: Padding(
                              padding: const EdgeInsets.all(Gap.xl),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.x,
                                    size: 40,
                                    color: colors.error,
                                  ),
                                  const SizedBox(height: Gap.sm),
                                  Text(
                                    error.errorCode ==
                                            MobileScannerErrorCode
                                                .permissionDenied
                                        ? 'Camera access is off. Allow it in Settings, or type the barcode below.'
                                        : 'The camera could not start. Type the barcode below.',
                                    style: text.bodyMedium,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IgnorePointer(
                          child: Center(
                            child: Container(
                              width: 280,
                              height: 160,
                              decoration: BoxDecoration(
                                borderRadius: Radii.cardBorder,
                                border: Border.all(
                                  color: colors.primary,
                                  width: 3,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.md,
                Gap.lg,
                MediaQuery.viewInsetsOf(context).bottom + Gap.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Point at the barcode on the pack, or type it.',
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: Gap.xs),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _manual,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(14),
                          ],
                          decoration: InputDecoration(
                            labelText: 'Barcode number',
                            errorText: _manualError,
                          ),
                          onChanged: (_) {
                            if (_manualError != null) {
                              setState(() => _manualError = null);
                            }
                          },
                          onSubmitted: (_) => _submitManual(),
                        ),
                      ),
                      const SizedBox(width: Gap.xs),
                      Padding(
                        padding: const EdgeInsets.only(top: Gap.xxs),
                        child: FilledButton(
                          onPressed: _submitManual,
                          child: const Text('Look up'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
