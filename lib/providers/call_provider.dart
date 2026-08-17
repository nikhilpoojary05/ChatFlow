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

  CallState({
    this.currentCall,
    this.isIncoming = false,
    this.isConnected = false,
  });

  CallState copyWith({
    CallModel? currentCall,
    bool? isIncoming,
    bool? isConnected,
  }) {
    return CallState(
      currentCall: currentCall ?? this.currentCall,
      isIncoming: isIncoming ?? this.isIncoming,
      isConnected: isConnected ?? this.isConnected,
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

  RTCVideoRenderer localRenderer = RTCVideoRenderer();
  RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  CallRepository get _callRepo => ref.read(callRepositoryProvider);
  WebRtcService get _webRtc => ref.read(webRtcServiceProvider);
  String? get currentUserId => ref.read(currentUserProvider).valueOrNull?.id;

  @override
  void dispose() {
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
    // We can't listen if there's no user
    ref.listen(currentUserProvider, (previous, next) {
      if (next.valueOrNull != null && _incomingCallSub == null) {
        _incomingCallSub = _callRepo
            .getIncomingCalls(next.valueOrNull!.id)
            .listen((calls) {
          if (calls.isNotEmpty && state.currentCall == null) {
            // Only alert if we aren't already in a call
            state = CallState(currentCall: calls.first, isIncoming: true);
          }
        });
      }
    });
  }

  // ── Make a Call (Caller) ──────────────────────────────────────────────────

  Future<void> startCall(String calleeId, String callerName, bool hasVideo) async {
    if (currentUserId == null) return;

    await initRenderers();
    await _webRtc.initLocalStream(localRenderer, isVideo: hasVideo);

    // Create the call document
    final call = CallModel(
      id: '',
      callerId: currentUserId!,
      callerName: callerName,
      calleeId: calleeId,
      hasVideo: hasVideo,
    );
    final callId = await _callRepo.createCall(call);

    state = CallState(
      currentCall: call.copyWith(id: callId),
      isIncoming: false,
    );

    // Setup WebRTC and create offer
    await _setupWebRtc(callId, isCaller: true);
    final offer = await _webRtc.createOffer();
    await _callRepo.setOffer(callId, offer.toMap());

    // Listen to call state changes (waiting for answer)
    _listenToActiveCall(callId, isCaller: true);
  }

  // ── Answer a Call (Callee) ────────────────────────────────────────────────

  Future<void> answerCall() async {
    if (state.currentCall == null) return;
    final callId = state.currentCall!.id;

    await initRenderers();
    await _webRtc.initLocalStream(localRenderer, isVideo: state.currentCall!.hasVideo);

    // Setup WebRTC and create answer
    await _setupWebRtc(callId, isCaller: false);
    
    // Set remote description from offer
    if (state.currentCall!.offer != null) {
      final answer = await _webRtc.createAnswer(state.currentCall!.offer!);
      await _callRepo.setAnswer(callId, answer.toMap());
    }

    state = state.copyWith(isConnected: true);
    _listenToActiveCall(callId, isCaller: false);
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
        state = state.copyWith(isConnected: true);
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

  // ── Media Controls ────────────────────────────────────────────────────────

  void toggleMute() => _webRtc.toggleMute();
  void toggleCamera() => _webRtc.toggleCamera();
  Future<void> switchCamera() => _webRtc.switchCamera();
}

final callProvider = StateNotifierProvider<CallNotifier, CallState>((ref) {
  return CallNotifier(ref);
});
