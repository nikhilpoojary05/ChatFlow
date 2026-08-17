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
    required this.hasVideo,
    this.status = CallStatus.ringing,
    this.offer,
    this.answer,
  });

  final String id;
  final String callerId;
  final String callerName;
  final String calleeId;
  final bool hasVideo;
  final CallStatus status;
  final Map<String, dynamic>? offer;
  final Map<String, dynamic>? answer;

  factory CallModel.fromJson(Map<String, dynamic> json) {
    return CallModel(
      id: json['id'] as String,
      callerId: json['callerId'] as String,
      callerName: json['callerName'] as String,
      calleeId: json['calleeId'] as String,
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
      hasVideo: hasVideo ?? this.hasVideo,
      status: status ?? this.status,
      offer: offer ?? this.offer,
      answer: answer ?? this.answer,
    );
  }
}
