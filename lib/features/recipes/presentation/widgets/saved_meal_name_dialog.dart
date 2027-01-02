import 'package:flutter/material.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Asks what to call a meal that is being saved. Null when cancelled.
Future<String?> askSavedMealName(BuildContext context, String suggestion) =>
    showDialog<String>(
      context: context,
      builder: (_) => _SavedMealNameDialog(suggestion),
    );

class _SavedMealNameDialog extends StatefulWidget {
  final String suggestion;

  const _SavedMealNameDialog(this.suggestion);

  @override
  State<_SavedMealNameDialog> createState() => _SavedMealNameDialogState();
}

class _SavedMealNameDialogState extends State<_SavedMealNameDialog> {
  late final _name = TextEditingController(text: widget.suggestion)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.suggestion.length,
    );
  bool _missing = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _missing = true);
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(S.of(context).savedMealSaveAction),
    content: Semantics(
      identifier: 'saved-meal-name',
      child: TextField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          labelText: S.of(context).savedMealNameLabel,
          errorText: _missing ? S.of(context).savedMealNameRequired : null,
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(S.of(context).dialogCancelLabel),
      ),
      FilledButton(
        onPressed: _save,
        child: Text(S.of(context).buttonSaveLabel),
      ),
    ],
  );
}
