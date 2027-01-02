import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/film/view/film_page.dart';
import '../../features/home/view/home_page.dart';
import '../../features/licences/view/licences_page.dart';
import '../../features/picture/view/picture_page.dart';
import '../../features/report/view/report_page.dart';
import '../../features/viewport/view/viewport_page.dart';
import 'routes.dart';
import 'unknown_page.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      GoRoute(path: Routes.home, builder: (_, _) => const HomePage()),
      GoRoute(path: Routes.viewport, builder: (_, _) => const ViewportPage()),
      GoRoute(path: Routes.picture, builder: (_, _) => const PicturePage()),
      GoRoute(path: Routes.film, builder: (_, _) => const FilmPage()),
      GoRoute(path: Routes.report, builder: (_, _) => const ReportPage()),
      GoRoute(path: Routes.licences, builder: (_, _) => const LicencesPage()),
    ],
    errorBuilder: (_, _) => const UnknownPage(),
  );
  ref.onDispose(router.dispose);
  return router;
});
