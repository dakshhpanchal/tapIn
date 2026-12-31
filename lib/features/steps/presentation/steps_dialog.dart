import 'package:opennutritracker/core/presentation/widgets/title_with_reset.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// What [showStepsDialog] returns when saved: the typed number, or null
/// when Clear was pressed. The dialog itself returns null on Cancel.
typedef StepsDialogResult = ({int? steps});

String formatSteps(BuildContext context, num steps) => NumberFormat.decimalPattern(
  Localizations.localeOf(context).toString(),
).format(steps.round());

/// Asks for a whole number of steps. It sets the value, never adds to it.
Future<StepsDialogResult?> showStepsDialog(
  BuildContext context, {
  required String title,
  int? initial,
  bool allowClear = true,
  int min = 0,
  int max = 200000,
  String identifier = 'steps-dialog',
}) => showDialog<StepsDialogResult>(
  context: context,
  builder: (_) => _StepsDialog(
    title: title,
    initial: initial,
    allowClear: allowClear,
    min: min,
    max: max,
    identifier: identifier,
  ),
);

class _StepsDialog extends StatefulWidget {
  final String title;
  final int? initial;
  final bool allowClear;
  final int min;
  final int max;
  final String identifier;

  const _StepsDialog({
    required this.title,
    required this.initial,
    required this.allowClear,
    required this.min,
    required this.max,
    required this.identifier,
  });

  @override
  State<_StepsDialog> createState() => _StepsDialogState();
}

class _StepsDialogState extends State<_StepsDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final text = widget.initial?.toString() ?? '';
    // The shown value is selected, so typing replaces it.
    _controller = TextEditingController(text: text)
      ..selection = TextSelection(baseOffset: 0, extentOffset: text.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? get _value {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null) return null;
    return parsed.clamp(widget.min, widget.max);
  }

  void _save() {
    final value = _value;
    if (value == null) return;
    Navigator.of(context).pop<StepsDialogResult>((steps: value));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      scrollable: true,
      shape: Dimens.shapeL,
      title: widget.allowClear && widget.initial != null
          ? TitleWithReset(
              title: widget.title,
              action: Semantics(
                identifier: '${widget.identifier}-clear',
                container: true,
                child: TextButton(
                  onPressed: () =>
                      Navigator.of(context).pop<StepsDialogResult>((steps: null)),
                  child: Text(s.stepsClear),
                ),
              ),
            )
          : Text(widget.title),
      content: Semantics(
        identifier: '${widget.identifier}-field',
        child: TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          decoration: InputDecoration(labelText: s.stepsFieldLabel),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
      ),
      actions: [
        Semantics(
          identifier: '${widget.identifier}-cancel',
          container: true,
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.dialogCancelLabel),
          ),
        ),
        Semantics(
          identifier: '${widget.identifier}-save',
          container: true,
          child: FilledButton(
            onPressed: _value == null ? null : _save,
            child: Text(s.buttonSaveLabel),
          ),
        ),
      ],
    );
  }
}
