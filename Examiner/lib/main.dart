import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/attempts_repository.dart';
import 'data/repositories/categories_repository.dart';
import 'data/repositories/exams_repository.dart';
import 'data/repositories/notifications_repository.dart';
import 'features/notifications/cubit/notifications_cubit.dart';
import 'features/notifications/cubit/notifications_state.dart';
import 'firebase_options.dart';

final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  NotificationsRepository.registerBackgroundHandler();

  final authRepository = AuthRepository();
  try {
    await authRepository.ensureSignedInAnonymously();
  } catch (e) {
    debugPrint('Anonymous sign-in error: $e');
  }

  final categoriesRepository = CategoriesRepository();
  final examsRepository = ExamsRepository();
  final attemptsRepository = AttemptsRepository();
  final notificationsRepository = NotificationsRepository();

  runApp(ExaminerApp(
    authRepository: authRepository,
    categoriesRepository: categoriesRepository,
    examsRepository: examsRepository,
    attemptsRepository: attemptsRepository,
    notificationsRepository: notificationsRepository,
  ));
}

class ExaminerApp extends StatelessWidget {
  final AuthRepository authRepository;
  final CategoriesRepository categoriesRepository;
  final ExamsRepository examsRepository;
  final AttemptsRepository attemptsRepository;
  final NotificationsRepository notificationsRepository;

  const ExaminerApp({
    super.key,
    required this.authRepository,
    required this.categoriesRepository,
    required this.examsRepository,
    required this.attemptsRepository,
    required this.notificationsRepository,
  });

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: authRepository),
        RepositoryProvider.value(value: categoriesRepository),
        RepositoryProvider.value(value: examsRepository),
        RepositoryProvider.value(value: attemptsRepository),
        RepositoryProvider.value(value: notificationsRepository),
      ],
      child: BlocProvider(
        create: (context) => NotificationsCubit(
          notificationsRepository: notificationsRepository,
          examsRepository: examsRepository,
        )..initialize(),
        child: MaterialApp.router(
          title: 'Examiner',
          theme: AppTheme.lightTheme,
          routerConfig: AppRouter.router,
          scaffoldMessengerKey: rootScaffoldMessengerKey,
          debugShowCheckedModeBanner: false,
          builder: (context, child) {
            return _NotificationsBridge(
              child: child ?? const SizedBox.shrink(),
            );
          },
        ),
      ),
    );
  }
}

class _NotificationsBridge extends StatefulWidget {
  final Widget child;

  const _NotificationsBridge({required this.child});

  @override
  State<_NotificationsBridge> createState() => _NotificationsBridgeState();
}

class _NotificationsBridgeState extends State<_NotificationsBridge>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cubit = context.read<NotificationsCubit>();
      final target = cubit.state.pendingNavigation;
      if (target != null) {
        _navigateToTarget(cubit, target);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<NotificationsCubit>().refreshPermissionStatus();
    }
  }

  void _navigateToTarget(
    NotificationsCubit cubit,
    NotificationNavigationTarget target,
  ) {
    cubit.clearPendingNavigation();
    AppRouter.router.push(
      AppRouter.resultsLocation(
        target.examId,
        attemptId: target.attemptId,
      ),
      extra: target.examTitle,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<NotificationsCubit, NotificationsState>(
          listenWhen: (prev, curr) =>
              prev.latestNotification != curr.latestNotification &&
              curr.latestNotification != null,
          listener: (context, state) {
            final notification = state.latestNotification!;
            final cubit = context.read<NotificationsCubit>();
            rootScaffoldMessengerKey.currentState
              ?..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: InkWell(
                    onTap: () {
                      rootScaffoldMessengerKey.currentState
                          ?.hideCurrentSnackBar();
                      cubit.openNotification(notification);
                    },
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notifications_active,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                notification.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(notification.body),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  duration: const Duration(seconds: 6),
                  action: SnackBarAction(
                    label: 'View',
                    textColor: Colors.amber,
                    onPressed: () {
                      cubit.openNotification(notification);
                    },
                  ),
                ),
              );
          },
        ),
        BlocListener<NotificationsCubit, NotificationsState>(
          listenWhen: (prev, curr) =>
              prev.pendingNavigation != curr.pendingNavigation &&
              curr.pendingNavigation != null,
          listener: (context, state) {
            final target = state.pendingNavigation!;
            _navigateToTarget(context.read<NotificationsCubit>(), target);
          },
        ),
      ],
      child: widget.child,
    );
  }
}
