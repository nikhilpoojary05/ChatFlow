import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

final webRtcServiceProvider = Provider<WebRtcService>((ref) {
  return WebRtcService();
});

class WebRtcService {
  RTCPeerConnection? peerConnection;
  MediaStream? localStream;
  MediaStream? remoteStream;

  final Map<String, dynamic> _configuration = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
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
  }

  /// Create a peer connection and add local tracks
  Future<void> initPeerConnection(
    RTCVideoRenderer remoteRenderer, {
    required Function(RTCIceCandidate) onLocalCandidate,
    required Function(MediaStream) onAddStream,
    void Function()? onConnected,
  }) async {
    peerConnection = await createPeerConnection(_configuration);

    // Authoritative "we are talking" signal, and the only reliable one for
    // audio-only calls, which never produce a video track.
    peerConnection?.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        onConnected?.call();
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
    final offer = RTCSessionDescription(offerMap['sdp'], offerMap['type']);
    await peerConnection!.setRemoteDescription(offer);

    final answer = await peerConnection!.createAnswer();
    await peerConnection!.setLocalDescription(answer);
    return answer;
  }

  /// Process an incoming answer
  Future<void> setRemoteAnswer(Map<String, dynamic> answerMap) async {
    final answer = RTCSessionDescription(answerMap['sdp'], answerMap['type']);
    await peerConnection!.setRemoteDescription(answer);
  }

  /// Add a remote ICE candidate
  Future<void> addCandidate(Map<String, dynamic> candidateMap) async {
    final candidate = RTCIceCandidate(
      candidateMap['candidate'],
      candidateMap['sdpMid'],
      candidateMap['sdpMLineIndex'],
    );
    await peerConnection?.addCandidate(candidate);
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
