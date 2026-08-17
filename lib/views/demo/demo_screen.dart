import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/core/utils/app_date_utils.dart';
import 'package:real_time_chat/views/shared/user_avatar.dart';

// ── Mock data ─────────────────────────────────────────────────────────────────

class _MockUser {
  const _MockUser({
    required this.name,
    required this.initials,
    required this.isOnline,
    required this.lastSeen,
    this.color = AppTheme.primaryColor,
  });
  final String name;
  final String initials;
  final bool isOnline;
  final String lastSeen;
  final Color color;
}

class _MockMessage {
  const _MockMessage({
    required this.text,
    required this.isOwn,
    required this.time,
    this.isImage = false,
    this.status = '✓✓',
  });
  final String text;
  final bool isOwn;
  final String time;
  final bool isImage;
  final String status;
}

const _users = [
  _MockUser(
      name: 'Priya Sharma',
      initials: 'P',
      isOnline: true,
      lastSeen: 'Online',
      color: Color(0xFF7C4DFF)),
  _MockUser(
      name: 'Arjun Mehta',
      initials: 'A',
      isOnline: false,
      lastSeen: '2 min ago',
      color: Color(0xFF00BCD4)),
  _MockUser(
      name: 'Sneha Patel',
      initials: 'S',
      isOnline: true,
      lastSeen: 'Online',
      color: Color(0xFFE91E63)),
  _MockUser(
      name: 'Rahul Gupta',
      initials: 'R',
      isOnline: false,
      lastSeen: '1 hr ago',
      color: Color(0xFF4CAF50)),
  _MockUser(
      name: 'Kavya Nair',
      initials: 'K',
      isOnline: true,
      lastSeen: 'Online',
      color: Color(0xFFFF9800)),
];

const _lastMessages = [
  'Sure, see you at 7! 😊',
  'Did you check the PR I sent?',
  '📷 Photo',
  'That sounds great, let\'s do it!',
  'Hey, are you free this weekend?',
];

const _mockConversations = [
  [
    _MockMessage(text: 'Hey! How are you doing?', isOwn: false, time: '10:30 AM'),
    _MockMessage(text: 'I\'m great, thanks! Just finished a big project 🎉', isOwn: true, time: '10:31 AM'),
    _MockMessage(text: 'That\'s awesome! What project was it?', isOwn: false, time: '10:32 AM'),
    _MockMessage(text: 'A real-time chat app built with Flutter + Firebase! 🚀', isOwn: true, time: '10:33 AM'),
    _MockMessage(text: 'Wow, sounds amazing! Can I see it?', isOwn: false, time: '10:34 AM'),
    _MockMessage(text: 'You\'re looking at it right now! 😄', isOwn: true, time: '10:34 AM', status: '✓✓✓'),
    _MockMessage(text: 'Sure, see you at 7! 😊', isOwn: false, time: '10:35 AM'),
  ],
  [
    _MockMessage(text: 'Hey, I pushed the new feature', isOwn: false, time: '9:15 AM'),
    _MockMessage(text: 'On it, reviewing now 👀', isOwn: true, time: '9:20 AM'),
    _MockMessage(text: 'Looks good! Just one comment', isOwn: true, time: '9:45 AM'),
    _MockMessage(text: 'Did you check the PR I sent?', isOwn: false, time: '10:10 AM'),
  ],
  [
    _MockMessage(text: 'Check out this photo!', isOwn: false, time: '8:00 AM', isImage: true),
    _MockMessage(text: 'Wow beautiful!! 😍', isOwn: true, time: '8:05 AM'),
    _MockMessage(text: '📷 Photo', isOwn: true, time: '8:10 AM', isImage: true),
    _MockMessage(text: 'Love it! Where was this taken?', isOwn: false, time: '8:12 AM'),
  ],
  [
    _MockMessage(text: 'Are you coming to the meetup?', isOwn: false, time: 'Yesterday'),
    _MockMessage(text: 'Yes definitely! Registered already', isOwn: true, time: 'Yesterday'),
    _MockMessage(text: 'That sounds great, let\'s do it!', isOwn: false, time: 'Yesterday'),
  ],
  [
    _MockMessage(text: 'Hey, long time no see!', isOwn: false, time: 'Mon'),
    _MockMessage(text: 'Hey Kavya! Yeah been super busy 😅', isOwn: true, time: 'Mon'),
    _MockMessage(text: 'Hey, are you free this weekend?', isOwn: false, time: 'Mon'),
    _MockMessage(text: 'Should be! What\'s the plan?', isOwn: true, time: 'Mon'),
  ],
];

// ── Demo Home (Chat List) ──────────────────────────────────────────────────────

class DemoHomeScreen extends StatefulWidget {
  const DemoHomeScreen({super.key});

  @override
  State<DemoHomeScreen> createState() => _DemoHomeScreenState();
}

class _DemoHomeScreenState extends State<DemoHomeScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceLight,
      appBar: AppBar(
        backgroundColor: AppTheme.surfaceLight,
        title: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppTheme.secondaryColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            const Text('ChatFlow'),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.secondaryColor.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.secondaryColor.withOpacity(0.4)),
              ),
              child: const Text(
                'DEMO',
                style: TextStyle(
                  color: AppTheme.secondaryColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded, color: AppTheme.onSurfaceMutedLight),
            onPressed: () {},
          ),
          IconButton(
            icon: const Icon(Icons.more_vert_rounded, color: AppTheme.onSurfaceMutedLight),
            onPressed: () => _showFirebaseDialog(context),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _users.length,
        itemBuilder: (context, i) => _ChatTile(
          user: _users[i],
          lastMessage: _lastMessages[i],
          conversation: _mockConversations[i],
          index: i,
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showFirebaseDialog(context),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.edit_rounded),
        label: const Text('New Chat'),
      ).animate().scale(begin: const Offset(0, 0), delay: 600.ms),
    );
  }

  void _showFirebaseDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.borderLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('🔥 Connect Firebase',
            style: TextStyle(color: AppTheme.onSurfaceLight)),
        content: const Text(
          'To enable real-time messaging, add your Firebase config:\n\n'
          '1. Add google-services.json to android/app/\n'
          '2. Fill in lib/firebase_options.dart\n'
          '3. Enable Auth, Firestore & Storage\n\n'
          'Then run: flutter run',
          style: TextStyle(color: AppTheme.onSurfaceMutedLight, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it', style: TextStyle(color: AppTheme.primaryColor)),
          ),
        ],
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.user,
    required this.lastMessage,
    required this.conversation,
    required this.index,
  });
  final _MockUser user;
  final String lastMessage;
  final List<_MockMessage> conversation;
  final int index;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DemoChatScreen(user: user, messages: conversation),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            _MockAvatar(user: user),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(user.name,
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(
                        index == 0 ? '10:35 AM' : index == 1 ? '10:10 AM' : index == 2 ? '8:12 AM' : index == 3 ? 'Yesterday' : 'Mon',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          lastMessage,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: index == 0
                                    ? AppTheme.onSurfaceLight
                                    : AppTheme.onSurfaceMutedLight,
                                fontWeight: index == 0
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (index == 0)
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: AppTheme.primaryColor,
                            shape: BoxShape.circle,
                          ),
                          child: const Text('2',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    )
        .animate(delay: Duration(milliseconds: index * 80))
        .fadeIn(duration: 350.ms)
        .slideX(begin: -0.05, end: 0);
  }
}

// ── Demo Chat Detail ───────────────────────────────────────────────────────────

class DemoChatScreen extends StatefulWidget {
  const DemoChatScreen({
    super.key,
    required this.user,
    required this.messages,
  });
  final _MockUser user;
  final List<_MockMessage> messages;

  @override
  State<DemoChatScreen> createState() => _DemoChatScreenState();
}

class _DemoChatScreenState extends State<DemoChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final List<_MockMessage> _messages = [];
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _messages.addAll(widget.messages);
    _controller.addListener(() {
      setState(() => _hasText = _controller.text.trim().isNotEmpty);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _sendMessage() {
    if (_controller.text.trim().isEmpty) return;
    final text = _controller.text.trim();
    _controller.clear();
    setState(() {
      _messages.add(_MockMessage(
        text: text,
        isOwn: true,
        time: 'Now',
        status: '✓',
      ));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

    // Simulate a reply after 1.5s
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      final replies = [
        'That\'s great! 😊',
        'Interesting! Tell me more.',
        'Haha, totally agree! 😄',
        'Sure, sounds good!',
        '👍 Got it!',
      ];
      setState(() {
        _messages.add(_MockMessage(
          text: replies[_messages.length % replies.length],
          isOwn: false,
          time: 'Now',
        ));
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceLight,
      appBar: AppBar(
        backgroundColor: AppTheme.borderLight,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              size: 20, color: AppTheme.onSurfaceLight),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            _MockAvatar(user: widget.user, radius: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.user.name,
                      style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    widget.user.lastSeen,
                    style: TextStyle(
                      fontSize: 12,
                      color: widget.user.isOnline
                          ? AppTheme.successColor
                          : AppTheme.onSurfaceMutedLight,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.call_rounded, color: AppTheme.onSurfaceMutedLight),
            onPressed: () {},
          ),
          IconButton(
            icon: const Icon(Icons.videocam_rounded, color: AppTheme.onSurfaceMutedLight),
            onPressed: () {},
          ),
        ],
      ),
      body: Column(
        children: [
          // Messages
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: _messages.length,
              itemBuilder: (context, i) {
                final msg = _messages[i];
                return _DemoBubble(message: msg, index: i);
              },
            ),
          ),
          // Input bar
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
            decoration: BoxDecoration(
              color: AppTheme.borderLight,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Attach
                InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () {},
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: AppTheme.surfaceLight,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.attach_file_rounded,
                        color: AppTheme.onSurfaceMutedLight, size: 22),
                  ),
                ),
                const SizedBox(width: 8),
                // Text field
                Expanded(
                  child: TextField(
                    controller: _controller,
                    maxLines: 5,
                    minLines: 1,
                    onSubmitted: (_) => _sendMessage(),
                    style: const TextStyle(color: AppTheme.onSurfaceLight, fontSize: 15),
                    decoration: InputDecoration(
                      hintText: 'Message...',
                      hintStyle: const TextStyle(color: AppTheme.onSurfaceMutedLight),
                      filled: true,
                      fillColor: AppTheme.surfaceLight,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Send / mic
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: _hasText
                      ? GestureDetector(
                          key: const ValueKey('send'),
                          onTap: _sendMessage,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              gradient: AppTheme.primaryGradient,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.send_rounded,
                                color: Colors.white, size: 20),
                          ),
                        )
                      : Container(
                          key: const ValueKey('mic'),
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: AppTheme.surfaceLight,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.mic_rounded,
                              color: AppTheme.onSurfaceMutedLight, size: 22),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DemoBubble extends StatelessWidget {
  const _DemoBubble({required this.message, required this.index});
  final _MockMessage message;
  final int index;

  @override
  Widget build(BuildContext context) {
    final isOwn = message.isOwn;

    return Align(
      alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(
          top: 2, bottom: 2,
          left: isOwn ? 64 : 12,
          right: isOwn ? 12 : 64,
        ),
        decoration: BoxDecoration(
          color: isOwn ? AppTheme.ownBubble : AppTheme.otherBubbleLight,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isOwn ? 18 : 4),
            bottomRight: Radius.circular(isOwn ? 4 : 18),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: message.isImage
            ? _ImageBubble(isOwn: isOwn, message: message)
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Column(
                  crossAxisAlignment: isOwn
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    Text(
                      message.text,
                      style: TextStyle(
                        color: isOwn
                            ? AppTheme.ownBubbleText
                            : AppTheme.otherBubbleTextLight,
                        fontSize: 15,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          message.time,
                          style: TextStyle(
                            fontSize: 10,
                            color: isOwn ? Colors.white60 : AppTheme.onSurfaceMutedLight,
                          ),
                        ),
                        if (isOwn) ...[
                          const SizedBox(width: 4),
                          Text(
                            message.status,
                            style: TextStyle(
                              fontSize: 10,
                              color: message.status == '✓✓✓'
                                  ? AppTheme.secondaryColor
                                  : Colors.white60,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
      ),
    )
        .animate(delay: Duration(milliseconds: index * 30))
        .fadeIn(duration: 200.ms)
        .slideY(begin: 0.1, end: 0, duration: 180.ms);
  }
}

class _ImageBubble extends StatelessWidget {
  const _ImageBubble({required this.isOwn, required this.message});
  final bool isOwn;
  final _MockMessage message;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.only(
        topLeft: const Radius.circular(18),
        topRight: const Radius.circular(18),
        bottomLeft: Radius.circular(isOwn ? 18 : 4),
        bottomRight: Radius.circular(isOwn ? 4 : 18),
      ),
      child: Stack(
        children: [
          Container(
            width: 200,
            height: 180,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isOwn
                    ? [const Color(0xFF6C63FF), const Color(0xFF9C88FF)]
                    : [const Color(0xFF1E2A45), const Color(0xFF2A3A5A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.image_rounded,
                      size: 48,
                      color: Colors.white.withOpacity(0.7)),
                  const SizedBox(height: 8),
                  Text(
                    '📷 Photo',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                message.time,
                style: const TextStyle(color: Colors.white70, fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Shared avatar widget for demo ─────────────────────────────────────────────

class _MockAvatar extends StatelessWidget {
  const _MockAvatar({required this.user, this.radius = 26});
  final _MockUser user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: user.color.withOpacity(0.2),
          child: Text(
            user.initials,
            style: TextStyle(
              color: user.color,
              fontSize: radius * 0.7,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: radius * 0.5,
            height: radius * 0.5,
            decoration: BoxDecoration(
              color: user.isOnline
                  ? AppTheme.successColor
                  : AppTheme.onSurfaceMutedLight,
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.surfaceLight, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
