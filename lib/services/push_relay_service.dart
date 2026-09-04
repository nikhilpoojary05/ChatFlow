import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Where the push relay lives.
///
/// Sending an FCM message requires a trusted credential, which cannot live in
/// the app. Firebase's own answer is Cloud Functions, but those require the
/// Blaze plan — so the one piece that genuinely needs a server runs as a
/// Cloudflare Worker instead, on its free tier. See `worker/` in this repo.
class PushRelayConfig {
  PushRelayConfig._();

  /// Defaults to the deployed worker rather than to an empty string.
  ///
  /// This was empty by default and supplied with --dart-define at build time.
  /// Miss the flag once and the app still builds, installs and runs — it just
  /// silently stops sending every notification, because `isConfigured` goes
  /// false and both methods below return at their first line. That is exactly
  /// what happened to the 1.1.0 and 1.2.0 builds. A public URL is not a secret
  /// (the worker authenticates every request against Firebase and reads the
  /// message from Firestore itself), so it belongs in the source where a wrong
  /// build cannot quietly drop it. The define still overrides, for anyone
  /// pointing the app at their own relay.
  static const String endpoint = String.fromEnvironment(
    'PUSH_RELAY_URL',
    defaultValue: 'https://chatflow-push.nikhilchatflow.workers.dev',
  );

  static bool get isConfigured => endpoint.isNotEmpty;
}

/// Asks the relay to send a push notification for a message just written.
class PushRelayService {
  PushRelayService({http.Client? client, FirebaseAuth? auth})
      : _client = client ?? http.Client(),
        _auth = auth ?? FirebaseAuth.instance;

  final http.Client _client;
  final FirebaseAuth _auth;

  /// Notifies the other participants about [messageId].
  ///
  /// Only identifiers are sent. The relay reads the message back from Firestore
  /// with its own credential and composes the notification there, so a caller
  /// cannot choose the recipient or dictate the text — which is what would
  /// otherwise make this endpoint a spam relay.
  ///
  /// Fire-and-forget by design: a message that was written successfully must
  /// never be reported as failed because the notification did not go out.
  Future<void> notifyNewMessage({
    required String chatId,
    required String messageId,
  }) async {
    if (!PushRelayConfig.isConfigured) return;

    try {
      final idToken = await _auth.currentUser?.getIdToken();
      if (idToken == null) return;

      final response = await _client
          .post(
            Uri.parse(PushRelayConfig.endpoint),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'chatId': chatId, 'messageId': messageId}),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode >= 300) {
        debugPrint('[Push] Relay returned ${response.statusCode}: '
            '${response.body}');
      }
    } catch (e) {
      debugPrint('[Push] Could not reach the relay: $e');
    }
  }

  /// Wakes the callee's phone for an incoming call.
  ///
  /// The in-app listener only runs while the app does, so without this a call
  /// placed to someone whose app is closed reaches nothing at all.
  Future<void> notifyIncomingCall({required String callId}) async {
    if (!PushRelayConfig.isConfigured) return;

    try {
      final idToken = await _auth.currentUser?.getIdToken();
      if (idToken == null) return;

      final base = PushRelayConfig.endpoint.replaceAll(RegExp(r'/+$'), '');
      final response = await _client
          .post(
            Uri.parse('$base/call'),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'callId': callId}),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode >= 300) {
        debugPrint('[Push] Call relay returned ${response.statusCode}: '
            '${response.body}');
      }
    } catch (e) {
      debugPrint('[Push] Could not announce the call: $e');
    }
  }
}
