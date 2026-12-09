import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/chat_models.dart';
import '../utils/chat_time.dart';
import '../viewmodels/chat_viewmodel.dart';
import '../viewmodels/dashboard_viewmodel.dart';

/// Chief Supervisor: list of conversations, one per invigilator.
class ChatListView extends StatelessWidget {
  /// Called with the conversation id when a card is tapped.
  final ValueChanged<String> onOpenThread;

  const ChatListView({super.key, required this.onOpenThread});

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatViewModel>();
    final dash = context.watch<DashboardViewModel>();
    final conversations = chat.conversations;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('UTM Counter',
                style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w700, fontSize: 18)),
            Text('CHIEF SUPERVISOR / MESSAGING', style: TextStyle(color: Colors.grey, fontSize: 11)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Messages',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          const SizedBox(height: 4),
          const Text('Contact invigilators and send session alerts.',
              style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Keep examination teams informed',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                SizedBox(height: 2),
                Text('Alerts include the student, hall and trip details.',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'INVIGILATORS · ${conversations.length} CONVERSATION${conversations.length == 1 ? '' : 'S'}',
            style: const TextStyle(fontSize: 11, color: Colors.grey, letterSpacing: 0.5),
          ),
          const SizedBox(height: 8),
          if (chat.error != null && conversations.isEmpty)
            const _EmptyNote('Could not load conversations. Check your connection and permissions.')
          else if (conversations.isEmpty)
            const _EmptyNote('No invigilators have registered yet.')
          else
            for (final thread in conversations) _ConversationCard(thread: thread, dash: dash, onTap: () => onOpenThread(thread.chatId)),
        ],
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  final String text;
  const _EmptyNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
      ),
    );
  }
}

class _ConversationCard extends StatelessWidget {
  final ChatThread thread;
  final DashboardViewModel dash;
  final VoidCallback onTap;

  const _ConversationCard({required this.thread, required this.dash, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hall = ChatViewModel.hallFor(dash, thread);
    final unread = thread.unreadForChief;

    final String statusText;
    final Color statusColor;
    if (thread.hasActiveAlert) {
      statusText = 'Active alert · Action required';
      statusColor = Colors.red[800]!;
    } else if (unread > 0) {
      statusText = '$unread new message${unread == 1 ? '' : 's'}';
      statusColor = const Color(0xFF0F172A);
    } else {
      statusText = 'Open conversation';
      statusColor = Colors.grey;
    }

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: thread.hasActiveAlert ? Colors.red.shade200 : const Color(0xFFE2E8F0)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(thread.invigilatorName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        ),
                        if (thread.lastMessageAt != null)
                          Text(formatListTime(thread.lastMessageAt!),
                              style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(hall?.name ?? 'No hall assigned',
                        style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    const SizedBox(height: 6),
                    Text(
                      thread.hasMessages ? thread.lastMessage : 'No messages yet.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(statusText, style: TextStyle(fontSize: 11, color: statusColor)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: Color(0xFF0F172A)),
            ],
          ),
        ),
      ),
    );
  }
}
