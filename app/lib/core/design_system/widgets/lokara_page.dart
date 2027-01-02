import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../layout/window_size.dart';
import '../../navigation/routes.dart';
import '../theme/app_theme.dart';

/// The frame of every page: background, centred title, way back.
/// The title stands here only and is not repeated in the page.
class LokaraPage extends StatelessWidget {
  const LokaraPage({
    required this.title,
    required this.child,
    this.isStart = false,
    super.key,
  }) : _scrolls = true;

  /// For pages that fill the window themselves, such as the 3D view.
  const LokaraPage.filled({required this.title, required this.child, super.key})
    : _scrolls = false,
      isStart = false;

  final String title;
  final Widget child;

  /// The first page has nothing to go back to.
  final bool isStart;
  final bool _scrolls;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0, 0.55, 1],
            colors: colors.background,
          ),
        ),
        child: Scaffold(
          body: SafeArea(
            bottom: _scrolls,
            child: Column(
              children: [
                _TopBar(title: title, hasBack: !isStart),
                Expanded(child: _scrolls ? _scrolling(context) : child),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _scrolling(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(
      Gap.medium,
      Gap.small,
      Gap.medium,
      Gap.large,
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: readingWidth),
        child: child,
      ),
    ),
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.hasBack});

  final String title;
  final bool hasBack;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.small,
        vertical: Gap.small,
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: touchTarget,
            child: !hasBack
                ? null
                : IconButton(
                    tooltip: 'Back',
                    color: context.colors.text,
                    icon: const Icon(Icons.arrow_back),
                    // Opened by a link, a page has nothing behind it.
                    onPressed: () =>
                        router.canPop() ? router.pop() : router.go(Routes.home),
                  ),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (area) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: context.colors.gold,
                ).createShader(area),
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: context.texts.headlineSmall,
                ),
              ),
            ),
          ),
          const SizedBox.square(dimension: touchTarget),
        ],
      ),
    );
  }
}
