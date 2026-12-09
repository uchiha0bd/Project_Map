import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../viewmodels/auth_viewmodel.dart';
import 'login_view.dart';
import 'email_verification_view.dart';
import 'main_shell.dart';
import 'widgets/chat_session_scope.dart';

class RoleRouter extends StatelessWidget {
  const RoleRouter({super.key});

  @override
  Widget build(BuildContext context) {
    final authVM = Provider.of<AuthViewModel>(context);

    // If still checking phone disk on launch, show a loading indicator
    if (authVM.isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF0F172A)),
        ),
      );
    }

    final user = authVM.currentUser;

    // No user saved on phone? Go to Login
    if (user == null) {
      return const LoginView();
    }

    // Unverified users must verify their email before accessing dashboards.
    if (!authVM.isEmailVerified) {
      return const EmailVerificationView();
    }

    // User is saved on phone! Open their dashboard immediately
    // ChatSessionScope keeps the messaging listeners alive while signed in.
    return ChatSessionScope(
      user: user,
      child: MainShell(user: user),
    );
  }
}
