import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/app_bar_save_button.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/recipes/domain/saved_meals.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_picker.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/new_food_mode_switch.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/recipe_nutrition_summary.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/saved_meal_food_row.dart';
import 'package:opennutritracker/generated/l10n.dart';

class SavedMealEditorArguments {
  /// The meal to change.
  final SavedMealEntity? existing;

  /// What a new meal starts from, for a copy.
  final SavedMealEntity? template;

  /// Shows the toggle to make a food or a recipe instead.
  final bool newFood;

  const SavedMealEditorArguments({
    this.existing,
    this.template,
    this.newFood = false,
  });
}

/// Puts foods together under one name.
class SavedMealEditorScreen extends StatefulWidget {
  const SavedMealEditorScreen({super.key});

  @override
  State<SavedMealEditorScreen> createState() => _SavedMealEditorScreenState();
}

class _SavedMealEditorScreenState extends State<SavedMealEditorScreen> {
  final _name = TextEditingController();
  late final SavedMealEditorArguments _args;
  List<SavedMealItem> _items = const [];
  bool _foodsChanged = false;
  bool _usesImperialUnits = false;
  bool _started = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    unawaited(_loadUnits());
  }

  Future<void> _loadUnits() async {
    final config = await locator<GetConfigUsecase>().getConfig();
    if (mounted) {
      setState(() => _usesImperialUnits = config.usesImperialFoodUnits);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _args =
        ModalRoute.of(context)?.settings.arguments
            as SavedMealEditorArguments? ??
        const SavedMealEditorArguments();
    _name.text = _start?.name ?? '';
    _items = _start?.items ?? const [];
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  SavedMealEntity? get _start => _args.existing ?? _args.template;

  bool get _changed =>
      _foodsChanged || _name.text.trim() != (_start?.name ?? '');

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final textTheme = Theme.of(context).textTheme;
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    return PopScope(
      canPop: !_changed && !_saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: MediaQuery.textScalerOf(context).scale(kToolbarHeight),
          bottom: _args.newFood
              ? NewFoodModeSwitch(
                  current: NewFoodMode.meal,
                  usesImperialUnits: _usesImperialUnits,
                )
              : null,
          title: PageTitle(
            _args.existing == null ? s.newFoodLabel : s.savedMealEditTitle,
          ),
          actions: [
            AppBarSaveButton(
              identifier: 'saved-meal-save',
              saving: _saving,
              onPressed: _save,
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(Dimens.spacing16),
          children: [
            Semantics(
              identifier: 'saved-meal-name',
              child: TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: s.savedMealNameLabel),
              ),
            ),
            const SizedBox(height: Dimens.spacing24),
            Text(
              s.myFoodsTabFoods,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Dimens.spacing8),
            if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: Dimens.spacing16,
                ),
                child: Center(
                  child: Text(
                    s.savedMealNoFoodsLabel,
                    style: textTheme.bodyMedium?.copyWith(
                      color: palette.textMuted,
                    ),
                  ),
                ),
              ),
            for (final (i, item) in _items.indexed)
              SavedMealFoodRow(
                item: item,
                usesImperialUnits: _usesImperialUnits,
                onTap: () => _changeAmount(i),
                trailing: IconButton(
                  tooltip: s.dialogDeleteLabel,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: palette.textMuted,
                  ),
                  onPressed: () => _setItems([..._items]..removeAt(i)),
                ),
              ),
            const SizedBox(height: Dimens.spacing8),
            Semantics(
              identifier: 'saved-meal-add-food',
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: Dimens.spacing16,
                  ),
                  side: BorderSide(
                    color: palette.border,
                    width: Dimens.hairline,
                  ),
                  shape: Dimens.shapeM,
                ),
                onPressed: _addFood,
                icon: const Icon(Icons.add_rounded),
                label: Text(s.savedMealAddFoodAction),
              ),
            ),
            const SizedBox(height: Dimens.spacing24),
            RecipeNutritionSummary.ofMeal(
              SavedMealEntity(
                id: '',
                name: '',
                items: _items,
                createdAt: DateTime(0),
                updatedAt: DateTime(0),
              ),
            ),
            const SizedBox(height: Dimens.spacing32),
          ],
        ),
      ),
    );
  }

  void _setItems(List<SavedMealItem> items) => setState(() {
    _items = items;
    _foodsChanged = true;
  });

  Future<void> _addFood() async {
    final meal = await pickIngredient(context, forMeal: true);
    if (meal == null || !mounted) return;
    final item = await askSavedMealAmount(
      context,
      meal,
      usesImperialUnits: _usesImperialUnits,
    );
    if (item != null && mounted) _setItems([..._items, item]);
  }

  Future<void> _changeAmount(int i) async {
    final changed = await askSavedMealAmount(
      context,
      _items[i].meal,
      current: _items[i],
      usesImperialUnits: _usesImperialUnits,
    );
    if (changed != null && mounted) _setItems([..._items]..[i] = changed);
  }

  Future<void> _save() async {
    final s = S.of(context);
    final name = _name.text.trim();
    final missing = name.isEmpty
        ? s.savedMealNameRequired
        : _items.isEmpty
        ? s.savedMealFoodsRequired
        : null;
    if (missing != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(missing)));
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    final savedMeals = locator<SavedMeals>();
    final existing = _args.existing;
    if (existing == null) {
      await savedMeals.create(name, _items);
    } else {
      await savedMeals.update(existing.copyWith(name: name, items: _items));
    }
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(s.savedMealSavedSnack)));
    Navigator.of(context).pop();
  }

  Future<bool> _confirmDiscard() async {
    final s = S.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: Text(s.discardChangesTitle),
            content: Text(s.discardChangesContent),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(s.dialogCancelLabel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(s.discardChangesConfirmLabel),
              ),
            ],
          ),
        ) ??
        false;
  }
}
