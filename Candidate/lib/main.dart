import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/categories_repository.dart';
import 'data/repositories/exams_repository.dart';
import 'data/repositories/notifications_repository.dart';
import 'features/auth/cubit/auth_cubit.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  final authRepository = AuthRepository();
  final categoriesRepository = CategoriesRepository();
  final examsRepository = ExamsRepository();
  final notificationsRepository = NotificationsRepository();

  final authCubit = AuthCubit(authRepository: authRepository)
    ..checkAuthStatus();

  final router = AppRouter.create(authCubit);

  runApp(CandidateApp(
    authRepository: authRepository,
    categoriesRepository: categoriesRepository,
    examsRepository: examsRepository,
    notificationsRepository: notificationsRepository,
    authCubit: authCubit,
    router: router,
  ));
}

class CandidateApp extends StatelessWidget {
  final AuthRepository authRepository;
  final CategoriesRepository categoriesRepository;
  final ExamsRepository examsRepository;
  final NotificationsRepository notificationsRepository;
  final AuthCubit authCubit;
  final GoRouter router;

  const CandidateApp({
    super.key,
    required this.authRepository,
    required this.categoriesRepository,
    required this.examsRepository,
    required this.notificationsRepository,
    required this.authCubit,
    required this.router,
  });

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: authRepository),
        RepositoryProvider.value(value: categoriesRepository),
        RepositoryProvider.value(value: examsRepository),
        RepositoryProvider.value(value: notificationsRepository),
      ],
      child: BlocProvider.value(
        value: authCubit,
        child: MaterialApp.router(
          title: 'Candidate',
          theme: AppTheme.lightTheme,
          routerConfig: router,
          debugShowCheckedModeBanner: false,
        ),
      ),
    );
  }
}
