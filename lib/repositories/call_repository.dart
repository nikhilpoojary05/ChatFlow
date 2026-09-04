import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/models/call_model.dart';

final callRepositoryProvider = Provider<CallRepository>((ref) {
  return CallRepository();
});

class CallRepository {
  CallRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// Stream of incoming calls for a specific user
  Stream<List<CallModel>> getIncomingCalls(String userId) {
    return _firestore
        .collection('calls')
        .where('calleeId', isEqualTo: userId)
        .where('status', isEqualTo: CallStatus.ringing.name)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => CallModel.fromJson({'id': doc.id, ...doc.data()}))
          .toList();
    });
  }

  /// Listen to a specific call's state
  Stream<CallModel?> getCallStream(String callId) {
    return _firestore.collection('calls').doc(callId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return CallModel.fromJson({'id': doc.id, ...doc.data()!});
    });
  }

  /// Create a new call (Caller)
  Future<String> createCall(CallModel call) async {
    final doc = _firestore.collection('calls').doc();
    await doc.set({
      ...call.toJson(),
      'status': CallStatus.ringing.name,
    }..remove('id'));
    return doc.id;
  }

  /// Set the SDP Offer (Caller)
  Future<void> setOffer(String callId, Map<String, dynamic> offer) async {
    await _firestore.collection('calls').doc(callId).update({'offer': offer});
  }

  /// Set the SDP Answer (Callee)
  Future<void> setAnswer(String callId, Map<String, dynamic> answer) async {
    await _firestore.collection('calls').doc(callId).update({
      'answer': answer,
      'status': CallStatus.accepted.name,
    });
  }

  /// End the call
  Future<void> endCall(String callId) async {
    await _firestore.collection('calls').doc(callId).update({
      'status': CallStatus.ended.name,
    });
  }

  /// Reject the call
  Future<void> rejectCall(String callId) async {
    await _firestore.collection('calls').doc(callId).update({
      'status': CallStatus.rejected.name,
    });
  }

  /// Add an ICE candidate
  Future<void> addCandidate({
    required String callId,
    required bool isCaller,
    required Map<String, dynamic> candidate,
  }) async {
    final collectionName =
        isCaller ? 'callerCandidates' : 'calleeCandidates';
    await _firestore
        .collection('calls')
        .doc(callId)
        .collection(collectionName)
        .add(candidate);
  }

  /// Listen to ICE candidates
  Stream<List<Map<String, dynamic>>> getCandidates({
    required String callId,
    required bool isCaller,
  }) {
    // If I am the caller, I want to listen to the callee's candidates
    final collectionName =
        isCaller ? 'calleeCandidates' : 'callerCandidates';
    return _firestore
        .collection('calls')
        .doc(callId)
        .collection(collectionName)
        .snapshots()
        // Only what changed. Emitting the whole collection each time meant
        // every new candidate re-delivered all of its predecessors, so the
        // peer connection was handed the same candidates over and over. The
        // first snapshot reports existing documents as additions, so nothing
        // is missed.
        .map((snapshot) => snapshot.docChanges
            .where((change) => change.type == DocumentChangeType.added)
            .map((change) => change.doc.data())
            .whereType<Map<String, dynamic>>()
            .toList());
  }
}
