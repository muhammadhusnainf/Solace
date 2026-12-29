import 'package:flutter/foundation.dart' show debugPrint;
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'api_client.dart';
import 'models.dart';

class ChatSocket {
  ChatSocket({
    required this.myId,
    required this.friendId,
    required this.onMessage,
  });

  final int myId;
  final int friendId;
  final void Function(ChatMessage message) onMessage;

  io.Socket? _socket;

  void connect() {
    final socket = io.io(
      ApiClient.baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableForceNew()
          .enableReconnection()
          .disableAutoConnect()
          .build(),
    );
    socket.onConnect((_) => socket.emit('user-connected', myId.toString()));
    socket.onConnectError((e) => debugPrint('chat socket error $e'));
    socket.on('recieve-message', _onIncoming);
    socket.connect();
    _socket = socket;
  }

  void _onIncoming(dynamic data) {
    var payload = data;
    if (payload is List && payload.isNotEmpty) payload = payload.first;
    if (payload is! Map) return;
    try {
      final message = ChatMessage.fromJson(Map<String, dynamic>.from(payload));
      if (message.senderId != friendId || message.text.isEmpty) return;
      onMessage(message);
    } catch (e) {
      debugPrint('chat socket parse failed $e');
    }
  }

  void send(String text) {
    _socket?.emit(
      'send-message',
      [text, myId.toString(), friendId.toString()],
    );
  }

  void dispose() {
    _socket?.dispose();
    _socket = null;
  }
}
