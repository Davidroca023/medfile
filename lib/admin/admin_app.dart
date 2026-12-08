import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_info.dart';
import '../core/design/design.dart';
import '../features/auth/domain/auth_user.dart';
import '../features/auth/presentation/auth_providers.dart';
import '../features/identity/domain/admin_inbox.dart';
import '../features/identity/domain/identity_check.dart';
import '../features/identity/presentation/admin_page.dart';
import '../features/identity/presentation/identity_providers.dart';

const _locale = Locale('es', 'CO');

MaterialApp _shell({required Widget home}) => MaterialApp(
  title: 'MedFile · Administración',
  debugShowCheckedModeBanner: false,
  theme: AppTheme.light,
  darkTheme: AppTheme.dark,
  locale: _locale,
  supportedLocales: const [_locale, Locale('es')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: home,
);

/// Portal de administración (Fase 5, "Bandeja de tareas"). Entra solo quien tiene `admins/{uid}`;
/// las reglas y las funciones lo exigen de nuevo en cada lectura y acción.
class AdminApp extends ConsumerWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => _shell(home: const AdminGate());
}

/// Falta registrar la app web en Firebase: se explica cómo, sin intentar conectarse.
class AdminSetupMissingApp extends StatelessWidget {
  const AdminSetupMissingApp({super.key});

  @override
  Widget build(BuildContext context) => _shell(
    home: const Scaffold(
      body: EmptyState(
        icon: Symbols.settings_alert,
        title: 'Falta configurar el portal en Firebase',
        message:
            'Registra la app web del proyecto con "flutterfire configure" (plataformas android y web) '
            'y vuelve a abrir el portal.',
      ),
    ),
  );
}

/// Decide qué ver: ingreso, aviso de "solo administradores" o el portal.
class AdminGate extends ConsumerWidget {
  const AdminGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authStateProvider);
    return auth.when(
      loading: () => const Scaffold(body: LoadingState()),
      error: (_, _) => Scaffold(
        body: ErrorState(
          message: 'No se pudo comprobar la sesión.',
          onRetry: () => ref.invalidate(authStateProvider),
        ),
      ),
      data: (user) {
        if (user == null) return const AdminSignInPage();
        final isAdmin = ref.watch(isAdminProvider);
        return isAdmin.when(
          loading: () => const Scaffold(body: LoadingState()),
          error: (_, _) => _NotAdminPage(user: user),
          data: (ok) => ok ? AdminShell(user: user) : _NotAdminPage(user: user),
        );
      },
    );
  }
}

class AdminSignInPage extends ConsumerStatefulWidget {
  const AdminSignInPage({super.key});

  @override
  ConsumerState<AdminSignInPage> createState() => _AdminSignInPageState();
}

class _AdminSignInPageState extends ConsumerState<AdminSignInPage> {
  bool _busy = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } catch (_) {
      _error = 'No se pudo iniciar sesión. Inténtalo de nuevo.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Symbols.admin_panel_settings, size: 56, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: AppSpacing.lg),
                Semantics(
                  header: true,
                  child: Text(
                    'Administración de MedFile',
                    style: text.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Solo para cuentas de administrador. Aquí no se ven historias clínicas.',
                  style: text.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),
                AppButton(
                  label: 'Iniciar sesión con Google',
                  icon: Symbols.login,
                  busy: _busy,
                  expand: true,
                  onPressed: _busy ? null : _signIn,
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  InlineError(_error!, textAlign: TextAlign.center),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NotAdminPage extends ConsumerWidget {
  const _NotAdminPage({required this.user});
  final AuthUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: EmptyState(
      icon: Symbols.lock,
      title: 'Esta cuenta no es de administrador',
      message: '${user.email ?? 'Tu cuenta'} no tiene acceso al portal.',
      actionLabel: 'Cerrar sesión',
      onAction: () => ref.read(authRepositoryProvider).signOut(),
    ),
  );
}

/// Secciones del portal.
enum AdminSection {
  inbox('Bandeja', Symbols.inbox),
  organizations('Entidades', Symbols.apartment),
  software('Software', Symbols.computer),
  log('Registro', Symbols.history),
  ai('IA y costos', Symbols.monitoring);

  const AdminSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key, required this.user});
  final AuthUser user;

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  AdminSection _section = AdminSection.inbox;

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(adminInboxProvider).length;
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final info = ref.watch(appInfoProvider);
    final body = switch (_section) {
      AdminSection.inbox => const AdminInboxView(),
      AdminSection.organizations => const AdminOrganizationsList(),
      AdminSection.software => const AdminSoftwareList(),
      AdminSection.log => AdminLogView(myUid: widget.user.uid),
      AdminSection.ai => const EmptyState(
        icon: Symbols.monitoring,
        title: 'IA y costos',
        message: 'Aquí se verá el uso y el costo de la IA por día cuando se active (Fase 6).',
      ),
    };
    Widget icon(AdminSection s) => s == AdminSection.inbox && pending > 0
        ? Badge(label: Text('$pending'), child: Icon(s.icon))
        : Icon(s.icon);

    final appBar = AppBar(
      title: Text('Administración · ${_section.label}'),
      actions: [
        if (info.firebaseProjectId.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Center(
              child: StatusChip(label: info.firebaseProjectId, kind: StatusKind.info),
            ),
          ),
        IconButton(
          tooltip: 'Cerrar sesión (${widget.user.email ?? ''})',
          icon: const Icon(Symbols.logout),
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
        ),
        const SizedBox(width: AppSpacing.sm),
      ],
    );

    if (!wide) {
      return Scaffold(
        appBar: appBar,
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _section.index,
          onDestinationSelected: (i) => setState(() => _section = AdminSection.values[i]),
          destinations: [
            for (final s in AdminSection.values) NavigationDestination(icon: icon(s), label: s.label),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: appBar,
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _section.index,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (i) => setState(() => _section = AdminSection.values[i]),
            destinations: [
              for (final s in AdminSection.values)
                NavigationRailDestination(icon: icon(s), label: Text(s.label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: body),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lo pendiente de todos los tipos, en una sola lista (Fase 5.2).
final adminInboxProvider = Provider.autoDispose<List<AdminTask>>(
  (ref) => buildAdminInbox(
    identities: ref.watch(pendingChecksProvider).value ?? const <PendingIdentityCheck>[],
    organizations: ref.watch(organizationsProvider).value ?? const <Organization>[],
    software: ref.watch(apiClientsProvider).value ?? const <ApiClientInfo>[],
  ),
);

class AdminInboxView extends ConsumerStatefulWidget {
  const AdminInboxView({super.key});

  @override
  ConsumerState<AdminInboxView> createState() => _AdminInboxViewState();
}

class _AdminInboxViewState extends ConsumerState<AdminInboxView> {
  AdminTaskKind? _only;

  Future<void> _open(AdminTask t) async {
    switch (t.kind) {
      case AdminTaskKind.identity:
        await Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => IdentityReviewPage(check: t.identity!)));
      case AdminTaskKind.organization:
        await showOrganizationStatusSheet(context, ref, t.organization!);
      case AdminTaskKind.software:
        await showApiClientStatusSheet(context, ref, t.software!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources = [
      ref.watch(pendingChecksProvider),
      ref.watch(organizationsProvider),
      ref.watch(apiClientsProvider),
    ];
    final loading = sources.any((s) => s.isLoading && !s.hasValue);
    final failed = sources.any((s) => s.hasError);
    final all = ref.watch(adminInboxProvider);
    final tasks = _only == null ? all : all.where((t) => t.kind == _only).toList();
    final now = DateTime.now();

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            ChoiceChip(
              label: Text('Todas (${all.length})'),
              selected: _only == null,
              onSelected: (_) => setState(() => _only = null),
            ),
            for (final k in AdminTaskKind.values)
              ChoiceChip(
                label: Text('${k.label} (${all.where((t) => t.kind == k).length})'),
                selected: _only == k,
                onSelected: (s) => setState(() => _only = s ? k : null),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (failed) const InlineError('No se pudo cargar una parte de la bandeja. Revisa la conexión.'),
        if (loading && all.isEmpty)
          const SizedBox(height: 240, child: LoadingState())
        else if (tasks.isEmpty)
          const EmptyState(icon: Symbols.task_alt, title: 'Todo al día', message: 'No hay tareas pendientes.')
        else
          for (final t in tasks)
            Card(
              child: ListTile(
                leading: Icon(switch (t.kind) {
                  AdminTaskKind.identity => Symbols.person_search,
                  AdminTaskKind.organization => Symbols.apartment,
                  AdminTaskKind.software => Symbols.computer,
                }),
                title: Text(t.title),
                subtitle: Text(
                  [t.kind.label, t.detail, if (t.since != null) waitingLabel(t.since!, now)].join(' · '),
                ),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => _open(t),
              ),
            ),
      ],
    );
  }
}

/// Registro de acciones (Fase 5.3): quién hizo qué y cuándo, sin datos clínicos.
class AdminLogView extends ConsumerWidget {
  const AdminLogView({super.key, required this.myUid});
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = ref.watch(adminActionsProvider);
    String two(int n) => n.toString().padLeft(2, '0');
    return AsyncView<List<AdminActionEntry>>(
      value: log,
      errorMessage: 'No se pudo cargar el registro.',
      onRetry: () => ref.invalidate(adminActionsProvider),
      isEmpty: (l) => l.isEmpty,
      empty: () => const EmptyState(icon: Symbols.history, title: 'Aún no hay acciones registradas'),
      data: (list) => ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          for (final a in list)
            RecordTile(
              icon: Symbols.history,
              title: a.actionLabel,
              subtitleParts: [
                a.actorUid == myUid ? 'Tú' : 'Otro administrador',
                '${a.at.day}/${a.at.month}/${a.at.year} ${two(a.at.hour)}:${two(a.at.minute)}',
                '${a.targetType} ${a.targetId}',
                ?a.result,
              ],
            ),
        ],
      ),
    );
  }
}
