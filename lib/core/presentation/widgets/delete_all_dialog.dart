import 'package:flutter/material.dart';
import 'package:opennutritracker/generated/l10n.dart';

class DeleteAllDialog extends StatelessWidget {
  const DeleteAllDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(S.of(context).deleteTimeDialogPluralTitle),
      content: Text(S.of(context).deleteTimeDialogPluralContent),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: Text(S.of(context).dialogCancelLabel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () {
            Navigator.of(context).pop(true);
          },
          child: Text(S.of(context).dialogDeleteLabel),
        ),
      ],
    );
  }
}
