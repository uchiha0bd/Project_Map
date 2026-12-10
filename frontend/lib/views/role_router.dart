import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/exam_session_viewmodel.dart';
import 'login_view.dart';
import 'email_verification_view.dart';
import 'main_shell.dart';
import 'widgets/chat_session_scope.dart';

class RoleRouter extends StatelessWidget {
  const RoleRouter({super.key});

  @override
  Widget build(BuildContext context) {
    final authVM = context.watch<AuthViewModel>();
    final user = authVM.currentUser;

    if (authVM.isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF0F172A)),
        ),
      );
    }

    if (user == null) {
      context.read<ExamSessionViewModel>().stop();
      return const LoginView();
    }

    if (!authVM.isEmailVerified) {
      context.read<ExamSessionViewModel>().stop();
      return const EmailVerificationView();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;

      context.read<ExamSessionViewModel>().start(
        uid: user.uid,
        role: user.role,
      );
    });

    return ChatSessionScope(
      user: user,
      child: MainShell(user: user),
    );
  }
}
