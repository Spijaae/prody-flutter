import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/tokens.dart';
import '../core/widgets/misc.dart';
import '../core/widgets/nav_pill.dart';
import '../data/providers.dart';
import '../features/blocklists/blocklist_screen.dart';
import '../features/evening/evening_screen.dart';
import '../features/focus/focus_screen.dart';
import '../features/insights/insights_screen.dart';
import '../features/me/me_screen.dart';
import '../features/onboarding/onboarding_screens.dart';
import '../features/schedules/schedule_screen.dart';
import '../features/session/session_mini_bar.dart';
import '../features/session/session_screen.dart';
import '../features/session/shield_screen.dart';
import '../features/session/summary_screen.dart';
import '../features/tasks/task_detail_screen.dart';
import '../features/tasks/tasks_screen.dart';
import '../features/today/today_screen.dart';

final rootNavKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final initial = ref.read(initialSettingsProvider);
  return GoRouter(
    navigatorKey: rootNavKey,
    initialLocation: initial.onboardingDone ? '/today' : '/welcome',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _Shell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/today', builder: (_, __) => const TodayScreen())]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/tasks',
              builder: (_, s) => TasksScreen(calendar: s.uri.queryParameters['view'] == 'calendar'),
            ),
          ]),
          StatefulShellBranch(routes: [GoRoute(path: '/focus', builder: (_, __) => const FocusScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/insights', builder: (_, __) => const InsightsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/me', builder: (_, __) => const MeScreen())]),
        ],
      ),
      GoRoute(path: '/tasks/:id', builder: (_, s) => TaskDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/session', builder: (_, s) => SessionScreen(openExit: s.uri.queryParameters['exit'] == '1')),
      GoRoute(path: '/session/summary/:id', builder: (_, s) => SummaryScreen(runId: s.pathParameters['id']!)),
      GoRoute(path: '/session/grew', builder: (_, __) => const FluxGrewScreen()),
      GoRoute(path: '/shield', builder: (_, s) => ShieldScreen(app: s.uri.queryParameters['app'], category: s.uri.queryParameters['cat'])),
      GoRoute(path: '/schedules/new', builder: (_, __) => const ScheduleScreen()),
      GoRoute(path: '/schedules/:id', builder: (_, s) => ScheduleScreen(id: s.pathParameters['id'])),
      GoRoute(path: '/blocklists/:id', builder: (_, s) => BlockListScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/evening', builder: (_, __) => const EveningScreen()),
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
      GoRoute(path: '/onboarding/:step', builder: (_, s) => OnboardingScreen(step: s.pathParameters['step']!)),
    ],
  );
});

class _Shell extends ConsumerWidget {
  const _Shell({required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Today switches to a navy sheet at night; the fade must match whatever sits under it.
    final fade = shell.currentIndex == 0 && ref.watch(planningNightProvider) ? PColors.nightSheet : PColors.bg;
    return Scaffold(
      extendBody: true,
      body: shell,
      // Figma 3541:3966: a soft fade behind the nav so scrolled content never shows
      // hard-edged under the pill and the island.
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [fade.withValues(alpha: 0), fade.withValues(alpha: 0.95), fade],
            stops: const [0, 0.45, 1],
          ),
        ),
        child: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Padding(
            padding: const EdgeInsets.only(top: 28),
            child: PhoneColumn(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SessionMiniBar(),
                  NavPill(
                    index: shell.currentIndex,
                    onSelect: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
