enum CallStatus {
  ringing,
  accepted,
  rejected,
  ended,
}

class CallModel {
  const CallModel({
    required this.id,
    required this.callerId,
    required this.callerName,
    required this.calleeId,
    required this.calleeName,
    required this.hasVideo,
    this.status = CallStatus.ringing,
    this.offer,
    this.answer,
  });

  final String id;
  final String callerId;

  /// Display name of the person who placed the call.
  final String callerName;

  final String calleeId;

  /// Display name of the person being called. Both names are stored because
  /// each side needs to show the *other* party: previously only `callerName`
  /// existed and the caller passed the callee's name into it, so the person
  /// receiving the call saw their own name on the incoming-call screen.
  final String calleeName;

  final bool hasVideo;

  /// The display name to show, given who is looking at it.
  String otherPartyName(String currentUserId) =>
      currentUserId == callerId ? calleeName : callerName;
  final CallStatus status;
  final Map<String, dynamic>? offer;
  final Map<String, dynamic>? answer;

  factory CallModel.fromJson(Map<String, dynamic> json) {
    return CallModel(
      id: json['id'] as String,
      callerId: json['callerId'] as String,
      callerName: json['callerName'] as String? ?? 'Unknown',
      calleeId: json['calleeId'] as String,
      calleeName: json['calleeName'] as String? ?? 'Unknown',
      hasVideo: json['hasVideo'] as bool,
      status: CallStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => CallStatus.ringing,
      ),
      offer: json['offer'] as Map<String, dynamic>?,
      answer: json['answer'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'callerId': callerId,
      'callerName': callerName,
      'calleeId': calleeId,
      'calleeName': calleeName,
      'hasVideo': hasVideo,
      'status': status.name,
      if (offer != null) 'offer': offer,
      if (answer != null) 'answer': answer,
    };
  }

  CallModel copyWith({
    String? id,
    String? callerId,
    String? callerName,
    String? calleeId,
    String? calleeName,
    bool? hasVideo,
    CallStatus? status,
    Map<String, dynamic>? offer,
    Map<String, dynamic>? answer,
  }) {
    return CallModel(
      id: id ?? this.id,
      callerId: callerId ?? this.callerId,
      callerName: callerName ?? this.callerName,
      calleeId: calleeId ?? this.calleeId,
      calleeName: calleeName ?? this.calleeName,
      hasVideo: hasVideo ?? this.hasVideo,
      status: status ?? this.status,
      offer: offer ?? this.offer,
      answer: answer ?? this.answer,
    );
  }
}
