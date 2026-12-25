import 'package:flutter/material.dart';

import '../design_system/theme/lokara_color_tokens.dart';
import '../design_system/widgets/lokara_concept_primitives.dart';
import 'lokara_pipeline_models.dart';
import 'lokara_work_session_manager.dart';

/// Shared 20-theme **Continue Working / Running in Background** card section
/// displayed on **Home**, **Projects**, **Project Detail**, and **Studio Hub**.
///
/// Renders `SizedBox.shrink()` when there are zero active or resumable sessions.
class LokaraOngoingWorkSection extends StatelessWidget {
  const LokaraOngoingWorkSection({
    super.key,
    required this.manager,
    required this.onResumeSession,
    this.filterProjectId,
    this.maxVisible = 3,
    this.heading = 'Continue Working',
  });

  final LokaraWorkSessionManager manager;
  final ValueChanged<LokaraWorkSession> onResumeSession;
  final String? filterProjectId;
  final int maxVisible;
  final String heading;

  IconData _iconForKind(LokaraPipelineKind kind) => switch (kind) {
    LokaraPipelineKind.newProject => Icons.create_new_folder_outlined,
    LokaraPipelineKind.newStory => Icons.auto_stories_outlined,
    LokaraPipelineKind.newScene => Icons.movie_creation_outlined,
    LokaraPipelineKind.generateWorld => Icons.public_rounded,
    LokaraPipelineKind.createCharacter => Icons.person_add_alt_1_outlined,
    LokaraPipelineKind.createEnvironment => Icons.terrain_outlined,
    LokaraPipelineKind.importProject => Icons.drive_folder_upload_outlined,
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final sessions = filterProjectId == null
            ? manager.activeSessions
            : manager.sessionsForProject(filterProjectId!);
        if (sessions.isEmpty) return const SizedBox.shrink();

        final c = LokaraColors.of(context);
        final visible = sessions.take(maxVisible).toList();
        final remaining = sessions.length - visible.length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LokaraSectionTitleBar(title: heading),
            const SizedBox(height: 10),
            for (final s in visible) ...[
              _OngoingWorkCard(
                session: s,
                icon: _iconForKind(s.kind),
                onResume: () => onResumeSession(s),
                onCancel: () => manager.cancelRunningTask(s.sessionId),
                onDiscard: () => manager.discardSession(s.sessionId),
              ),
              const SizedBox(height: 8),
            ],
            if (remaining > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '+ $remaining more saved draft${remaining == 1 ? '' : 's'}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: c.textSecondary),
                ),
              ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }
}

class _OngoingWorkCard extends StatelessWidget {
  const _OngoingWorkCard({
    required this.session,
    required this.icon,
    required this.onResume,
    required this.onCancel,
    required this.onDiscard,
  });

  final LokaraWorkSession session;
  final IconData icon;
  final VoidCallback onResume;
  final VoidCallback onCancel;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isRunning = session.status == LokaraWorkStatus.running;
    final isReady = session.status == LokaraWorkStatus.readyToReview;
    final isError = session.status == LokaraWorkStatus.error;

    final accent = isRunning
        ? c.accent
        : isReady
        ? c.success
        : isError
        ? c.error
        : c.info;

    final badgeLabel = isRunning
        ? 'RUNNING'
        : isReady
        ? 'READY TO REVIEW'
        : isError
        ? 'NEEDS ATTENTION'
        : 'SAVED DRAFT';

    final actionLabel = isRunning
        ? 'Open Live'
        : isReady
        ? 'Review'
        : isError
        ? 'Retry'
        : 'Resume';

    final elapsedSec = (session.elapsedMs / 1000).round();
    final metaParts = <String>[
      session.kind.title,
      if (session.activeModelId != null && session.activeModelId!.isNotEmpty)
        session.activeModelId!,
      if (session.tokPerSec > 0)
        '${session.tokPerSec.toStringAsFixed(1)} tok/s',
      if (elapsedSec > 0) '${elapsedSec}s',
    ];

    return LokaraBevelCard(
      customBorderColor: accent,
      borderRadius: 18,
      padding: const EdgeInsets.all(12),
      onTap: onResume,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.backgroundStart.withValues(alpha: 0.65),
                  border: Border.all(color: accent, width: 1.5),
                ),
                child: isRunning
                    ? Padding(
                        padding: const EdgeInsets.all(9),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: accent,
                        ),
                      )
                    : Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: accent.withValues(alpha: 0.16),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.45),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            badgeLabel,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: accent,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 9.5,
                                  letterSpacing: 0.4,
                                ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            session.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      metaParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: isRunning ? 'Stop background run' : 'Discard draft',
                icon: Icon(
                  isRunning ? Icons.stop_circle_outlined : Icons.close_rounded,
                  size: 19,
                  color: c.iconMuted,
                ),
                onPressed: isRunning ? onCancel : onDiscard,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          if (session.statusMessage.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              session.statusMessage,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: isError ? c.error : c.textSecondary),
            ),
          ],
          if (isRunning) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: session.progress > 0.05 ? session.progress : null,
                minHeight: 5,
                backgroundColor: c.chipBackground,
                color: accent,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: LokaraBevelButton(
              label: actionLabel,
              icon: isReady
                  ? Icons.fact_check_outlined
                  : Icons.play_arrow_rounded,
              minHeight: 36,
              onPressed: onResume,
            ),
          ),
        ],
      ),
    );
  }
}
