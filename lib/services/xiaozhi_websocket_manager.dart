import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/io.dart';
import '../providers/xiaozhi_provision_manager.dart';

/// WebSocket 连接状态
enum WebSocketState {
  disconnected,
  connecting,
  connected,
  error,
}

/// WebSocket 消息回调
typedef WebSocketMessageCallback = void Function(Map<String, dynamic> message);
typedef WebSocketStateCallback = void Function(WebSocketState state);

/// 小智 WebSocket 管理器
/// 负责与服务器建立 WebSocket 连接并管理通信
class XiaoZhiWebSocketManager {
  // 单例模式
  static final XiaoZhiWebSocketManager _instance = XiaoZhiWebSocketManager._internal();
  factory XiaoZhiWebSocketManager() => _instance;
  XiaoZhiWebSocketManager._internal();

  // 配网管理器
  final XiaoZhiProvisionManager _provisionManager = XiaoZhiProvisionManager();

  // WebSocket 连接
  WebSocketChannel? _channel;

  // 连接状态
  WebSocketState _state = WebSocketState.disconnected;

  // 回调函数
  WebSocketMessageCallback? _onMessage;
  WebSocketStateCallback? _onStateChanged;

  // 重连相关
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;
  static const Duration _reconnectDelay = Duration(seconds: 3);

  // 心跳相关
  Timer? _heartbeatTimer;
  static const Duration _heartbeatInterval = Duration(seconds: 30);

  // 获取当前状态
  WebSocketState get state => _state;

  /// 初始化 WebSocket 管理器
  Future<void> initialize({
    WebSocketMessageCallback? onMessage,
    WebSocketStateCallback? onStateChanged,
  }) async {
    _onMessage = onMessage;
    _onStateChanged = onStateChanged;

    // 确保配网管理器已初始化
    await _provisionManager.initialize();

    print('[WebSocketManager] 初始化完成');
    print('[WebSocketManager] 服务器地址: ${_provisionManager.getServerUrl()}');
  }

  /// 设置回调
  void setCallbacks({
    WebSocketMessageCallback? onMessage,
    WebSocketStateCallback? onStateChanged,
  }) {
    _onMessage = onMessage ?? _onMessage;
    _onStateChanged = onStateChanged ?? _onStateChanged;
  }

  /// 更新连接状态
  void _updateState(WebSocketState newState) {
    if (_state != newState) {
      _state = newState;
      _onStateChanged?.call(newState);
      print('[WebSocketManager] 状态变化: $newState');
    }
  }

  /// 连接到服务器
  Future<bool> connect() async {
    if (_state == WebSocketState.connecting || _state == WebSocketState.connected) {
      print('[WebSocketManager] 已经在连接或已连接');
      return true;
    }

    _updateState(WebSocketState.connecting);

    try {
      // 获取服务器 URL
      String serverUrl = _provisionManager.getServerUrl();
      final token = _provisionManager.getWebsocketToken();

      // 如果 URL 包含 token 参数，或者我们有单独的 token，添加到 URL
      if (token != null && token.isNotEmpty) {
        final separator = serverUrl.contains('?') ? '&' : '?';
        serverUrl = '$serverUrl${separator}token=$token';
      }

      print('[WebSocketManager] 连接到: $serverUrl');

      // 建立 WebSocket 连接
      _channel = IOWebSocketChannel.connect(
        serverUrl,
        pingInterval: _heartbeatInterval,
        connectTimeout: const Duration(seconds: 10),
      );

      // 监听消息
      _channel?.stream.listen(
        _onMessageReceived,
        onError: _onError,
        onDone: _onDisconnected,
        cancelOnError: false,
      );

      _updateState(WebSocketState.connected);
      _reconnectAttempts = 0;
      _startHeartbeat();

      print('[WebSocketManager] 连接成功');
      return true;
    } catch (e) {
      print('[WebSocketManager] 连接失败: $e');
      _updateState(WebSocketState.error);
      _scheduleReconnect();
      return false;
    }
  }

  /// 断开连接
  Future<void> disconnect() async {
    print('[WebSocketManager] 断开连接...');

    _stopHeartbeat();
    _cancelReconnect();

    try {
      await _channel?.sink.close();
    } catch (e) {
      print('[WebSocketManager] 关闭连接时出错: $e');
    }

    _channel = null;
    _updateState(WebSocketState.disconnected);
  }

  /// 重新连接
  Future<bool> reconnect() async {
    print('[WebSocketManager] 重新连接...');
    await disconnect();
    return await connect();
  }

  /// 发送消息
  Future<bool> sendMessage(Map<String, dynamic> message) async {
    if (_state != WebSocketState.connected) {
      print('[WebSocketManager] 未连接，无法发送消息');
      return false;
    }

    try {
      final jsonString = jsonEncode(message);
      _channel?.sink.add(jsonString);
      print('[WebSocketManager] 消息已发送: ${jsonString.substring(0, jsonString.length > 100 ? 100 : jsonString.length)}...');
      return true;
    } catch (e) {
      print('[WebSocketManager] 发送消息失败: $e');
      return false;
    }
  }

  /// 发送文本消息
  Future<bool> sendText(String text) async {
    return sendMessage({
      'type': 'text',
      'content': text,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 发送音频数据
  Future<bool> sendAudio(List<int> audioData, {String format = 'pcm'}) async {
    final base64Data = base64Encode(audioData);
    return sendMessage({
      'type': 'audio',
      'format': format,
      'data': base64Data,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 发送语音开始事件
  Future<bool> sendVoiceStart() async {
    return sendMessage({
      'type': 'voice_start',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 发送语音结束事件
  Future<bool> sendVoiceEnd() async {
    return sendMessage({
      'type': 'voice_end',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 发送心跳
  Future<void> _sendHeartbeat() async {
    await sendMessage({
      'type': 'ping',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 启动心跳
  void _startHeartbeat() {
    _stopHeartbeat();
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      _sendHeartbeat();
    });
    print('[WebSocketManager] 心跳已启动');
  }

  /// 停止心跳
  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  /// 安排重连
  void _scheduleReconnect() {
    if (_reconnectTimer != null || _reconnectAttempts >= _maxReconnectAttempts) {
      if (_reconnectAttempts >= _maxReconnectAttempts) {
        print('[WebSocketManager] 达到最大重连次数，停止重连');
      }
      return;
    }

    _reconnectAttempts++;
    print('[WebSocketManager] 计划第 $_reconnectAttempts 次重连...');

    _reconnectTimer = Timer(_reconnectDelay, () async {
      _reconnectTimer = null;
      await connect();
    });
  }

  /// 取消重连
  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// 消息接收处理
  void _onMessageReceived(dynamic message) {
    try {
      if (message is String) {
        final jsonData = jsonDecode(message) as Map<String, dynamic>;
        print('[WebSocketManager] 收到消息: ${jsonData['type']}');
        _onMessage?.call(jsonData);

        // 处理心跳响应
        if (jsonData['type'] == 'pong') {
          // 心跳正常
        }
      } else {
        print('[WebSocketManager] 收到非文本消息');
      }
    } catch (e) {
      print('[WebSocketManager] 处理消息出错: $e');
    }
  }

  /// 错误处理
  void _onError(error) {
    print('[WebSocketManager] 连接错误: $error');
    _updateState(WebSocketState.error);
  }

  /// 断开连接处理
  void _onDisconnected() {
    print('[WebSocketManager] 连接已断开');
    _updateState(WebSocketState.disconnected);
    _stopHeartbeat();
    _scheduleReconnect();
  }

  /// 检查连接状态
  bool isConnected() {
    return _state == WebSocketState.connected;
  }

  /// 获取连接信息
  Map<String, dynamic> getConnectionInfo() {
    return {
      'state': _state.toString(),
      'server_url': _provisionManager.getServerUrl(),
      'device_id': _provisionManager.getDeviceId(),
      'is_provisioned': _provisionManager.isProvisioned(),
      'reconnect_attempts': _reconnectAttempts,
    };
  }

  /// 强制使用硬编码服务器并重连
  Future<bool> useHardcodedServerAndReconnect() async {
    print('[WebSocketManager] 切换到硬编码服务器...');
    await disconnect();
    await _provisionManager.useHardcodedServer();
    return await connect();
  }

  /// 重置配网并重连
  Future<bool> resetProvisioningAndReconnect() async {
    print('[WebSocketManager] 重置配网状态...');
    await disconnect();
    await _provisionManager.resetProvisioning();
    // 重新配网
    try {
      await _provisionManager.provisionDevice();
      return await connect();
    } catch (e) {
      print('[WebSocketManager] 重新配网失败: $e');
      // 配网失败时使用硬编码服务器
      await _provisionManager.useHardcodedServer();
      return await connect();
    }
  }
}
