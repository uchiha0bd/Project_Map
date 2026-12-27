import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../utils/layout.dart';

import '../models/user_model.dart';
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

  // Convert the internal IndexedStack position into the visible tab index.
  int get _selectedNavigationIndex {
    if (!_isChief && _index == _chatTab) {
      return 2;
    }

    return _index;
  }

  // Convert a visible navigation index into its internal page position.
  void _onDestinationSelected(int visibleIndex) {
    setState(() {
      if (!_isChief && visibleIndex == 2) {
        _index = _chatTab;
      } else {
        _index = visibleIndex;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.select<ChatViewModel, int>(
      (chat) => chat.unreadCount,
    );

    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    Widget chatIcon(IconData icon) {
      return Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child: Icon(icon),
      );
    }

    // In landscape, navigation moves to the side to give its height back.
    final short = isShortScreen(context);

    final destinations = <(Widget, Widget, String)>[
      (const Icon(Icons.timer_outlined), const Icon(Icons.timer), 'Track'),
      (const Icon(Icons.history), const Icon(Icons.history), 'History'),
      if (_isChief)
        (
          const Icon(Icons.bar_chart_outlined),
          const Icon(Icons.bar_chart),
          'Summary',
        ),
      (
        chatIcon(Icons.chat_bubble_outline),
        chatIcon(Icons.chat_bubble),
        'Chat',
      ),
    ];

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
            if (short && !keyboardOpen) ...[
              SafeArea(
                right: false,
                child: LayoutBuilder(
                  // Scrolls if the screen is too short for every item.
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: NavigationRail(
                          selectedIndex: _selectedNavigationIndex,
                          onDestinationSelected: _onDestinationSelected,
                          labelType: NavigationRailLabelType.all,
                          backgroundColor: Colors.white,
                          indicatorColor: const Color(0xFFE5E7EB),
                          destinations: [
                            for (final (icon, selected, label) in destinations)
                              NavigationRailDestination(
                                icon: icon,
                                selectedIcon: selected,
                                label: Text(label),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
            ],
            // The key keeps page state alive when the device is rotated.
            Expanded(
              key: const ValueKey('pages'),
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: short && !keyboardOpen,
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
                    _index == _chatTab ? _chatPage() : const SizedBox.shrink(),
                  ],
                ),
              ),
            ),
          ],
        ),

        // Hide the navigation bar while the keyboard is open.
        bottomNavigationBar: short || keyboardOpen
            ? null
            : NavigationBar(
                selectedIndex: _selectedNavigationIndex,
                onDestinationSelected: _onDestinationSelected,
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                indicatorColor: const Color(0xFFE5E7EB),
                height: 64,
                destinations: [
                  for (final (icon, selected, label) in destinations)
                    NavigationDestination(
                      icon: icon,
                      selectedIcon: selected,
                      label: label,
                    ),
                ],
              ),
      ),
    );
  }
}
