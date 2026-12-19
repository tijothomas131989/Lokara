import 'package:flutter/widgets.dart';

/// Centralized localization strings foundation supporting English (`en`) and
/// Spanish (`es`) with graceful slot-safe navigation labels (Phase 1.2.12).
class LokaraStrings {
  const LokaraStrings(this.localeCode);
  final String localeCode;

  static LokaraStrings of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    return LokaraStrings(locale?.languageCode ?? 'en');
  }

  bool get _isEs => localeCode == 'es';

  String get homeTab => _isEs ? 'Inicio' : 'Home';
  String get projectsTab => _isEs ? 'Proyectos' : 'Projects';
  String get createTab => _isEs ? 'Crear' : 'Create';
  String get studioTab => _isEs ? 'Estudio' : 'Studio';
  String get libraryTab => _isEs ? 'Biblioteca' : 'Library';
  String get worldTab => _isEs ? 'Mundo 3D' : 'World 3D';
  String get logicTab => _isEs ? 'Lógica' : 'Logic';
  String get produceTab => _isEs ? 'Producir' : 'Produce';
  String get settingsTab => _isEs ? 'Ajustes' : 'Settings';

  String get openWorldLabel => _isEs ? 'Abrir Mundo 3D' : 'Open 3D World';
  String get newStoryWorldLabel => _isEs ? 'Nuevo Mundo' : 'New Story World';
  String get persistentProjectsTitle =>
      _isEs ? 'Proyectos de Estudio' : 'Persistent Studio Projects';
  String get persistentProjectsSubtitle => _isEs
      ? 'Mundos offline con semillas deterministas y copias de seguridad'
      : 'Offline-first versioned worlds with deterministic seeds and recovery snapshots';

  String get planApproved =>
      _isEs ? 'Plan aprobado por el usuario' : 'Plan Approved by User';
  String get approvePlan =>
      _isEs ? 'Aprobar y Construir Plan' : 'Approve & Build Plan';

  String get languageLabel => _isEs ? 'Idioma' : 'Language';
  String get englishLabel => 'English';
  String get spanishLabel => 'Español';

  String get runtimeErrorTitle =>
      _isEs ? 'Error del Núcleo Nativo' : 'Native Runtime Error';
  String get cancelLabel => _isEs ? 'Cancelar' : 'Cancel';
  String get retryLabel => _isEs ? 'Reintentar' : 'Retry';

  String get renameLabel => _isEs ? 'Renombrar' : 'Rename';
  String get duplicateLabel => _isEs ? 'Duplicar' : 'Duplicate';
  String get archiveLabel => _isEs ? 'Archivar' : 'Archive';
  String get unarchiveLabel => _isEs ? 'Desarchivar' : 'Unarchive';
  String get deleteLabel => _isEs ? 'Eliminar' : 'Delete';
  String get recoverLabel => _isEs ? 'Recuperar Proyecto' : 'Recover Project';
  String get showArchivedLabel =>
      _isEs ? 'Mostrar archivados' : 'Show Archived';
}
