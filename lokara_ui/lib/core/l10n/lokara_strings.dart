/// Centralized localization strings foundation supporting English (`en`) and
/// Spanish (`es`) with graceful slot-safe navigation labels.
class LokaraStrings {
  const LokaraStrings(this.localeCode);
  final String localeCode;

  bool get _isEs => localeCode == 'es';

  String get projectsTab => _isEs ? 'Proyectos' : 'Projects';
  String get createTab => _isEs ? 'Crear' : 'Create';
  String get worldTab => _isEs ? 'Mundo 3D' : 'World 3D';
  String get logicTab => _isEs ? 'Lógica' : 'Logic';
  String get produceTab => _isEs ? 'Producir' : 'Produce';
  String get settingsTab => _isEs ? 'Ajustes' : 'Settings';

  String get planApproved =>
      _isEs ? 'Plan aprobado por el usuario' : 'Plan Approved by User';
  String get approvePlan =>
      _isEs ? 'Aprobar y Construir Plan' : 'Approve & Build Plan';
}
