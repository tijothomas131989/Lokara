import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// The 7 independent creation pipelines launched from Create New (+).
enum LokaraPipelineKind {
  newProject('new_project', 'New Project'),
  newStory('new_story', 'New Story'),
  newScene('new_scene', 'New Scene'),
  generateWorld('generate_world', 'Generate World'),
  createCharacter('create_character', 'Create Character'),
  createEnvironment('create_environment', 'Create Environment'),
  importProject('import_project', 'Import Project');

  const LokaraPipelineKind(this.routeKey, this.title);
  final String routeKey;
  final String title;
}

/// Execution lifecycle for one step inside any creation pipeline.
enum LokaraPipelineStepStatus {
  pending,
  loadingModel,
  running,
  validating,
  checkpointed,
  done,
  skipped,
  failed,
}

/// One step tracked by [LokaraPipelineRunner] and shown in the stepper UI.
class LokaraPipelineStep {
  const LokaraPipelineStep({
    required this.id,
    required this.title,
    required this.subtitle,
    this.taskSlot,
    this.status = LokaraPipelineStepStatus.pending,
    this.executionLabel,
    this.error,
  });

  final String id;
  final String title;
  final String subtitle;
  final String? taskSlot; // Optional AI model routing slot
  final LokaraPipelineStepStatus status;
  final String? executionLabel;
  final String? error;

  LokaraPipelineStep copyWith({
    LokaraPipelineStepStatus? status,
    String? executionLabel,
    String? error,
  }) => LokaraPipelineStep(
    id: id,
    title: title,
    subtitle: subtitle,
    taskSlot: taskSlot,
    status: status ?? this.status,
    executionLabel: executionLabel ?? this.executionLabel,
    error: error,
  );
}

class LokaraStoryBeat {
  const LokaraStoryBeat({
    required this.index,
    required this.actTitle,
    required this.sceneTitle,
    required this.location,
    required this.summary,
    this.characters = const [],
    this.dialogue = '',
    this.narration = '',
  });

  final int index;
  final String actTitle;
  final String sceneTitle;
  final String location;
  final String summary;
  final List<String> characters;
  final String dialogue;
  final String narration;

  Map<String, dynamic> toJson() => {
    'index': index,
    'actTitle': actTitle,
    'sceneTitle': sceneTitle,
    'location': location,
    'summary': summary,
    'characters': characters,
    'dialogue': dialogue,
    'narration': narration,
  };

  factory LokaraStoryBeat.fromJson(Map<String, dynamic> j) => LokaraStoryBeat(
    index: ((j['index'] as num?) ?? 1).toInt(),
    actTitle: (j['actTitle'] as String?) ?? 'Act I',
    sceneTitle: (j['sceneTitle'] as String?) ?? 'Opening Scene',
    location: (j['location'] as String?) ?? 'Valley Trail',
    summary: (j['summary'] as String?) ?? '',
    characters: ((j['characters'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toList(),
    dialogue: (j['dialogue'] as String?) ?? '',
    narration: (j['narration'] as String?) ?? '',
  );
}

class LokaraStoryArtifact {
  const LokaraStoryArtifact({
    required this.storyId,
    required this.projectId,
    required this.title,
    required this.premise,
    required this.genre,
    required this.mood,
    required this.languageCode,
    required this.targetLength,
    required this.logline,
    required this.beats,
    required this.engineUsed,
    required this.updatedAtUtc,
  });

  final String storyId;
  final String projectId;
  final String title;
  final String premise;
  final String genre;
  final String mood;
  final String languageCode;
  final String targetLength;
  final String logline;
  final List<LokaraStoryBeat> beats;
  final String engineUsed;
  final String updatedAtUtc;

  String toScriptMarkdown() {
    final sb = StringBuffer()
      ..writeln('# $title')
      ..writeln()
      ..writeln(
        '**Genre:** $genre · **Mood:** $mood · **Language:** $languageCode · **Length:** $targetLength',
      )
      ..writeln('**Engine:** $engineUsed')
      ..writeln()
      ..writeln('## Logline')
      ..writeln(logline)
      ..writeln();
    for (final b in beats) {
      sb
        ..writeln('## ${b.actTitle} — Scene ${b.index}: ${b.sceneTitle}')
        ..writeln('*Location:* ${b.location}')
        ..writeln()
        ..writeln(b.summary);
      if (b.characters.isNotEmpty) {
        sb.writeln('\n*Cast:* ${b.characters.join(', ')}');
      }
      if (b.narration.isNotEmpty) {
        sb.writeln('\n**NARRATOR:** ${b.narration}');
      }
      if (b.dialogue.isNotEmpty) {
        sb.writeln('\n**DIALOGUE:** ${b.dialogue}');
      }
      sb.writeln();
    }
    return sb.toString();
  }

  Map<String, dynamic> toJson() => {
    'storyId': storyId,
    'projectId': projectId,
    'title': title,
    'premise': premise,
    'genre': genre,
    'mood': mood,
    'languageCode': languageCode,
    'targetLength': targetLength,
    'logline': logline,
    'beats': beats.map((b) => b.toJson()).toList(),
    'engineUsed': engineUsed,
    'updatedAtUtc': updatedAtUtc,
  };
}

class LokaraShotSpec {
  const LokaraShotSpec({
    required this.index,
    required this.shotType,
    required this.focalLengthMm,
    required this.durationSec,
    required this.cameraMove,
    required this.description,
  });

  final int index;
  final String shotType;
  final int focalLengthMm;
  final double durationSec;
  final String cameraMove;
  final String description;

  Map<String, dynamic> toJson() => {
    'index': index,
    'shotType': shotType,
    'focalLengthMm': focalLengthMm,
    'durationSec': durationSec,
    'cameraMove': cameraMove,
    'description': description,
  };
}

class LokaraSceneArtifact {
  const LokaraSceneArtifact({
    required this.sceneId,
    required this.projectId,
    required this.title,
    required this.locationLabel,
    required this.lightingMood,
    required this.weather,
    required this.castNames,
    required this.shots,
    required this.audioCues,
    required this.physicsValidated,
    required this.engineUsed,
    required this.updatedAtUtc,
    this.storyBeatRef,
  });

  final String sceneId;
  final String projectId;
  final String title;
  final String locationLabel;
  final String lightingMood;
  final String weather;
  final List<String> castNames;
  final List<LokaraShotSpec> shots;
  final List<String> audioCues;
  final bool physicsValidated;
  final String engineUsed;
  final String updatedAtUtc;
  final String? storyBeatRef;

  double get totalDurationSec =>
      shots.fold<double>(0.0, (sum, s) => sum + s.durationSec);

  Map<String, dynamic> toJson() => {
    'sceneId': sceneId,
    'projectId': projectId,
    'title': title,
    'storyBeatRef': storyBeatRef,
    'locationLabel': locationLabel,
    'lightingMood': lightingMood,
    'weather': weather,
    'castNames': castNames,
    'shots': shots.map((s) => s.toJson()).toList(),
    'audioCues': audioCues,
    'physicsValidated': physicsValidated,
    'totalDurationSec': totalDurationSec,
    'engineUsed': engineUsed,
    'updatedAtUtc': updatedAtUtc,
  };
}

class LokaraWorldArtifact {
  const LokaraWorldArtifact({
    required this.worldId,
    required this.projectId,
    required this.title,
    required this.prompt,
    required this.seed,
    required this.layoutMode,
    required this.terrainProfile,
    required this.hydrologyMode,
    required this.biome,
    required this.architectureStyle,
    required this.qualityTier,
    required this.rulesPassed,
    required this.pbrSurfaceCount,
    required this.engineUsed,
    required this.updatedAtUtc,
  });

  final String worldId;
  final String projectId;
  final String title;
  final String prompt;
  final int seed;
  final String layoutMode;
  final String terrainProfile;
  final String hydrologyMode;
  final String biome;
  final String architectureStyle;
  final String qualityTier;
  final int rulesPassed;
  final int pbrSurfaceCount;
  final String engineUsed;
  final String updatedAtUtc;

  Map<String, dynamic> toJson() => {
    'worldId': worldId,
    'projectId': projectId,
    'title': title,
    'prompt': prompt,
    'seed': seed,
    'layoutMode': layoutMode,
    'terrainProfile': terrainProfile,
    'hydrologyMode': hydrologyMode,
    'biome': biome,
    'architectureStyle': architectureStyle,
    'qualityTier': qualityTier,
    'rulesPassed': rulesPassed,
    'pbrSurfaceCount': pbrSurfaceCount,
    'engineUsed': engineUsed,
    'updatedAtUtc': updatedAtUtc,
  };
}

class LokaraCharacterArtifact {
  const LokaraCharacterArtifact({
    required this.characterId,
    required this.projectId,
    required this.name,
    required this.role,
    required this.ageGroup,
    required this.heightCm,
    required this.buildType,
    required this.traits,
    required this.outfit,
    required this.rigPreset,
    required this.voiceEngine,
    required this.languageCode,
    required this.sampleLine,
    required this.animations,
    required this.engineUsed,
    required this.updatedAtUtc,
    this.referenceAssetPath,
  });

  final String characterId;
  final String projectId;
  final String name;
  final String role;
  final String ageGroup;
  final int heightCm;
  final String buildType;
  final String traits;
  final String outfit;
  final String rigPreset;
  final String voiceEngine;
  final String languageCode;
  final String sampleLine;
  final List<String> animations;
  final String engineUsed;
  final String updatedAtUtc;
  final String? referenceAssetPath;

  Map<String, dynamic> toJson() => {
    'characterId': characterId,
    'projectId': projectId,
    'name': name,
    'role': role,
    'ageGroup': ageGroup,
    'heightCm': heightCm,
    'buildType': buildType,
    'traits': traits,
    'outfit': outfit,
    'rigPreset': rigPreset,
    'voiceEngine': voiceEngine,
    'languageCode': languageCode,
    'sampleLine': sampleLine,
    'animations': animations,
    'referenceAssetPath': referenceAssetPath,
    'engineUsed': engineUsed,
    'updatedAtUtc': updatedAtUtc,
  };
}

class LokaraEnvironmentArtifact {
  const LokaraEnvironmentArtifact({
    required this.environmentId,
    required this.projectId,
    required this.name,
    required this.setting,
    required this.prompt,
    required this.backdropMode,
    required this.depthParallax,
    required this.timeOfDay,
    required this.weather,
    required this.lightingMood,
    required this.dressingKit,
    required this.ambienceCue,
    required this.engineUsed,
    required this.updatedAtUtc,
  });

  final String environmentId;
  final String projectId;
  final String name;
  final String setting;
  final String prompt;
  final String backdropMode;
  final bool depthParallax;
  final String timeOfDay;
  final String weather;
  final String lightingMood;
  final List<String> dressingKit;
  final String ambienceCue;
  final String engineUsed;
  final String updatedAtUtc;

  Map<String, dynamic> toJson() => {
    'environmentId': environmentId,
    'projectId': projectId,
    'name': name,
    'setting': setting,
    'prompt': prompt,
    'backdropMode': backdropMode,
    'depthParallax': depthParallax,
    'timeOfDay': timeOfDay,
    'weather': weather,
    'lightingMood': lightingMood,
    'dressingKit': dressingKit,
    'ambienceCue': ambienceCue,
    'engineUsed': engineUsed,
    'updatedAtUtc': updatedAtUtc,
  };
}

/// Atomic workspace artifact persistence under `projects/<id>/...`.
/// Every write uses `.tmp` + rename and rejects path-traversal characters.
class LokaraPipelineWorkspaceStore {
  LokaraPipelineWorkspaceStore._();

  static String safeId(String raw) {
    final clean = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return clean.isEmpty
        ? 'item_${DateTime.now().millisecondsSinceEpoch}'
        : clean;
  }

  static Future<File?> _writeAtomicJson(
    String dataRoot,
    String projectId,
    String relPath,
    Map<String, dynamic> payload,
  ) async {
    if (dataRoot.isEmpty ||
        relPath.contains('..') ||
        projectId.contains('..')) {
      return null;
    }
    final pid = safeId(projectId);
    final file = File('$dataRoot/projects/$pid/$relPath');
    return _writeLocked(
      file,
      const JsonEncoder.withIndent('  ').convert(payload),
    );
  }

  static Future<File?> _writeAtomicText(
    String dataRoot,
    String projectId,
    String relPath,
    String text,
  ) async {
    if (dataRoot.isEmpty ||
        relPath.contains('..') ||
        projectId.contains('..')) {
      return null;
    }
    final pid = safeId(projectId);
    final file = File('$dataRoot/projects/$pid/$relPath');
    return _writeLocked(file, text);
  }

  static int _writeSeq = 0;
  static final Map<String, Future<void>> _writeLocks = <String, Future<void>>{};

  static Future<File> _writeLocked(File target, String content) async {
    final key = target.path;
    final prev = _writeLocks[key] ?? Future<void>.value();
    final completer = Completer<void>();
    _writeLocks[key] = completer.future;

    await prev.catchError((_) {});
    try {
      await target.parent.create(recursive: true);
      final seq = _writeSeq++;
      final tmp = File(
        '${target.path}.${DateTime.now().microsecondsSinceEpoch}.$seq.tmp',
      );
      await tmp.writeAsString(content, flush: true);
      try {
        return await tmp.rename(target.path);
      } on FileSystemException {
        if (target.existsSync()) await target.delete();
        return await tmp.rename(target.path);
      }
    } finally {
      completer.complete();
      if (identical(_writeLocks[key], completer.future)) {
        _writeLocks.remove(key);
      }
    }
  }

  static Future<void> seedProjectWorkspace(
    String dataRoot,
    String projectId, {
    required String title,
    required String format,
    required String languageCode,
    required String qualityTier,
    required String template,
  }) async {
    if (dataRoot.isEmpty) return;
    final pid = safeId(projectId);
    for (final dir in const [
      'story',
      'scenes',
      'worlds',
      'environments',
      'characters',
      'assets',
      'recovery',
    ]) {
      await Directory('$dataRoot/projects/$pid/$dir').create(recursive: true);
    }
    await _writeAtomicJson(dataRoot, pid, 'pipeline_meta.json', {
      'projectId': pid,
      'title': title,
      'format': format,
      'languageCode': languageCode,
      'qualityTier': qualityTier,
      'template': template,
      'schemaVersion': 1,
      'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
    });
  }

  static Future<String?> saveStory(
    String dataRoot,
    LokaraStoryArtifact story,
  ) async {
    final jsonFile = await _writeAtomicJson(
      dataRoot,
      story.projectId,
      'story/story.json',
      story.toJson(),
    );
    await _writeAtomicText(
      dataRoot,
      story.projectId,
      'story/script.md',
      story.toScriptMarkdown(),
    );
    return jsonFile?.path;
  }

  static Future<String?> saveScene(
    String dataRoot,
    LokaraSceneArtifact scene,
  ) async {
    final f = await _writeAtomicJson(
      dataRoot,
      scene.projectId,
      'scenes/${safeId(scene.sceneId)}.json',
      scene.toJson(),
    );
    return f?.path;
  }

  static Future<String?> saveWorld(
    String dataRoot,
    LokaraWorldArtifact world,
  ) async {
    final f = await _writeAtomicJson(
      dataRoot,
      world.projectId,
      'worlds/${safeId(world.worldId)}.json',
      world.toJson(),
    );
    return f?.path;
  }

  static Future<String?> saveCharacter(
    String dataRoot,
    LokaraCharacterArtifact character,
  ) async {
    final f = await _writeAtomicJson(
      dataRoot,
      character.projectId,
      'characters/${safeId(character.characterId)}.json',
      character.toJson(),
    );
    return f?.path;
  }

  static Future<String?> saveEnvironment(
    String dataRoot,
    LokaraEnvironmentArtifact env,
  ) async {
    final f = await _writeAtomicJson(
      dataRoot,
      env.projectId,
      'environments/${safeId(env.environmentId)}.json',
      env.toJson(),
    );
    return f?.path;
  }

  static Future<LokaraStoryArtifact?> loadStory(
    String dataRoot,
    String projectId,
  ) async {
    if (dataRoot.isEmpty || projectId.contains('..')) return null;
    final pid = safeId(projectId);
    final file = File('$dataRoot/projects/$pid/story/story.json');
    if (!file.existsSync()) return null;
    try {
      final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final rawBeats = (j['beats'] as List<dynamic>?) ?? const [];
      return LokaraStoryArtifact(
        storyId: (j['storyId'] as String?) ?? pid,
        projectId: (j['projectId'] as String?) ?? pid,
        title: (j['title'] as String?) ?? 'Story',
        premise: (j['premise'] as String?) ?? '',
        genre: (j['genre'] as String?) ?? 'Adventure',
        mood: (j['mood'] as String?) ?? 'Warm',
        languageCode: (j['languageCode'] as String?) ?? 'en',
        targetLength: (j['targetLength'] as String?) ?? '3 min',
        logline: (j['logline'] as String?) ?? '',
        beats: rawBeats
            .whereType<Map<String, dynamic>>()
            .map(LokaraStoryBeat.fromJson)
            .toList(),
        engineUsed: (j['engineUsed'] as String?) ?? 'Rule-Based Planner (Rust)',
        updatedAtUtc: (j['updatedAtUtc'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> listArtifactJson(
    String dataRoot,
    String projectId,
    String subdir,
  ) async {
    if (dataRoot.isEmpty || projectId.contains('..') || subdir.contains('..')) {
      return const [];
    }
    final pid = safeId(projectId);
    final d = Directory('$dataRoot/projects/$pid/$subdir');
    if (!d.existsSync()) return const [];
    final out = <Map<String, dynamic>>[];
    for (final f in d.listSync().whereType<File>()) {
      if (!f.path.endsWith('.json')) continue;
      try {
        final decoded = jsonDecode(await f.readAsString());
        if (decoded is Map<String, dynamic>) out.add(decoded);
      } catch (_) {}
    }
    return out;
  }

  static Future<
    ({int stories, int scenes, int worlds, int characters, int environments})
  >
  countWorkspaceArtifacts(String dataRoot, String projectId) async {
    if (dataRoot.isEmpty) {
      return (stories: 0, scenes: 0, worlds: 0, characters: 0, environments: 0);
    }
    final pid = safeId(projectId);
    int countJson(String sub) {
      final d = Directory('$dataRoot/projects/$pid/$sub');
      if (!d.existsSync()) return 0;
      return d
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .length;
    }

    return (
      stories: countJson('story'),
      scenes: countJson('scenes'),
      worlds: countJson('worlds'),
      characters: countJson('characters'),
      environments: countJson('environments'),
    );
  }
}
