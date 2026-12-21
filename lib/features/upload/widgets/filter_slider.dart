part of '../view/upload_view.dart';

/// A slider from -100 to 100. Every [onStarted] is followed by one [onReleased], even if the slider is disabled
/// or removed while held.
class _FilterSlider extends StatefulWidget {
  const _FilterSlider({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onStarted,
    required this.onChanged,
    required this.onReleased,
  });

  final String label;
  final int value;
  final bool enabled;
  final VoidCallback onStarted;
  final ValueChanged<int> onChanged;
  final VoidCallback onReleased;

  @override
  State<_FilterSlider> createState() => _FilterSliderState();
}

class _FilterSliderState extends State<_FilterSlider> {
  bool _held = false;

  @override
  void didUpdateWidget(_FilterSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _release();
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(flex: 2, child: Text(widget.label)),
      Expanded(
        flex: 5,
        child: Slider(
          value: widget.value.toDouble(),
          min: -100,
          max: 100,
          onChangeStart: (_) => _hold(),
          onChanged: widget.enabled ? (value) => widget.onChanged(value.round()) : null,
          onChangeEnd: (_) => _release(),
        ),
      ),
    ],
  );

  void _hold() {
    _held = true;
    widget.onStarted();
  }

  void _release() {
    if (!_held) return;
    _held = false;
    widget.onReleased();
  }
}
