// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'cached_chat_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class CachedChatModelAdapter extends TypeAdapter<CachedChatModel> {
  @override
  final int typeId = 1;

  @override
  CachedChatModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return CachedChatModel(
      chatId: fields[0] as String,
      otherUserId: fields[1] as String,
      otherUserName: fields[2] as String,
      otherUserPhotoUrl: fields[3] as String,
      lastMessage: fields[4] as String,
      lastMessageTime: fields[5] as DateTime,
      isOtherUserOnline: fields[6] as bool,
      unreadCount: fields[7] == null ? 0 : fields[7] as int,
      typingUsers: (fields[8] as Map?)?.cast<String, bool>(),
      isPinned: fields[9] == null ? false : fields[9] as bool,
      isMuted: fields[10] == null ? false : fields[10] as bool,
      isArchived: fields[11] == null ? false : fields[11] as bool,
      isGroup: fields[12] == null ? false : fields[12] as bool,
      groupName: fields[13] as String?,
      groupPhotoUrl: fields[14] as String?,
      participants: (fields[15] as List?)?.cast<String>(),
      typingSince: (fields[16] as Map?)?.cast<String, DateTime>(),
      otherUserLastSeen: fields[17] as DateTime?,
    );
  }

  @override
  void write(BinaryWriter writer, CachedChatModel obj) {
    writer
      ..writeByte(18)
      ..writeByte(0)
      ..write(obj.chatId)
      ..writeByte(1)
      ..write(obj.otherUserId)
      ..writeByte(2)
      ..write(obj.otherUserName)
      ..writeByte(3)
      ..write(obj.otherUserPhotoUrl)
      ..writeByte(4)
      ..write(obj.lastMessage)
      ..writeByte(5)
      ..write(obj.lastMessageTime)
      ..writeByte(6)
      ..write(obj.isOtherUserOnline)
      ..writeByte(7)
      ..write(obj.unreadCount)
      ..writeByte(8)
      ..write(obj.typingUsers)
      ..writeByte(9)
      ..write(obj.isPinned)
      ..writeByte(10)
      ..write(obj.isMuted)
      ..writeByte(11)
      ..write(obj.isArchived)
      ..writeByte(12)
      ..write(obj.isGroup)
      ..writeByte(13)
      ..write(obj.groupName)
      ..writeByte(14)
      ..write(obj.groupPhotoUrl)
      ..writeByte(15)
      ..write(obj.participants)
      ..writeByte(16)
      ..write(obj.typingSince)
      ..writeByte(17)
      ..write(obj.otherUserLastSeen);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CachedChatModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
