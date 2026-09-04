import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

final webRtcServiceProvider = Provider<WebRtcService>((ref) {
  return WebRtcService();
});

class WebRtcService {
  RTCPeerConnection? peerConnection;
  MediaStream? localStream;
  MediaStream? remoteStream;

  /// Candidates that arrived before the remote description was set.
  ///
  /// A peer connection rejects ICE candidates until it has a remote
  /// description. The caller receives the callee's candidates while still
  /// waiting for the answer, so without buffering those early candidates were
  /// discarded — often every one that mattered, leaving a call that rings,
  /// connects on paper, and carries no audio.
  final List<RTCIceCandidate> _pendingRemoteCandidates = [];
  bool _remoteDescriptionSet = false;

  final Map<String, dynamic> _configuration = {
    'iceServers': [
      // STUN alone only works when at least one side can be reached directly.
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
        ]
      },
      // Two phones on different mobile networks usually cannot reach each
      // other at all, and need traffic relayed. This is Metered's free public
      // TURN service: fine for a handful of users, but it is a shared, best
      // effort service with no availability guarantee. Swap in your own TURN
      // credentials if calling ever needs to be dependable.
      {
        'urls': [
          'turn:openrelay.metered.ca:80',
          'turn:openrelay.metered.ca:443',
          'turn:openrelay.metered.ca:443?transport=tcp',
        ],
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      // The same free service on the hostname Metered currently documents.
      // The entry above uses the older name, which is what most copies of this
      // config on the internet still carry. Listing both means a call does not
      // depend on which one happens to still be answering: ICE tries every
      // candidate and keeps whichever connects.
      {
        'urls': [
          'turn:staticauth.openrelay.metered.ca:80',
          'turn:staticauth.openrelay.metered.ca:443',
          'turn:staticauth.openrelay.metered.ca:443?transport=tcp',
        ],
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
    ]
  };

  /// Initialize local media stream
  Future<void> initLocalStream(RTCVideoRenderer localRenderer, {required bool isVideo}) async {
    localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': isVideo
          ? {
              'mandatory': {
                'minWidth': '640',
                'minHeight': '480',
                'minFrameRate': '30',
              },
              'facingMode': 'user',
              'optional': [],
            }
          : false,
    });
    localRenderer.srcObject = localStream;

    // A video call is held away from the ear, so it needs the loudspeaker.
    // Voice calls keep the earpiece, which is where people expect them.
    await setSpeakerphone(isVideo);
  }

  /// Create a peer connection and add local tracks
  Future<void> initPeerConnection(
    RTCVideoRenderer remoteRenderer, {
    required Function(RTCIceCandidate) onLocalCandidate,
    required Function(MediaStream) onAddStream,
    void Function()? onConnected,
    void Function()? onDisconnected,
  }) async {
    _pendingRemoteCandidates.clear();
    _remoteDescriptionSet = false;
    peerConnection = await createPeerConnection(_configuration);

    // Authoritative "we are talking" signal, and the only reliable one for
    // audio-only calls, which never produce a video track.
    peerConnection?.onConnectionState = (state) {
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          onConnected?.call();
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          onDisconnected?.call();
          break;
        default:
          break;
      }
    };

    // Listen for ICE candidates and pass them to the caller
    peerConnection?.onIceCandidate = (RTCIceCandidate candidate) {
      onLocalCandidate(candidate);
    };

    // When the remote stream arrives, attach it to the renderer
    peerConnection?.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        remoteStream = event.streams[0];
        remoteRenderer.srcObject = remoteStream;
        onAddStream(remoteStream!);
      }
    };

    // Add local tracks to the peer connection
    if (localStream != null) {
      for (final track in localStream!.getTracks()) {
        await peerConnection?.addTrack(track, localStream!);
      }
    }
  }

  /// Create an offer
  Future<RTCSessionDescription> createOffer() async {
    final offer = await peerConnection!.createOffer();
    await peerConnection!.setLocalDescription(offer);
    return offer;
  }

  /// Create an answer to an offer
  Future<RTCSessionDescription> createAnswer(Map<String, dynamic> offerMap) async {
    final offer = RTCSessionDescription(
        offerMap['sdp'] as String?, offerMap['type'] as String?);
    await peerConnection!.setRemoteDescription(offer);
    await _flushPendingCandidates();

    final answer = await peerConnection!.createAnswer();
    await peerConnection!.setLocalDescription(answer);
    return answer;
  }

  /// Process an incoming answer
  Future<void> setRemoteAnswer(Map<String, dynamic> answerMap) async {
    final answer = RTCSessionDescription(
        answerMap['sdp'] as String?, answerMap['type'] as String?);
    await peerConnection!.setRemoteDescription(answer);
    await _flushPendingCandidates();
  }

  /// Add a remote ICE candidate
  Future<void> addCandidate(Map<String, dynamic> candidateMap) async {
    final candidate = RTCIceCandidate(
      candidateMap['candidate'] as String?,
      candidateMap['sdpMid'] as String?,
      candidateMap['sdpMLineIndex'] as int?,
    );

    // Hold anything that arrives too early; see _pendingRemoteCandidates.
    if (!_remoteDescriptionSet) {
      _pendingRemoteCandidates.add(candidate);
      return;
    }

    try {
      await peerConnection?.addCandidate(candidate);
    } catch (e) {
      debugPrint('[WebRTC] Rejected an ICE candidate: $e');
    }
  }

  /// Replays candidates held back before the remote description existed.
  Future<void> _flushPendingCandidates() async {
    _remoteDescriptionSet = true;
    if (_pendingRemoteCandidates.isEmpty) return;

    final buffered = List<RTCIceCandidate>.from(_pendingRemoteCandidates);
    _pendingRemoteCandidates.clear();
    for (final candidate in buffered) {
      try {
        await peerConnection?.addCandidate(candidate);
      } catch (e) {
        debugPrint('[WebRTC] Rejected a buffered ICE candidate: $e');
      }
    }
  }

  /// Clean up resources
  Future<void> hangUp(RTCVideoRenderer localRenderer, RTCVideoRenderer remoteRenderer) async {
    localStream?.getTracks().forEach((track) {
      track.stop();
    });
    await localStream?.dispose();
    await remoteStream?.dispose();
    await peerConnection?.close();

    localRenderer.srcObject = null;
    remoteRenderer.srcObject = null;

    peerConnection = null;
    localStream = null;
    remoteStream = null;
    _pendingRemoteCandidates.clear();
    _remoteDescriptionSet = false;
  }

  /// Toggle microphone
  void toggleMute() {
    if (localStream != null) {
      final audioTracks = localStream!.getAudioTracks();
      if (audioTracks.isNotEmpty) {
        final track = audioTracks[0];
        track.enabled = !track.enabled;
      }
    }
  }

  /// Toggle camera
  void toggleCamera() {
    if (localStream != null) {
      final videoTracks = localStream!.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        final track = videoTracks[0];
        track.enabled = !track.enabled;
      }
    }
  }

  /// Routes audio to the loudspeaker or back to the earpiece.
  ///
  /// `setSpeakerphoneOn(false)` on its own is not enough on Android. Unless the
  /// audio session is in communication mode the platform keeps playback on the
  /// media stream, which always comes out of the loudspeaker — so a voice call
  /// stayed on speaker no matter what this was set to. Putting the session in
  /// communication mode first is what makes the earpiece available at all.
  Future<void> setSpeakerphone(bool enabled) async {
    try {
      await Helper.setAndroidAudioConfiguration(
        AndroidAudioConfiguration(
          manageAudioFocus: true,
          androidAudioMode: AndroidAudioMode.inCommunication,
          androidAudioFocusMode: AndroidAudioFocusMode.gain,
          androidAudioStreamType: AndroidAudioStreamType.voiceCall,
          androidAudioAttributesUsageType:
              AndroidAudioAttributesUsageType.voiceCommunication,
          androidAudioAttributesContentType:
              AndroidAudioAttributesContentType.speech,
        ),
      );
    } catch (e) {
      debugPrint('[WebRTC] Could not set the audio mode: $e');
    }

    try {
      await Helper.setSpeakerphoneOn(enabled);
    } catch (e) {
      debugPrint('[WebRTC] Could not change the audio route: $e');
    }
  }

  /// Switch between front and back cameras
  Future<void> switchCamera() async {
    if (localStream != null) {
      final videoTracks = localStream!.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        await Helper.switchCamera(videoTracks[0]);
      }
    }
  }
}
