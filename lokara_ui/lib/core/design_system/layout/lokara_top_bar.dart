import 'package:flutter/material.dart';

import '../theme/lokara_color_tokens.dart';
import '../theme/lokara_gradients.dart';
import '../theme/lokara_theme_engine.dart';
import '../theme/lokara_theme_family.dart';

/// Single Page Title Rule: Every screen's page title lives exclusively inside
/// [LokaraTopBar] and is center-aligned across all form factors.
class LokaraTopBar extends StatelessWidget implements PreferredSizeWidget {
  const LokaraTopBar({
    super.key,
    required this.title,
    required this.themeController,
    this.leading,
    this.extraActions = const [],
  });

  final String title;
  final LokaraThemeController themeController;
  final Widget? leading;
  final List<Widget> extraActions;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = themeController.mode == LokaraThemeMode.dark;

    return Container(
      decoration: BoxDecoration(
        gradient: LokaraGradients.navigation(c),
        border: Border(bottom: BorderSide(color: c.navigationBorder, width: 1)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              SizedBox(
                width: 96,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child:
                      leading ??
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.asset(
                            'assets/icons/lokara_icon.png',
                            width: 36,
                            height: 36,
                            fit: BoxFit.cover,
                            semanticLabel: 'LOKARA emblem',
                          ),
                        ),
                      ),
                ),
              ),
              Expanded(
                child: Center(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ...extraActions,
                    IconButton(
                      tooltip: isDark
                          ? 'Switch to Light Mode'
                          : 'Switch to Dark Mode',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: themeController.toggleMode,
                      icon: Icon(
                        isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        color: c.iconPrimary,
                      ),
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
