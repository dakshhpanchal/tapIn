import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:opennutritracker/core/domain/usecase/save_recipe_usecase.dart';
import 'package:opennutritracker/core/presentation/scanner_orientation_mixin.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/shared_payload_router.dart';
import 'package:opennutritracker/features/home/domain/entity/shared_meal_payload.dart';
import 'package:opennutritracker/features/home/presentation/widgets/shared_meal_import_dialogs.dart';
import 'package:opennutritracker/features/home/presentation/widgets/shared_meal_importer.dart';
import 'package:opennutritracker/features/recipes/domain/entity/shared_recipe_payload.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipes_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';

class ImportRecipeScannerArguments {
  /// QR text already captured by the standard barcode scanner. When set,
  /// the import screen skips its own camera and goes straight to the
  /// confirm dialog so the user doesn't have to point the camera twice.
  final String? initialCode;

  const ImportRecipeScannerArguments({this.initialCode});
}

class ImportRecipeScannerScreen extends StatefulWidget {
  const ImportRecipeScannerScreen({super.key});

  @override
  State<ImportRecipeScannerScreen> createState() =>
      _ImportRecipeScannerScreenState();
}

class _ImportRecipeScannerScreenState extends State<ImportRecipeScannerScreen>
    with WidgetsBindingObserver, ScannerOrientationMixin {
  bool _isProcessing = false;
  bool _handledInitialCode = false;
  late final MobileScannerController _cameraController;

  @override
  void initState() {
    super.initState();
    _cameraController = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
    );
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_cameraController.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_cameraController.value.hasCameraPermission) return;
    switch (state) {
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        unawaited(_cameraController.stop());
      case AppLifecycleState.resumed:
        unawaited(_cameraController.start());
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (!_handledInitialCode &&
        args is ImportRecipeScannerArguments &&
        args.initialCode != null) {
      _handledInitialCode = true;
      _isProcessing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _processCode(args.initialCode!);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(S.of(context).importRecipeLabel),
        actions: [
          IconButton(
            icon: const Icon(Icons.keyboard_outlined),
            tooltip: S.of(context).pasteCodeLabel,
            onPressed: _showPasteCodeDialog,
          ),
          buildPortraitLockAction(context),
        ],
      ),
      body: MobileScanner(
        controller: _cameraController,
        onDetect: _onDetect,
      ),
    );
  }

  void _onDetect(BarcodeCapture capture) async {
    if (_isProcessing) return;
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    // Flip the flag synchronously, before any await, so a second
    // onDetect call queued by mobile_scanner while the QR is still
    // in frame can't pass the gate. Without this, two detections
    // fired in the same microtask window both reach the dialog.
    _isProcessing = true;
    await _processCode(raw);
  }

  Future<void> _showPasteCodeDialog() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => SharedMealCodeDialog(
        accepts: (code) => switch (classifySharedPayload(code)) {
          SharedPayloadKind.meal || SharedPayloadKind.recipe => true,
          _ => false,
        },
      ),
    );
    if (code != null && mounted) {
      await _processCode(code);
    }
  }

  Future<void> _processCode(String raw) async {
    // Idempotent set — _onDetect flips the flag synchronously before
    // calling here, but the paste-code dialog path doesn't, so this
    // still needs to set it.
    setState(() => _isProcessing = true);

    var didPop = false;
    try {
      final shared = _sharedMeal(raw);
      if (shared != null) {
        final saved = await SharedMealImporter.toMyFoods(
          context,
        ).saveToMyFoods(shared);
        if (saved && mounted) {
          didPop = true;
          _popSaved();
        }
        return;
      }
      final payload = SharedRecipePayload.fromJsonString(raw);
      if (!mounted) return;
      final confirmed = await _showConfirmDialog(payload);
      if (confirmed == true && mounted) {
        await locator<SaveRecipeUseCase>().save(
          payload.toRecipeEntity(),
          totalWeightOverridden: payload.totalWeightOverridden,
        );
        locator<RecipesBloc>().add(const LoadRecipesEvent());
        if (mounted) {
          didPop = true;
          _popSaved();
        }
      }
    } on SharedRecipeParseException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.of(context).importRecipeErrorLabel)),
        );
      }
    } finally {
      // Don't reset the flag on the success-and-pop path. Navigator.pop
      // schedules the pop for the next frame, so a buffered onDetect
      // that mobile_scanner emits in the same microtask would otherwise
      // pass the gate and show a second confirm dialog — except by
      // then the scanner has popped, so the dialog appears on the
      // recipes screen.
      if (mounted && !didPop) {
        setState(() => _isProcessing = false);
      }
    }
  }

  /// A food or a meal shared from the app, or null for anything else.
  static SharedMealPayload? _sharedMeal(String raw) {
    try {
      return SharedMealPayload.fromJsonString(raw);
    } on SharedMealParseException {
      return null;
    }
  }

  void _popSaved() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(S.of(context).importRecipeSuccessLabel)),
    );
    Navigator.of(context).pop();
  }

  Future<bool?> _showConfirmDialog(SharedRecipePayload payload) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(payload.name),
        content: Text(
          S.of(ctx).importRecipeConfirmContent(payload.ingredients.length),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(S.of(ctx).dialogCancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(S.of(ctx).dialogOKLabel),
          ),
        ],
      ),
    );
  }
}
