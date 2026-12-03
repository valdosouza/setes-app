import 'package:flutter/material.dart';

/// Um segmento do [SetesSegmentedButton].
class SetesSegment<T> {
  const SetesSegment({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Encapsula [SegmentedButton] (decisão 11).
class SetesSegmentedButton<T> extends StatelessWidget {
  const SetesSegmentedButton({
    required this.segments,
    required this.selected,
    required this.onSelectionChanged,
    this.selectedForegroundColor,
    this.selectedBackgroundColor,
    super.key,
  });

  final List<SetesSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;
  final Color? selectedForegroundColor;
  final Color? selectedBackgroundColor;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
        segments: [
          for (final s in segments)
            ButtonSegment<T>(
              value: s.value,
              label: Text(s.label),
              icon: s.icon == null ? null : Icon(s.icon),
            ),
        ],
        selected: selected,
        onSelectionChanged: onSelectionChanged,
        style: selectedForegroundColor == null && selectedBackgroundColor == null
            ? null
            : SegmentedButton.styleFrom(
                selectedForegroundColor: selectedForegroundColor,
                selectedBackgroundColor: selectedBackgroundColor,
              ),
      );
}
