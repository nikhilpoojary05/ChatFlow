import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:real_time_chat/models/call_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/repositories/call_repository.dart';
import 'package:real_time_chat/services/webrtc_service.dart';

class CallState {
  final CallModel? currentCall;
  final bool isIncoming;
  final bool isConnected;

  /// Set when setup fails, so the UI can say why instead of doing nothing.
  final String? error;

  final bool isMuted;
  final bool isSpeakerOn;
  final bool isCameraOff;

  /// When media started flowing, for the on-screen call timer.
  final DateTime? connectedAt;

  CallState({
    this.currentCall,
    this.isIncoming = false,
    this.isConnected = false,
    this.error,
    this.isMuted = false,
    this.isSpeakerOn = false,
    this.isCameraOff = false,
    this.connectedAt,
  });

  /// True once we have a call but media has not started flowing yet.
  bool get isRinging => currentCall != null && !isConnected;

  CallState copyWith({
    CallModel? currentCall,
    bool? isIncoming,
    bool? isConnected,
    String? error,
    bool? isMuted,
    bool? isSpeakerOn,
    bool? isCameraOff,
    DateTime? connectedAt,
  }) {
    return CallState(
      currentCall: currentCall ?? this.currentCall,
      isIncoming: isIncoming ?? this.isIncoming,
      isConnected: isConnected ?? this.isConnected,
      error: error,
      isMuted: isMuted ?? this.isMuted,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      isCameraOff: isCameraOff ?? this.isCameraOff,
      connectedAt: connectedAt ?? this.connectedAt,
    );
  }
}

class CallNotifier extends StateNotifier<CallState> {
  CallNotifier(this.ref) : super(CallState()) {
    _listenForIncomingCalls();
  }

  final Ref ref;
  StreamSubscription? _incomingCallSub;
  StreamSubscription? _activeCallSub;
  StreamSubscription? _candidateSub;
  Timer? _ringTimeout;

  /// Whose incoming calls we are currently subscribed to.
  String? _listeningFor;

  /// How long an unanswered outgoing call rings before giving up.
  static const _ringTimeoutDuration = Duration(seconds: 45);

  RTCVideoRenderer localRenderer = RTCVideoRenderer();
  RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  CallRepository get _callRepo => ref.read(callRepositoryProvider);
  WebRtcService get _webRtc => ref.read(webRtcServiceProvider);
  String? get currentUserId => ref.read(currentUserProvider).valueOrNull?.id;

  @override
  void dispose() {
    _ringTimeout?.cancel();
    _incomingCallSub?.cancel();
    _activeCallSub?.cancel();
    _candidateSub?.cancel();
    localRenderer.dispose();
    remoteRenderer.dispose();
    super.dispose();
  }

  // ── Initialization ────────────────────────────────────────────────────────

  Future<void> initRenderers() async {
    await localRenderer.initialize();
    await remoteRenderer.initialize();
  }

  // ── Incoming calls ────────────────────────────────────────────────────────

  void _listenForIncomingCalls() {
    // `fireImmediately` matters: this notifier is created at app start by
    // IncomingCallOverlay, and a plain listen only fires on *changes*. If the
    // user was already resolved by then, nothing ever subscribed and incoming
    // calls were silently never received.
    ref.listen(
      currentUserProvider,
      (previous, next) => _subscribeToIncoming(next.valueOrNull?.id),
      fireImmediately: true,
    );
  }

  void _subscribeToIncoming(String? userId) {
    // Re-subscribe when the signed-in user changes. The previous version bailed
    // out whenever a subscription already existed, so after a sign-out and
    // sign-in the app kept listening for the *old* account's calls.
    if (userId == _listeningFor) return;
    _listeningFor = userId;

    _incomingCallSub?.cancel();
    _incomingCallSub = null;
    if (userId == null) return;

    _incomingCallSub = _callRepo.getIncomingCalls(userId).listen((calls) {
      if (calls.isEmpty) {
        // The caller hung up before we answered.
        if (state.isIncoming &&
            state.currentCall?.status == CallStatus.ringing &&
            !state.isConnected) {
          _cleanup();
        }
        return;
      }

      final incoming = calls.first;
      final current = state.currentCall;

      // Keep the ringing call's data fresh. `createCall` writes the document
      // first and `setOffer` patches the SDP offer in a moment later, so the
      // snapshot that first alerts us carries no offer at all. The old guard
      // (`state.currentCall == null`) ignored every later snapshot, so the
      // offer never arrived, answerCall() found none, and the call could never
      // connect.
      if (current == null || current.id == incoming.id) {
        state = CallState(
          currentCall: incoming,
          isIncoming: true,
          isConnected: state.isConnected,
        );
      }
    });
  }

  // ── Make a Call (Caller) ──────────────────────────────────────────────────

  Future<void> startCall(String calleeId, String calleeName, bool hasVideo) async {
    final me = ref.read(currentUserProvider).valueOrNull;
    if (me == null) return;

    // Show the calling UI before touching the camera. Acquiring media prompts
    // for permissions and can take a moment or fail outright; doing it first
    // meant the user tapped the call button and simply nothing happened.
    final pending = CallModel(
      id: '',
      callerId: me.id,
      callerName: me.displayName,
      calleeId: calleeId,
      calleeName: calleeName,
      hasVideo: hasVideo,
    );
    // Video starts on the loudspeaker; voice starts on the earpiece.
    state = CallState(
      currentCall: pending,
      isIncoming: false,
      isSpeakerOn: hasVideo,
    );

    try {
      await initRenderers();
      await _webRtc.initLocalStream(localRenderer, isVideo: hasVideo);

      final callId = await _callRepo.createCall(pending);
      state = state.copyWith(currentCall: pending.copyWith(id: callId));

      // Setup WebRTC and create offer
      await _setupWebRtc(callId, isCaller: true);
      final offer = await _webRtc.createOffer();
      await _callRepo.setOffer(callId, offer.toMap());

      // Listen to call state changes (waiting for answer)
      _listenToActiveCall(callId, isCaller: true);
      _startRingTimeout();
    } catch (e) {
      await _cleanup();
      state = CallState(
        error: hasVideo
            ? 'Could not start the video call. Check camera and microphone permissions.'
            : 'Could not start the call. Check microphone permissions.',
      );
      rethrow;
    }
  }

  /// Gives up on an outgoing call nobody picks up, instead of ringing forever.
  void _startRingTimeout() {
    _ringTimeout?.cancel();
    _ringTimeout = Timer(_ringTimeoutDuration, () {
      if (!state.isConnected && state.currentCall != null) {
        hangUp();
      }
    });
  }

  // ── Answer a Call (Callee) ────────────────────────────────────────────────

  Future<void> answerCall() async {
    final current = state.currentCall;
    if (current == null) return;
    final callId = current.id;

    try {
      await initRenderers();
      await _webRtc.initLocalStream(localRenderer, isVideo: current.hasVideo);
      state = state.copyWith(isSpeakerOn: current.hasVideo);

      // Setup WebRTC and create answer
      await _setupWebRtc(callId, isCaller: false);

      // The offer is written a moment after the call document, so it may not
      // have landed yet. Waiting for it beats the old behaviour, which quietly
      // skipped answering and left both sides staring at a connecting screen.
      final offer = current.offer ?? await _awaitOffer(callId);
      if (offer == null) {
        throw StateError('The caller never sent a connection offer.');
      }

      final answer = await _webRtc.createAnswer(offer);
      await _callRepo.setAnswer(callId, answer.toMap());

      // `isConnected` is deliberately not set here. It now flips when media
      // actually arrives (see _setupWebRtc), rather than the instant we send an
      // answer — otherwise the UI claimed the call was connected while it was
      // still negotiating, or forever if negotiation failed.
      _listenToActiveCall(callId, isCaller: false);
    } catch (e) {
      await _cleanup();
      state = CallState(error: 'Could not join the call.');
      rethrow;
    }
  }

  /// Waits for the caller's SDP offer to appear on the call document.
  Future<Map<String, dynamic>?> _awaitOffer(String callId) async {
    try {
      final call = await _callRepo
          .getCallStream(callId)
          .firstWhere((c) => c?.offer != null)
          .timeout(const Duration(seconds: 15));
      return call?.offer;
    } catch (_) {
      return null;
    }
  }

  // ── Hang up / Reject ──────────────────────────────────────────────────────

  Future<void> rejectCall() async {
    if (state.currentCall != null) {
      await _callRepo.rejectCall(state.currentCall!.id);
    }
    _cleanup();
  }

  Future<void> hangUp() async {
    if (state.currentCall != null) {
      await _callRepo.endCall(state.currentCall!.id);
    }
    _cleanup();
  }

  Future<void> _cleanup() async {
    _ringTimeout?.cancel();
    _activeCallSub?.cancel();
    _candidateSub?.cancel();
    await _webRtc.hangUp(localRenderer, remoteRenderer);
    state = CallState(); // Reset
  }

  // ── Internal Helpers ──────────────────────────────────────────────────────

  Future<void> _setupWebRtc(String callId, {required bool isCaller}) async {
    await _webRtc.initPeerConnection(
      remoteRenderer,
      onLocalCandidate: (candidate) {
        _callRepo.addCandidate(
          callId: callId,
          isCaller: isCaller,
          candidate: candidate.toMap(),
        );
      },
      onAddStream: (stream) {
        _ringTimeout?.cancel();
        _markConnected();
      },
      onConnected: () {
        // Voice-only calls carry no video track, so onAddStream alone is a
        // shaky signal for them. The peer connection state is authoritative.
        _ringTimeout?.cancel();
        _markConnected();
      },
    );

    // Listen for remote ICE candidates
    _candidateSub = _callRepo
        .getCandidates(callId: callId, isCaller: isCaller)
        .listen((candidates) {
      for (var candidateMap in candidates) {
        _webRtc.addCandidate(candidateMap);
      }
    });
  }

  void _listenToActiveCall(String callId, {required bool isCaller}) {
    _activeCallSub = _callRepo.getCallStream(callId).listen((call) async {
      if (call == null) return;

      // Update state
      state = state.copyWith(currentCall: call);

      // Handle ending
      if (call.status == CallStatus.ended || call.status == CallStatus.rejected) {
        _cleanup();
        return;
      }

      // If we are the caller, wait for the answer
      if (isCaller && call.answer != null && !state.isConnected) {
        await _webRtc.setRemoteAnswer(call.answer!);
        state = state.copyWith(isConnected: true);
      }
    });
  }

  void _markConnected() {
    if (state.isConnected) return;
    state = state.copyWith(isConnected: true, connectedAt: DateTime.now());
  }

  // ── Media Controls ────────────────────────────────────────────────────────

  void toggleMute() {
    _webRtc.toggleMute();
    state = state.copyWith(isMuted: !state.isMuted);
  }

  void toggleCamera() {
    _webRtc.toggleCamera();
    state = state.copyWith(isCameraOff: !state.isCameraOff);
  }

  /// Switches between the loudspeaker and the earpiece mid-call.
  Future<void> toggleSpeaker() async {
    final next = !state.isSpeakerOn;
    await _webRtc.setSpeakerphone(next);
    state = state.copyWith(isSpeakerOn: next);
  }

  Future<void> switchCamera() => _webRtc.switchCamera();
}

final callProvider = StateNotifierProvider<CallNotifier, CallState>((ref) {
  return CallNotifier(ref);
});
