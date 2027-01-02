import 'dart:io';

import 'package:opennutritracker/core/presentation/widgets/photo_editor.dart';
import 'package:opennutritracker/core/presentation/widgets/app_bar_save_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/new_food_mode_switch.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/user_image_picker_tile.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipe_builder_bloc.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_list_item.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_picker.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_quantity_dialog.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/recipe_nutrition_summary.dart';
import 'package:opennutritracker/generated/l10n.dart';

class RecipeBuilderArguments {
  final RecipeEntity? existing;

  /// Creating a brand-new food: shows the "New food" title and the toggle
  /// to enter nutrition values instead.
  final bool newFood;
  const RecipeBuilderArguments({this.existing, this.newFood = false});
}

class RecipeBuilderScreen extends StatefulWidget {
  const RecipeBuilderScreen({super.key});

  @override
  State<RecipeBuilderScreen> createState() => _RecipeBuilderScreenState();
}

class _RecipeBuilderScreenState extends State<RecipeBuilderScreen> {
  late RecipeBuilderBloc _bloc;
  late TextEditingController _nameController;
  late TextEditingController _descriptionController;
  late TextEditingController _servingsController;
  late TextEditingController _totalWeightController;
  late TextEditingController _tagsController;

  bool _initialized = false;

  /// The recipe as it was opened; null for a new one.
  RecipeEntity? _start;
  bool _newFood = false;

  @override
  void initState() {
    super.initState();
    _bloc = locator<RecipeBuilderBloc>();
    _nameController = TextEditingController();
    _descriptionController = TextEditingController();
    _servingsController = TextEditingController();
    _totalWeightController = TextEditingController();
    _tagsController = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final args = ModalRoute.of(context)?.settings.arguments
          as RecipeBuilderArguments?;
      _newFood = args?.newFood ?? false;
      _bloc.add(InitializeBuilderEvent(existing: args?.existing));
      if (args?.existing != null) {
        final r = args!.existing!;
        _start = r;
        _nameController.text = r.name;
        _descriptionController.text = r.description ?? '';
        _servingsController.text = r.servingsCount?.toString() ?? '';
        _totalWeightController.text = r.totalWeightG.toStringAsFixed(0);
        _tagsController.text = r.tags.join(', ');
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _servingsController.dispose();
    _totalWeightController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    return BlocConsumer<RecipeBuilderBloc, RecipeBuilderState>(
      bloc: _bloc,
      listener: (context, state) {
        if (state.didSave) {
          Navigator.of(context).pop();
          return;
        }
        // Sync the auto-computed total weight into the controller so the
        // user sees the running sum until they manually override it.
        if (!state.totalWeightOverridden) {
          final newText = state.totalWeightG.toStringAsFixed(0);
          if (_totalWeightController.text != newText) {
            _totalWeightController.text = newText;
          }
        }
        if (state.saveError != null) {
          _showSaveError(context, state.saveError!);
        }
      },
      builder: (context, state) {
        return PopScope(
          canPop: !_hasUnsavedChanges(state),
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final shouldDiscard = await _confirmDiscard(context);
            if (shouldDiscard == true && context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: Scaffold(
            appBar: AppBar(
            toolbarHeight: MediaQuery.textScalerOf(context).scale(kToolbarHeight),
            bottom: _newFood && !state.isExistingRecipe
                ? const NewFoodModeSwitch(current: NewFoodMode.ingredients)
                : null,
            title: PageTitle(state.isExistingRecipe
                  ? S.of(context).editRecipeTitle
                  : _newFood
                  ? S.of(context).newFoodLabel
                  : S.of(context).createRecipeTitle),
            actions: [
              AppBarSaveButton(
                identifier: 'recipe-builder-save',
                saving: state.isSaving,
                onPressed: () => _bloc.add(const SaveRecipeEvent()),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(Dimens.spacing16),
            children: [
              UserImagePickerTile(
                kind: UserImageKind.recipe,
                imagePath: state.imagePath,
                onPickFromGallery: () => _onPickImage(
                  context,
                  source: ImageSource.gallery,
                ),
                onTakePhoto: () => _onPickImage(
                  context,
                  source: ImageSource.camera,
                ),
                onAdjust: () => _onAdjustImage(context),
                onRemove: () => _onRemoveImage(context),
              ),
              const SizedBox(height: Dimens.spacing16),
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: S.of(context).recipeNameLabel,
                ),
                onChanged: (v) => _bloc.add(UpdateNameEvent(v)),
              ),
              const SizedBox(height: Dimens.spacing12),
              TextField(
                controller: _descriptionController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: S.of(context).recipeDescriptionLabel,
                ),
                onChanged: (v) => _bloc.add(UpdateDescriptionEvent(v)),
              ),
              const SizedBox(height: Dimens.spacing12),
              TextField(
                controller: _servingsController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: InputDecoration(
                  labelText: S.of(context).recipeServingsCountLabel,
                  helperText: S.of(context).recipeServingsCountHelper,
                  helperMaxLines: 2,
                ),
                onChanged: (v) {
                  final parsed = v.trim().isEmpty ? null : int.tryParse(v);
                  _bloc.add(UpdateServingsCountEvent(parsed));
                },
              ),
              const SizedBox(height: Dimens.spacing12),
              TextField(
                controller: _tagsController,
                decoration: InputDecoration(
                  labelText: S.of(context).recipeTagsLabel,
                  helperText: S.of(context).recipeTagsHelper,
                  helperMaxLines: 2,
                ),
                onChanged: (v) {
                  final parsed = v
                      .split(',')
                      .map((t) => t.trim())
                      .where((t) => t.isNotEmpty)
                      .toList();
                  _bloc.add(UpdateTagsEvent(parsed));
                },
              ),
              const SizedBox(height: Dimens.spacing24),
              Text(
                S.of(context).recipeIngredientsLabel,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: Dimens.spacing8),
              if (state.ingredients.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Dimens.spacing16),
                  child: Center(
                    child: Text(
                      S.of(context).recipeNoIngredientsLabel,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: palette.textMuted),
                    ),
                  ),
                )
              else
                ...List.generate(
                  state.ingredients.length,
                  (i) => IngredientListItem(
                    ingredient: state.ingredients[i],
                    onEdit: () => _onEditIngredient(context, i),
                    onRemove: () => _bloc.add(RemoveIngredientEvent(i)),
                  ),
                ),
              const SizedBox(height: Dimens.spacing8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: Dimens.spacing16),
                  side: BorderSide(color: palette.border, width: Dimens.hairline),
                  shape: Dimens.shapeM,
                ),
                onPressed: () => _onAddIngredient(context),
                icon: const Icon(Icons.add_rounded),
                label: Text(S.of(context).recipeAddIngredientLabel),
              ),
              const SizedBox(height: Dimens.spacing24),
              TextField(
                controller: _totalWeightController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(r'^\d+([.,]\d{0,2})?$'),
                  ),
                ],
                decoration: InputDecoration(
                  labelText: S.of(context).recipeTotalWeightLabel,
                  // Says which of the two the number is, since nothing else
                  // on screen does unless the ingredients are added up.
                  helperText: state.totalWeightOverridden
                      ? S.of(context).recipeTotalWeightManualHelper
                      : S.of(context).recipeTotalWeightCalculatedHelper,
                  helperMaxLines: 3,
                ),
                onChanged: (v) {
                  final raw = v.replaceAll(',', '.');
                  final parsed = double.tryParse(raw);
                  if (parsed != null && parsed > 0) {
                    _bloc.add(UpdateTotalWeightEvent(parsed));
                  }
                },
              ),
              // The way back from a typed weight. Without it the only route
              // was typing the exact ingredient sum and reopening the recipe.
              if (state.totalWeightOverridden)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Semantics(
                    identifier: 'recipe-builder-weight-reset',
                    child: TextButton.icon(
                      onPressed: () =>
                          _bloc.add(const ResetTotalWeightEvent()),
                      icon: const Icon(Icons.calculate_outlined),
                      label: Text(
                        S.of(context).recipeTotalWeightUseIngredientTotalButton,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: Dimens.spacing16),
              RecipeNutritionSummary(
                nutrimentsPer100: state.aggregatedNutrimentsPer100,
                totalWeightG: state.totalWeightG,
              ),
              const SizedBox(height: Dimens.spacing32),
            ],
          ),
          ),
        );
      },
    );
  }

  bool _hasUnsavedChanges(RecipeBuilderState state) {
    if (state.didSave || state.isSaving) return false;
    final start = _start;
    return state.name.trim() != (start?.name.trim() ?? '') ||
        (state.description?.trim() ?? '') !=
            (start?.description?.trim() ?? '') ||
        !listEquals(state.ingredients, start?.ingredients ?? const []) ||
        (start != null &&
            (state.totalWeightG - start.totalWeightG).abs() > 0.001) ||
        state.servingsCount != start?.servingsCount ||
        !listEquals(state.tags, start?.tags ?? const []) ||
        // A copy starts without the picture.
        state.imagePath !=
            (start == null || start.id.isEmpty ? null : start.imagePath);
  }

  Future<bool?> _confirmDiscard(BuildContext context) {
    final s = S.of(context);
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(s.discardChangesTitle),
        content: Text(s.discardChangesContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.dialogCancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.discardChangesConfirmLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _onAddIngredient(BuildContext context) async {
    final selectedMeal = await pickIngredient(context);
    if (selectedMeal == null || !context.mounted) return;
    final selection = await showIngredientQuantityDialog(
      context,
      meal: selectedMeal,
    );
    if (selection == null) return;
    _bloc.add(
      AddIngredientEvent(
        meal: selectedMeal,
        amount: selection.amount,
        unit: selection.unit,
      ),
    );
  }

  Future<void> _onEditIngredient(BuildContext context, int index) async {
    final ingredient = _bloc.state.ingredients[index];
    final selection = await showIngredientQuantityDialog(
      context,
      meal: ingredient.snapshotMeal,
      initialAmount: ingredient.amount,
      initialUnit: ingredient.unit,
    );
    if (selection == null) return;
    _bloc.add(
      UpdateIngredientEvent(
        index: index,
        amount: selection.amount,
        unit: selection.unit,
      ),
    );
  }

  Future<void> _onPickImage(
    BuildContext context, {
    required ImageSource source,
  }) async {
    await _setImage(context, () => pickAndFramePhoto(context, source));
  }

  Future<void> _onAdjustImage(BuildContext context) async {
    final current = _bloc.state.imagePath;
    if (current == null) return;
    final path = await UserImageStorage.absolutePath(current);
    if (!context.mounted) return;
    await _setImage(context, () => reframePhoto(context, path));
  }

  Future<void> _setImage(
    BuildContext context,
    Future<String?> Function() frame,
  ) async {
    final recipeId = _bloc.state.id;
    if (recipeId == null) return;
    try {
      // Pick at full resolution — `UserImageStorage.importFrom` re-encodes
      // to WebP at quality 80, bounding the shortest edge at 1024px, so we
      // don't need image_picker's own JPEG compression on top. Doing it in one
      // place keeps the on-disk footprint consistent regardless of which
      // source (camera / gallery) the photo came from.
      final framed = await frame();
      if (framed == null) return;
      final relative = await UserImageStorage.importFrom(
        kind: UserImageKind.recipe,
        ownerId: recipeId,
        sourcePath: framed,
      );
      await discardFramed(framed);
      // Bust the in-memory Image.file cache so the new picture shows up
      // immediately instead of redrawing the previous bytes for this path.
      FileImage(File(await UserImageStorage.absolutePath(relative)))
          .evict();
      // Its thumbnails too, which are kept by size.
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      _bloc.add(UpdateImagePathEvent(relative));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).recipeSaveErrorLabel)),
      );
    }
  }

  Future<void> _onRemoveImage(BuildContext context) async {
    final current = _bloc.state.imagePath;
    if (current == null) return;
    await UserImageStorage.delete(current);
    _bloc.add(const UpdateImagePathEvent(null));
  }

  void _showSaveError(BuildContext context, SaveError error) {
    final s = S.of(context);
    final message = switch (error) {
      SaveError.nameRequired => s.recipeNameRequiredLabel,
      SaveError.needsIngredients => s.recipeNeedsIngredientsLabel,
      SaveError.invalidTotalWeight => s.recipeInvalidTotalWeightLabel,
      SaveError.unknown => s.recipeSaveErrorLabel,
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

}
