import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_film_client.dart';
import 'film_client.dart';

final filmClientProvider = Provider<FilmClient>((_) => DeviceFilmClient());
