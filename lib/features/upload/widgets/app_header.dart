part of '../view/upload_view.dart';

/// The logo and the app name at the top of the main screen, and in debug builds the test pattern switch.
class _AppHeader extends StatelessWidget {
  const _AppHeader({required this.sendTestPattern, required this.onTestPatternToggled});

  /// Room the name always leaves for the debug checkbox and a little of its label.
  static const double _minCheckboxWidth = 96;

  final bool sendTestPattern;
  final ValueChanged<bool> onTestPatternToggled;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        const AppLogo(),
        const SizedBox(width: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                // Not flexible: that would share the width with the checkbox and pull it off the right end.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: (constraints.maxWidth - (kDebugMode ? _minCheckboxWidth : 0)).clamp(0, double.infinity),
                  ),
                  child: Text(
                    _Strings.appName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleLarge,
                  ),
                ),
                if (kDebugMode)
                  Expanded(
                    child: CheckboxListTile(
                      // Two lines at most, so the header cannot grow and squeeze the picture.
                      title: Text(
                        _Strings.sendTestPattern,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: textTheme.labelSmall,
                      ),
                      value: sendTestPattern,
                      onChanged: (on) => onTestPatternToggled(on ?? false),
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: const EdgeInsets.only(left: 8),
                      horizontalTitleGap: 4,
                      minVerticalPadding: 0,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
