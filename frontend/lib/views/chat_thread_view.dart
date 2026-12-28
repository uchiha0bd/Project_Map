import 'package:flutter/material.dart';

import '../utils/layout.dart';

import 'package:provider/provider.dart';

import '../models/chat_models.dart';
import '../models/hall_model.dart';
import '../models/trip_model.dart';
import '../utils/chat_time.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/chat_viewmodel.dart';
import '../viewmodels/dashboard_viewmodel.dart';

/// One conversation. Chiefs also get "send overdue alert" cards for the
/// invigilator's hall; invigilators just read and reply.
class ChatThreadView extends StatefulWidget {
  /// The conversation id (= the invigilator's user id).
  final String chatId;

  /// When set, the app bar shows a back arrow that calls this (used inside the Chat tab).
  final VoidCallback? onBack;

  const ChatThreadView({super.key, required this.chatId, this.onBack});

  @override
  State<ChatThreadView> createState() => _ChatThreadViewState();
}

class _ChatThreadViewState extends State<ChatThreadView> {
  static const _ink = Color(0xFF0F172A);

  final _controller = TextEditingController();
  final _scroll = ScrollController();
  late final Stream<List<ChatMessage>> _messages;
  int _lastCount = 0;

  @override
  void initState() {
    super.initState();
    _messages = context.read<ChatViewModel>().watchMessages(widget.chatId);
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _sendText(ChatThread thread) {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    context.read<ChatViewModel>().sendText(thread, text).catchError((Object _) {
      if (mounted) _showError('Message could not be sent.');
    });
    _scrollToEnd();
  }

  void _sendAlert(ChatThread thread, TripModel trip, String hallName) {
    final dash = context.read<DashboardViewModel>();
    context
        .read<ChatViewModel>()
        .sendOverdueAlert(
          thread: thread,
          trip: trip,
          hallName: hallName,
          elapsed: dash.elapsed(trip),
          limit: Duration(minutes: trip.allowedTripMinutes),
        )
        .catchError((Object _) {
          if (mounted) _showError('Alert could not be sent.');
        });
    _scrollToEnd();
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatViewModel>();
    final dash = context.watch<DashboardViewModel>();
    final me = context.watch<AuthViewModel>().currentUser;
    final thread = chat.threadFor(widget.chatId);

    if (me == null || thread == null) {
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: widget.onBack == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: widget.onBack,
                ),
        ),
        body: const Center(child: Text('Conversation not available.')),
      );
    }

    final isChief = me.role == 'chief';
    final hall = ChatViewModel.hallFor(dash, thread);
    final hallName = hall?.name ?? 'No hall assigned';

    // Opening the conversation marks it as read.
    if (thread.unreadFor(me.role) > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<ChatViewModel>().markRead(thread);
      });
    }

    final overdueTrips = (isChief && hall != null)
        ? (dash.activeTrips(hall.id).where(dash.isOverdue).toList()
            ..sort((a, b) => dash.elapsed(b).compareTo(dash.elapsed(a))))
        : <TripModel>[];

    final short = isShortScreen(context);
    final showOverdue = isChief && overdueTrips.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: short ? 48 : null,
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: _ink),
        automaticallyImplyLeading: false,
        leading: widget.onBack == null
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onBack,
              ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isChief ? thread.invigilatorName : 'Chief Supervisor',
              style: const TextStyle(
                color: _ink,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            Text(
              isChief ? 'Invigilator · $hallName' : 'Messaging · $hallName',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      ),
      body: StreamBuilder<List<ChatMessage>>(
        stream: _messages,
        builder: (context, snapshot) {
          final messages = snapshot.data ?? const <ChatMessage>[];

          if (messages.length != _lastCount) {
            _lastCount = messages.length;
            _scrollToEnd();
          }

          return Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  children: [
                    _sessionCard(dash, hall, hallName),
                    const SizedBox(height: 12),
                    if (snapshot.hasError)
                      const _CenteredNote(
                        'Could not load messages. Check your connection.',
                      )
                    else if (snapshot.connectionState ==
                            ConnectionState.waiting &&
                        messages.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: CircularProgressIndicator(color: _ink),
                        ),
                      )
                    else if (messages.isEmpty)
                      const _CenteredNote('No messages yet. Say hello.')
                    else
                      ..._buildMessageItems(messages, me.uid, thread),
                    // On short screens the alerts scroll with the messages.
                    if (short && showOverdue)
                      _overduePanel(
                        thread,
                        overdueTrips,
                        messages,
                        dash,
                        hallName,
                      ),
                  ],
                ),
              ),
              if (!short && showOverdue)
                _overduePanel(thread, overdueTrips, messages, dash, hallName),
              _composer(thread),
            ],
          );
        },
      ),
    );
  }

  // ---------- Pieces ----------

  Widget _sessionCard(
    DashboardViewModel dash,
    HallModel? hall,
    String hallName,
  ) {
    final String detail = hall == null
        ? 'No exam hall linked to this account.'
        : '${dash.activeCount(hall.id)} out · ${dash.queue(hall.id).length} queued · '
              '${dash.overdueCount(hall.id)} overdue';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hallName,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildMessageItems(
    List<ChatMessage> messages,
    String myUid,
    ChatThread thread,
  ) {
    final items = <Widget>[];
    DateTime? previousDay;
    for (final m in messages) {
      if (previousDay == null || !isSameDay(previousDay, m.createdAt)) {
        items.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: Text(
                formatDayLabel(m.createdAt),
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ),
          ),
        );
        previousDay = m.createdAt;
      }
      items.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: m.isAlert
              ? _alertBubble(m, thread)
              : m.isSOS
              ? _sosBubble(m)
              : _textBubble(m, m.senderUid == myUid),
        ),
      );
    }
    return items;
  }

  Widget _textBubble(ChatMessage m, bool mine) {
    final fg = mine ? Colors.white : Colors.black87;
    final sub = mine ? Colors.white70 : Colors.grey[600];
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8,
        ),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: mine ? _ink : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mine ? 'You' : m.senderName,
                style: TextStyle(fontSize: 11, color: sub),
              ),
              const SizedBox(height: 4),
              Text(m.text, style: TextStyle(fontSize: 15, color: fg)),
              const SizedBox(height: 4),
              Text(
                m.pending ? 'Sending…' : formatClock(m.createdAt),
                style: TextStyle(fontSize: 10, color: sub),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _alertBubble(ChatMessage m, ChatThread thread) {
    final red = Colors.red[800]!;
    final elapsed = DashboardViewModel.formatDuration(
      Duration(seconds: m.elapsedSeconds),
    );
    final limit = DashboardViewModel.formatDuration(
      Duration(seconds: m.limitSeconds),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: red, size: 18),
              const SizedBox(width: 6),
              Text(
                'OVERDUE STUDENT ALERT',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${m.matric ?? '-'} · ${m.hallName ?? ''}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          if (m.departedAt != null)
            Text(
              'Departure: ${formatClock(m.departedAt!)}',
              style: const TextStyle(fontSize: 12),
            ),
          Text(
            'Elapsed: $elapsed · Limit: $limit',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 8),
          Text(m.text, style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 8),
          Text(
            'Chief Supervisor · ${formatClock(m.createdAt)}',
            style: TextStyle(fontSize: 10, color: red),
          ),
          Text(
            m.pending ? 'Sending…' : 'Delivered to ${thread.invigilatorName}',
            style: TextStyle(fontSize: 10, color: red),
          ),
        ],
      ),
    );
  }

  Widget _sosBubble(ChatMessage m) {
    final red = Colors.red[900]!;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade300, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sos, color: red, size: 22),
              const SizedBox(width: 8),
              Text(
                'EMERGENCY SOS',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            m.text,
            style: const TextStyle(fontSize: 14, color: Colors.black87),
          ),
          const SizedBox(height: 8),
          Text(
            '${m.senderName} · ${formatClock(m.createdAt)}',
            style: TextStyle(fontSize: 11, color: red),
          ),
          Text(
            m.pending ? 'Sending…' : 'Emergency message delivered',
            style: TextStyle(fontSize: 10, color: red),
          ),
        ],
      ),
    );
  }

  /// Chief only: one banner + "send alert" card per overdue trip in this hall.
  Widget _overduePanel(
    ChatThread thread,
    List<TripModel> trips,
    List<ChatMessage> messages,
    DashboardViewModel dash,
    String hallName,
  ) {
    final red = Colors.red[800]!;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      constraints: BoxConstraints(
        maxHeight: isShortScreen(context)
            ? double.infinity
            : MediaQuery.of(context).size.height * 0.4,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: Column(
          children: [
            for (final trip in trips) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Student overdue · ${DashboardViewModel.formatDuration(dash.elapsed(trip))}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: red,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Send an alert with the trip details below.',
                      style: TextStyle(fontSize: 11, color: red),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ALERT TO ${thread.invigilatorName.toUpperCase()}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: red,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${trip.matric} · $hallName'
                      '${trip.startedAt != null ? ' · Departed ${formatClock(trip.startedAt!)}' : ''}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      ChatViewModel.overdueAlertText,
                      style: TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => _sendAlert(thread, trip, hallName),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF222222),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          messages.any((m) => m.isAlert && m.tripId == trip.id)
                              ? 'Resend alert to invigilator'
                              : 'Send alert to invigilator',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _composer(ChatThread thread) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: isShortScreen(context) ? 2 : 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Type a message...',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Send',
              icon: const Icon(Icons.send_outlined, color: _ink),
              onPressed: () => _sendText(thread),
            ),
          ],
        ),
      ),
    );
  }
}

class _CenteredNote extends StatelessWidget {
  final String text;
  const _CenteredNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Center(
        child: Text(text, style: const TextStyle(color: Colors.grey)),
      ),
    );
  }
}
