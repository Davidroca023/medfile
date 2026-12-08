import 'identity_check.dart';

/// Tipo de tarea en la bandeja del portal (Fase 5.2).
enum AdminTaskKind {
  identity('Identidad'),
  organization('Entidad'),
  software('Software');

  const AdminTaskKind(this.label);
  final String label;
}

/// Una tarea pendiente del administrador. Solo lleva lo necesario para decidir; los datos de la
/// solicitud se ven al abrirla.
class AdminTask {
  const AdminTask({
    required this.kind,
    required this.id,
    required this.title,
    required this.detail,
    this.since,
    this.identity,
    this.organization,
    this.software,
  });

  final AdminTaskKind kind;
  final String id;
  final String title;
  final String detail;

  /// Desde cuándo espera (solo las verificaciones de identidad guardan la fecha).
  final DateTime? since;
  final PendingIdentityCheck? identity;
  final Organization? organization;
  final ApiClientInfo? software;
}

/// Junta lo pendiente: identidades (las más antiguas primero), entidades y software por nombre.
List<AdminTask> buildAdminInbox({
  List<PendingIdentityCheck> identities = const [],
  List<Organization> organizations = const [],
  List<ApiClientInfo> software = const [],
  Set<AdminTaskKind>? only,
}) {
  final checks = [...identities]
    ..sort((a, b) => (a.submittedAt ?? DateTime(9999)).compareTo(b.submittedAt ?? DateTime(9999)));
  final tasks = [
    for (final c in checks)
      AdminTask(
        kind: AdminTaskKind.identity,
        id: c.uid,
        title: c.fullName.isEmpty ? 'Solicitud sin nombre' : c.fullName,
        detail: 'Documento ${c.idType} · compara documento y selfie',
        since: c.submittedAt,
        identity: c,
      ),
    for (final o in organizations.where((o) => o.status == 'pending'))
      AdminTask(
        kind: AdminTaskKind.organization,
        id: o.id,
        title: o.name,
        detail: 'NIT ${o.nit} · confírmalo en el RUES',
        organization: o,
      ),
    for (final c in software.where((c) => c.status == 'pending'))
      AdminTask(
        kind: AdminTaskKind.software,
        id: c.id,
        title: c.name,
        detail: c.nit == null || c.nit!.isEmpty ? 'Sin NIT registrado' : 'NIT ${c.nit}',
        software: c,
      ),
  ];
  return only == null || only.isEmpty ? tasks : tasks.where((t) => only.contains(t.kind)).toList();
}

/// "hoy", "hace 1 día", "hace 5 días".
String waitingLabel(DateTime since, DateTime now) {
  final days = now.difference(since).inDays;
  return switch (days) {
    <= 0 => 'llegó hoy',
    1 => 'espera hace 1 día',
    _ => 'espera hace $days días',
  };
}

/// Una acción registrada del administrador (Fase 5.3). Solo identificadores y resultado.
class AdminActionEntry {
  const AdminActionEntry({
    required this.id,
    required this.actorUid,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.at,
    this.result,
  });

  final String id;
  final String actorUid;
  final String action;
  final String targetType;
  final String targetId;
  final String? result;
  final DateTime at;

  String get actionLabel => switch (action) {
    'identity.approve' => 'Aprobó una identidad',
    'identity.reject' => 'Rechazó una identidad',
    'organization.upsert' => result == 'created' ? 'Registró una entidad' : 'Editó una entidad',
    'organization.status' => 'Cambió el estado de una entidad',
    'apiClient.status' => 'Cambió el estado de un software',
    _ => action,
  };
}
