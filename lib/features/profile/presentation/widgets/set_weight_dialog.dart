import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/pick_time.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/features/profile/presentation/widgets/body_weight_input.dart';
import 'package:opennutritracker/generated/l10n.dart';

class SetWeightDialog extends StatefulWidget {
  /// The user's current weight in kilograms. All display and input are handled
  /// internally per [unit]; callers always work in kg.
  final double initialKg;
  final BodyWeightUnit unit;

  /// When true, the dialog shows a date selector so a reading can be logged
  /// against a past day (backfilling history from the Trends view), and it
  /// pops `(weight: ..., date: ...)` where weight is kg. When false — the
  /// default, used by the home chip — it logs against today and pops just the
  /// kg double, so existing callers are unaffected.
  final bool allowDateSelection;

  const SetWeightDialog({
    super.key,
    required this.initialKg,
    required this.unit,
    this.allowDateSelection = false,
  });

  @override
  State<SetWeightDialog> createState() => _SetWeightDialogState();
}

class _SetWeightDialogState extends State<SetWeightDialog> {
  /// What is typed, in kg; null while it is empty or out of range.
  late double? _kg = widget.initialKg;

  // Date-only (midnight) so it never sits after the date-only lastDate bound.
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      builder: fitPicker,
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  void _submit() {
    final kg = _kg;
    if (kg == null) return;
    if (widget.allowDateSelection) {
      Navigator.pop(context, (weight: kg, date: _selectedDate));
    } else {
      Navigator.pop(context, kg);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(S.of(context).selectWeightDialogLabel),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Typed, to two decimals, in every unit: a wheel moved in tenths.
            BodyWeightInput(
              initialKg: widget.initialKg,
              unit: widget.unit,
              identifierPrefix: 'set-weight-dialog',
              autofocus: true,
              onChangedKg: (kg) => setState(() => _kg = kg),
            ),
            if (widget.allowDateSelection) ...[
              const SizedBox(height: 8),
              Semantics(
                identifier: 'weight-date-picker',
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today_rounded, size: 18),
                  label: Text(
                    MaterialLocalizations.of(
                      context,
                    ).formatMediumDate(_selectedDate),
                  ),
                  onPressed: _pickDate,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: Text(S.of(context).dialogCancelLabel),
        ),
        Semantics(
          identifier: 'set-weight-dialog-ok',
          child: FilledButton(
            onPressed: _kg == null ? null : _submit,
            child: Text(S.of(context).dialogOKLabel),
          ),
        ),
      ],
    );
  }
}
