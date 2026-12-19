import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../shared/providers/theme_provider.dart';
import '../../core/theme/app_theme.dart';

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final appearance = context.watch<ThemeProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          for (final option in AppThemeType.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: _ThemeChoice(
                option: option,
                selected: appearance.themeType == option,
                onTap: () => appearance.setTheme(option),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThemeChoice extends StatelessWidget {
  final AppThemeType option;
  final bool selected;
  final VoidCallback onTap;
  const _ThemeChoice({
    required this.option,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final preview = option.theme;
    final colors = preview.colorScheme;
    final active = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: selected
                ? active
                : Theme.of(context).colorScheme.outlineVariant,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 94,
                decoration: option == AppThemeType.glass
                    ? AppTheme.glassBackground
                    : BoxDecoration(color: preview.scaffoldBackgroundColor),
                alignment: Alignment.center,
                child: ExcludeSemantics(
                  child: Container(
                    width: 184,
                    height: 54,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colors.outlineVariant),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .09),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: colors.primary,
                          size: 23,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 5,
                                width: 68,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(height: 6),
                              Container(
                                height: 4,
                                width: 42,
                                color: colors.outlineVariant,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.more_horiz, color: colors.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        option.label,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    for (final color in [
                      colors.primary,
                      colors.primaryContainer,
                      preview.scaffoldBackgroundColor,
                    ])
                      Container(
                        width: 17,
                        height: 17,
                        margin: const EdgeInsets.only(right: 5),
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.outlineVariant),
                        ),
                      ),
                    const SizedBox(width: 12),
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: active,
                      size: 21,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
