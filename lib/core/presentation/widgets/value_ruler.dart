import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';

/// Picks a number by dragging a ruler. The chosen value stands above the
/// ticks, so nothing is ever drawn over it.
class ValueRuler extends StatefulWidget {
  final double min;
  final double max;
  final double step;
  final double initial;
  final String unit;
  final ValueChanged<double> onChanged;

  const ValueRuler({
    super.key,
    required this.min,
    required this.max,
    required this.step,
    required this.initial,
    required this.unit,
    required this.onChanged,
  });

  @override
  State<ValueRuler> createState() => _ValueRulerState();
}

class _ValueRulerState extends State<ValueRuler> {
  static const _gap = 10.0;
  static const _perLabel = 10; // a longer tick with a number every ten

  // Whole steps from zero, so the numbered ticks are always round numbers.
  late final int _first = (widget.min / widget.step).ceil();
  late final int _last = (widget.max / widget.step).floor();
  late int _index = (widget.initial / widget.step).round().clamp(_first, _last);
  late final _controller = FixedExtentScrollController(
    initialItem: _index - _first,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _text(int index) {
    final value = (index * widget.step).toStringAsFixed(1);
    return value.endsWith('.0') ? value.substring(0, value.length - 2) : value;
  }

  void _select(int item) {
    setState(() => _index = _first + item);
    widget.onChanged(double.parse((_index * widget.step).toStringAsFixed(1)));
  }

  void _move(int by) => _controller.jumpToItem(
    (_index + by).clamp(_first, _last) - _first,
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final accent = Theme.of(context).colorScheme.primary;
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    final labelHeight = MediaQuery.textScalerOf(context).scale(18);

    Widget tick(int index) {
      final numbered = index % _perLabel == 0;
      return RotatedBox(
        quarterTurns: 1,
        child: OverflowBox(
          maxWidth: _gap * _perLabel,
          child: Column(
            children: [
              SizedBox(
                height: 32,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    width: 1.5,
                    height: numbered ? 24 : 14,
                    color: palette.textMuted.withValues(
                      alpha: numbered ? 1 : 0.5,
                    ),
                  ),
                ),
              ),
              if (numbered)
                SizedBox(
                  height: labelHeight,
                  child: Text(
                    _text(index),
                    maxLines: 1,
                    style: text.bodySmall?.copyWith(color: palette.textMuted),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      slider: true,
      value: '${_text(_index)} ${widget.unit}',
      increasedValue: '${_text((_index + 1).clamp(_first, _last))} ${widget.unit}',
      decreasedValue: '${_text((_index - 1).clamp(_first, _last))} ${widget.unit}',
      onIncrease: () => _move(1),
      onDecrease: () => _move(-1),
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${_text(_index)} ${widget.unit}', style: text.headlineSmall),
            const SizedBox(height: 12),
            SizedBox(
              height: 32 + labelHeight,
              child: Stack(
                children: [
                  // Fades out at both ends, so no number is ever cut in half.
                  ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.black,
                        Colors.black,
                        Colors.transparent,
                      ],
                      stops: [0.03, 0.2, 0.8, 0.97],
                    ).createShader(rect),
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: ListWheelScrollView.useDelegate(
                        controller: _controller,
                        physics: const FixedExtentScrollPhysics(),
                        itemExtent: _gap,
                        diameterRatio: 100,
                        onSelectedItemChanged: _select,
                        childDelegate: ListWheelChildBuilderDelegate(
                          childCount: _last - _first + 1,
                          builder: (_, item) => tick(_first + item),
                        ),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        width: 3,
                        height: 30,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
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
