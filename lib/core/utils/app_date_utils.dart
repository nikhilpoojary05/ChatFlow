import 'package:intl/intl.dart';

/// Utility functions for formatting dates and times in the chat UI.
class AppDateUtils {
  AppDateUtils._();

  static final DateFormat _timeFormat = DateFormat.jm();
  static final DateFormat _dateFormat = DateFormat('MMM d');
  static final DateFormat _dateTimeFormat = DateFormat('MMM d, y');
  static final DateFormat _dayFormat = DateFormat('EEEE');

  /// Returns a short, human-readable timestamp for message bubbles (e.g. '3:45 PM').
  static String formatMessageTime(DateTime dateTime) {
    return _timeFormat.format(dateTime);
  }

  /// Returns a smart label for the chat list (e.g. 'Today', 'Yesterday', 'Mon', 'Mar 5').
  /// Human phrasing for how long ago someone was last active.
  ///
  /// The chat header only ever said "Offline", which tells you nothing about
  /// whether a reply is likely in a minute or tomorrow.
  static String formatLastSeen(DateTime lastSeen) {
    final diff = DateTime.now().difference(lastSeen);

    if (diff.isNegative || diff < const Duration(minutes: 1)) {
      return 'last seen just now';
    }
    if (diff < const Duration(hours: 1)) {
      final m = diff.inMinutes;
      return 'last seen $m minute${m == 1 ? '' : 's'} ago';
    }
    if (diff < const Duration(days: 1)) {
      final h = diff.inHours;
      return 'last seen $h hour${h == 1 ? '' : 's'} ago';
    }
    if (diff < const Duration(days: 7)) {
      final d = diff.inDays;
      return d == 1 ? 'last seen yesterday' : 'last seen $d days ago';
    }
    return 'last seen ${formatChatListTime(lastSeen)}';
  }

  static String formatChatListTime(DateTime dateTime) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDay =
        DateTime(dateTime.year, dateTime.month, dateTime.day);

    if (messageDay == today) {
      return _timeFormat.format(dateTime);
    } else if (messageDay == yesterday) {
      return 'Yesterday';
    } else if (now.difference(dateTime).inDays < 7) {
      return _dayFormat.format(dateTime);
    } else if (dateTime.year == now.year) {
      return _dateFormat.format(dateTime);
    } else {
      return _dateTimeFormat.format(dateTime);
    }
  }

  /// Returns a section header label for date separators inside the chat (e.g. 'Today', 'March 5').
  static String formatSectionDate(DateTime dateTime) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDay =
        DateTime(dateTime.year, dateTime.month, dateTime.day);

    if (messageDay == today) return 'Today';
    if (messageDay == yesterday) return 'Yesterday';
    return DateFormat('MMMM d, y').format(dateTime);
  }

  /// Returns whether two timestamps fall on the same calendar day.
  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}
