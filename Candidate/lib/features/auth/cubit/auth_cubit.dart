import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/user_model.dart';
import '../../../data/repositories/auth_repository.dart';

part 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  final AuthRepository authRepository;
  StreamSubscription<UserModel?>? _userSubscription;

  AuthCubit({required this.authRepository}) : super(const AuthState());

  Future<void> checkAuthStatus() async {
    final current = authRepository.currentUser;
    if (current != null) {
      emit(state.copyWith(
        status: AuthStatus.authenticated,
        user: current,
      ));
    } else {
      emit(state.copyWith(status: AuthStatus.unauthenticated));
    }

    await _userSubscription?.cancel();
    _userSubscription = authRepository.user.listen(
      (user) {
        if (isClosed) return;
        if (user != null) {
          emit(state.copyWith(
            status: AuthStatus.authenticated,
            user: user,
            formStatus: AuthFormStatus.initial,
            errorMessage: null,
          ));
        } else {
          emit(const AuthState(
            status: AuthStatus.unauthenticated,
          ));
        }
      },
      onError: (_, _) {
        if (isClosed) return;
        emit(state.copyWith(
          status: AuthStatus.unauthenticated,
          user: null,
        ));
      },
    );
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    emit(state.copyWith(
      formStatus: AuthFormStatus.submitting,
      errorMessage: null,
    ));

    try {
      final user = await authRepository.logIn(
        email: email,
        password: password,
      );
      if (isClosed) return;
      emit(state.copyWith(
        status: AuthStatus.authenticated,
        user: user,
        formStatus: AuthFormStatus.success,
      ));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        formStatus: AuthFormStatus.failure,
        errorMessage: _formatAuthError(e),
      ));
    }
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    emit(state.copyWith(
      formStatus: AuthFormStatus.submitting,
      errorMessage: null,
    ));

    try {
      final user = await authRepository.register(
        name: name,
        email: email,
        password: password,
      );
      if (isClosed) return;
      emit(state.copyWith(
        status: AuthStatus.authenticated,
        user: user,
        formStatus: AuthFormStatus.success,
      ));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        formStatus: AuthFormStatus.failure,
        errorMessage: _formatAuthError(e),
      ));
    }
  }

  Future<void> logout() async {
    try {
      await authRepository.logOut();
      if (isClosed) return;
      emit(const AuthState(status: AuthStatus.unauthenticated));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        formStatus: AuthFormStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  String _formatAuthError(dynamic error) {
    final msg = error.toString();
    if (msg.contains('user-not-found')) return 'No account found with this email.';
    if (msg.contains('wrong-password') || msg.contains('invalid-credential')) {
      return 'Invalid email or password.';
    }
    if (msg.contains('email-already-in-use')) {
      return 'An account already exists for this email.';
    }
    if (msg.contains('weak-password')) {
      return 'Password should be at least 6 characters.';
    }
    if (msg.contains('invalid-email')) {
      return 'Please enter a valid email address.';
    }
    return msg.replaceFirst(RegExp(r'^Exception: '), '');
  }

  @override
  Future<void> close() async {
    await _userSubscription?.cancel();
    return super.close();
  }
}
