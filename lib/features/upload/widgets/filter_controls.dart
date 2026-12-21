part of '../view/upload_view.dart';

/// Look chips and the sliders on top of the look. Disabled while there is no photo.
class _FilterControls extends StatelessWidget {
  const _FilterControls({
    required this.state,
    required this.onLookSelected,
    required this.onSliderStarted,
    required this.onBrightnessChanged,
    required this.onContrastChanged,
    required this.onSliderReleased,
  });

  final UploadState state;
  final ValueChanged<Look> onLookSelected;
  final VoidCallback onSliderStarted;
  final ValueChanged<int> onBrightnessChanged;
  final ValueChanged<int> onContrastChanged;
  final VoidCallback onSliderReleased;

  @override
  Widget build(BuildContext context) {
    final enabled = state.photo != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final look in Look.values)
              ChoiceChip(
                label: Text(_Strings.look(look)),
                selected: look == state.look,
                onSelected: enabled ? (_) => onLookSelected(look) : null,
              ),
          ],
        ),
        _FilterSlider(
          label: _Strings.brightness,
          value: state.brightness,
          enabled: enabled,
          onStarted: onSliderStarted,
          onChanged: onBrightnessChanged,
          onReleased: onSliderReleased,
        ),
        _FilterSlider(
          label: _Strings.contrast,
          value: state.contrast,
          enabled: enabled,
          onStarted: onSliderStarted,
          onChanged: onContrastChanged,
          onReleased: onSliderReleased,
        ),
      ],
    );
  }
}
