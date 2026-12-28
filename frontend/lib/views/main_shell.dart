import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_model.dart';
import '../utils/layout.dart';
import '../viewmodels/chat_viewmodel.dart';
import 'chat_list_view.dart';
import 'chat_thread_view.dart';
import 'chief_dashboard_view.dart';
import 'history_view.dart';
import 'invigilator_dashboard_view.dart';
import 'summary_view.dart';

/// Bottom-tab shell:
/// Chief: Track | History | Summary | Chat
/// Invigilator: Track | History | Chat
class MainShell extends StatefulWidget {
  final UserModel user;

  const MainShell({super.key, required this.user});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  // Internal IndexedStack position for Chat.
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
      return ChatListView(
        onOpenThread: (id) => setState(() => _openChatId = id),
      );
    }

    return ChatThreadView(
      key: ValueKey(openId),
      chatId: openId,
      onBack: () => setState(() => _openChatId = null),
    );
  }

  // Convert internal IndexedStack position into visible tab index.
  int get _selectedNavigationIndex {
    if (!_isChief && _index == _chatTab) {
      return 2;
    }

    return _index;
  }

  // Convert visible navigation index into internal page position.
  void _onDestinationSelected(int visibleIndex) {
    setState(() {
      if (!_isChief && visibleIndex == 2) {
        _index = _chatTab;
      } else {
        _index = visibleIndex;
      }
    });
  }

  // Handle horizontal swipes between visible navigation tabs.
  void _handleHorizontalSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;

    // Ignore slow gestures to prevent accidental tab changes.
    if (velocity.abs() < 300) return;

    final currentIndex = _selectedNavigationIndex;
    final lastIndex = _isChief ? 3 : 2;

    // Swipe left moves forward; swipe right moves backward.
    final nextIndex = (velocity < 0 ? currentIndex + 1 : currentIndex - 1)
        .clamp(0, lastIndex)
        .toInt();

    if (nextIndex != currentIndex) {
      _onDestinationSelected(nextIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.select<ChatViewModel, int>(
      (chat) => chat.unreadCount,
    );

    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    final useRail = isShortScreen(context);

    Widget chatIcon(IconData icon) {
      return Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child: Icon(icon),
      );
    }

    return PopScope(
      // Back closes an open chat, then returns to Track.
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
        body: Row(
          children: [
            // Short screens get a side rail so pages keep their full height.
            if (useRail && !keyboardOpen) ...[
              NavigationRail(
                selectedIndex: _selectedNavigationIndex,
                onDestinationSelected: _onDestinationSelected,
                labelType: NavigationRailLabelType.all,
                backgroundColor: Colors.white,
                indicatorColor: const Color(0xFFE5E7EB),
                destinations: [
                  const NavigationRailDestination(
                    icon: Icon(Icons.timer_outlined),
                    selectedIcon: Icon(Icons.timer),
                    label: Text('Track'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(Icons.history),
                    label: Text('History'),
                  ),
                  if (_isChief)
                    const NavigationRailDestination(
                      icon: Icon(Icons.bar_chart_outlined),
                      selectedIcon: Icon(Icons.bar_chart),
                      label: Text('Summary'),
                    ),
                  NavigationRailDestination(
                    icon: chatIcon(Icons.chat_bubble_outline),
                    selectedIcon: chatIcon(Icons.chat_bubble),
                    label: const Text('Chat'),
                  ),
                ],
              ),
              const VerticalDivider(width: 1),
            ],

            // The key keeps page state when the rail appears or disappears.
            Expanded(
              key: const ValueKey('shell-body'),
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: useRail && !keyboardOpen,
                child: GestureDetector(
                  onHorizontalDragEnd: _handleHorizontalSwipe,
                  child: IndexedStack(
                    index: _index,
                    children: [
                      _isChief
                          ? const ChiefDashboardView()
                          : const InvigilatorDashboardView(),

                      HistoryView(user: widget.user),

                      // Summary is only available to Chief Supervisors.
                      _isChief
                          ? SummaryView(user: widget.user)
                          : const SizedBox.shrink(),

                      // Only built while visible, so opening a conversation marks it read.
                      _index == _chatTab
                          ? _chatPage()
                          : const SizedBox.shrink(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),

        // Hide the navigation bar while the keyboard is open or the rail is visible.
        bottomNavigationBar: keyboardOpen || useRail
            ? null
            : NavigationBar(
                selectedIndex: _selectedNavigationIndex,
                onDestinationSelected: _onDestinationSelected,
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
                  if (_isChief)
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
