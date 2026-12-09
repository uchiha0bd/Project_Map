import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/user_model.dart';
import '../../viewmodels/chat_viewmodel.dart';

/// Starts the chat listeners while a user is signed in and stops them on sign out.
class ChatSessionScope extends StatefulWidget {
  final UserModel user;
  final Widget child;

  const ChatSessionScope({super.key, required this.user, required this.child});

  @override
  State<ChatSessionScope> createState() => _ChatSessionScopeState();
}

class _ChatSessionScopeState extends State<ChatSessionScope> {
  late final ChatViewModel _chat;

  @override
  void initState() {
    super.initState();
    _chat = context.read<ChatViewModel>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _chat.start(widget.user);
    });
  }

  @override
  void didUpdateWidget(covariant ChatSessionScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid || oldWidget.user.role != widget.user.role) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _chat.start(widget.user);
      });
    }
  }

  @override
  void dispose() {
    _chat.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
