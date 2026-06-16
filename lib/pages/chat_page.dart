import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../services/auth_service.dart';
import '../core/providers.dart';

class ChatPage extends ConsumerStatefulWidget {
  final String projectId;
  final String? projectTitle;

  const ChatPage({Key? key, required this.projectId, this.projectTitle})
    : super(key: key);

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final TextEditingController _ctl = TextEditingController();
  final AuthService _auth = AuthService();
  final DateFormat _df = DateFormat('MMM d, hh:mm a');

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctl.text.trim();
    if (text.isEmpty) return;
    final uid = _auth.getCurrentUserId() ?? '';
    final role = await _auth.getRole() ?? '';
    try {
      await ref
          .read(apiServiceProvider)
          .sendMessage(
            projectId: widget.projectId,
            senderId: uid,
            senderRole: role,
            message: text,
          );
      _ctl.clear();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Send failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiServiceProvider);
    final uid = _auth.getCurrentUserId();

    return Scaffold(
      appBar: AppBar(title: Text(widget.projectTitle ?? 'Project Chat')),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: api.streamProjectMessages(widget.projectId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }
                final msgs = snapshot.data ?? [];
                if (msgs.isEmpty)
                  return const Center(child: Text('No messages yet'));
                return ListView.builder(
                  padding: const EdgeInsets.all(12.0),
                  itemCount: msgs.length,
                  itemBuilder: (context, i) {
                    final m = msgs[i];
                    final sender =
                        (m['senderDisplay'] != null &&
                            m['senderDisplay'].toString().trim().isNotEmpty)
                        ? m['senderDisplay'].toString()
                        : (m['senderRole'] ?? m['senderId'] ?? 'User')
                              .toString();
                    final message = m['message']?.toString() ?? '';
                    final ts = m['timestamp'];
                    DateTime? dt;
                    try {
                      if (ts is int && ts > 0)
                        dt = DateTime.fromMillisecondsSinceEpoch(ts);
                    } catch (_) {
                      dt = null;
                    }
                    final isMe =
                        uid != null &&
                        uid.isNotEmpty &&
                        (m['senderId'] ?? '') == uid;
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 6.0),
                      child: Row(
                        mainAxisAlignment: isMe
                            ? MainAxisAlignment.end
                            : MainAxisAlignment.start,
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isMe
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).cardColor,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sender,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isMe
                                          ? Theme.of(
                                              context,
                                            ).colorScheme.onPrimary
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    message,
                                    style: TextStyle(
                                      color: isMe
                                          ? Theme.of(
                                              context,
                                            ).colorScheme.onPrimary
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  if (dt != null)
                                    Text(
                                      _df.format(dt),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(
                                          context,
                                        ).textTheme.bodySmall?.color,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctl,
                      decoration: const InputDecoration(
                        hintText: 'Type a message',
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(onPressed: _send, child: const Text('Send')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
