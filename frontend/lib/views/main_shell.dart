import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/user_model.dart';
import '../viewmodels/chat_viewmodel.dart';
import 'chat_list_view.dart';
import 'chat_thread_view.dart';
import 'chief_dashboard_view.dart';
import 'history_view.dart';
import 'invigilator_dashboard_view.dart';
import 'summary_view.dart';

/// Bottom-tab shell: Track | History | Summary | Chat.
/// Track is the existing dashboard for the user's role.
class MainShell extends StatefulWidget {
  final UserModel user;

  const MainShell({super.key, required this.user});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const int _chatTab = 3;

  int _index = 0;

  /// Chief only: the conversation currently open inside the Chat tab.
  String? _openChatId;

  bool get _isChief => widget.user.role == 'chief';

  Widget _chatPage() {
    if (!_isChief) {
      return ChatThreadView(chatId: widget.user.uid);
    }
    final openId = _openChatId;
    if (openId == null) {
      return ChatListView(onOpenThread: (id) => setState(() => _openChatId = id));
    }
    return ChatThreadView(
      key: ValueKey(openId),
      chatId: openId,
      onBack: () => setState(() => _openChatId = null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.select<ChatViewModel, int>((c) => c.unreadCount);
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    Widget chatIcon(IconData icon) => Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          child: Icon(icon),
        );

    return PopScope(
      // Back closes an open chat, then returns to Track, before leaving the app.
      canPop: _index == 0 && _openChatId == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          if (_index == _chatTab && _openChatId != null) {
            _openChatId = null;
          } else {
            _index = 0;
          }
        });
      },
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            _isChief ? const ChiefDashboardView() : const InvigilatorDashboardView(),
            HistoryView(user: widget.user),
            SummaryView(user: widget.user),
            // Only built while visible, so opening a conversation is what marks it read.
            _index == _chatTab ? _chatPage() : const SizedBox.shrink(),
          ],
        ),
        // Hide the bar while typing so it doesn't eat screen space above the keyboard.
        bottomNavigationBar: keyboardOpen
            ? null
            : NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: (i) => setState(() => _index = i),
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                indicatorColor: const Color(0xFFE5E7EB),
                height: 64,
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.timer_outlined),
                    selectedIcon: Icon(Icons.timer),
                    label: 'Track',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.history),
                    label: 'History',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.bar_chart_outlined),
                    selectedIcon: Icon(Icons.bar_chart),
                    label: 'Summary',
                  ),
                  NavigationDestination(
                    icon: chatIcon(Icons.chat_bubble_outline),
                    selectedIcon: chatIcon(Icons.chat_bubble),
                    label: 'Chat',
                  ),
                ],
              ),
      ),
    );
  }
}
