import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:device_info_plus/device_info_plus.dart';

/// 配网响应模型
class ProvisionResponse {
  final String? websocketUrl;
  final String? websocketToken;
  final String? mqttEndpoint;
  final String? mqttClientId;
  final String? mqttUsername;
  final String? mqttPassword;
  final String? activationCode;
  final String? activationMessage;
  final String? firmwareVersion;
  final String? firmwareUrl;
  final Map<String, dynamic>? rawData;

  ProvisionResponse({
    this.websocketUrl,
    this.websocketToken,
    this.mqttEndpoint,
    this.mqttClientId,
    this.mqttUsername,
    this.mqttPassword,
    this.activationCode,
    this.activationMessage,
    this.firmwareVersion,
    this.firmwareUrl,
    this.rawData,
  });

  factory ProvisionResponse.fromJson(Map<String, dynamic> json) {
    final websocket = json['websocket'] as Map<String, dynamic>?;
    final mqtt = json['mqtt'] as Map<String, dynamic>?;
    final activation = json['activation'] as Map<String, dynamic>?;
    final firmware = json['firmware'] as Map<String, dynamic>?;

    return ProvisionResponse(
      websocketUrl: websocket?['url'] as String?,
      websocketToken: websocket?['token'] as String?,
      mqttEndpoint: mqtt?['endpoint'] as String?,
      mqttClientId: mqtt?['client_id'] as String?,
      mqttUsername: mqtt?['username'] as String?,
      mqttPassword: mqtt?['password'] as String?,
      activationCode: activation?['code'] as String?,
      activationMessage: activation?['message'] as String?,
      firmwareVersion: firmware?['version'] as String?,
      firmwareUrl: firmware?['url'] as String?,
      rawData: json,
    );
  }

  /// 检查设备是否已激活（无activation字段表示已激活）
  bool get isActivated => activationCode == null;

  Map<String, dynamic> toJson() => {
        'websocket_url': websocketUrl,
        'websocket_token': websocketToken,
        'mqtt_endpoint': mqttEndpoint,
        'mqtt_client_id': mqttClientId,
        'activation_code': activationCode,
        'firmware_version': firmwareVersion,
      };
}

/// 小智设备配网管理器
/// 负责设备注册、服务器URL获取和管理
class XiaoZhiProvisionManager {
  static const String _prefsDeviceId = 'xiaozhi_device_id';
  static const String _prefsDeviceName = 'xiaozhi_device_name';
  static const String _prefsClientId = 'xiaozhi_client_id';
  static const String _prefsServerUrl = 'xiaozhi_server_url';
  static const String _prefsWebsocketToken = 'xiaozhi_websocket_token';
  static const String _prefsIsProvisioned = 'xiaozhi_is_provisioned';
  static const String _prefsLastProvisionTime = 'xiaozhi_last_provision_time';

  // 默认OTA服务器地址（硬编码）
  static const String defaultOtaUrl = 'https://api.tenclass.net/xiaozhi/ota/';

  // 备用WebSocket服务器地址（硬编码fallback）
  static const String fallbackWebsocketUrl = 'wss://api.tenclass.net/xiaozhi/v1/';

  SharedPreferences? _prefs;
  String? _deviceId;
  String? _deviceName;
  String? _clientId;
  String? _serverUrl;
  String? _websocketToken;
  bool _isProvisioned = false;

  // 单例模式
  static final XiaoZhiProvisionManager _instance = XiaoZhiProvisionManager._internal();
  factory XiaoZhiProvisionManager() => _instance;
  XiaoZhiProvisionManager._internal();

  /// 初始化配网管理器
  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    await _loadStoredData();

    // 如果没有client_id，生成一个新的
    if (_clientId == null || _clientId!.isEmpty) {
      _clientId = const Uuid().v4();
      await _prefs?.setString(_prefsClientId, _clientId!);
    }

    // 如果没有device_id，生成一个基于设备的唯一ID
    if (_deviceId == null || _deviceId!.isEmpty) {
      _deviceId = await _generateDeviceId();
      await _prefs?.setString(_prefsDeviceId, _deviceId!);
    }

    print('[ProvisionManager] 初始化完成');
    print('[ProvisionManager] Device ID: $_deviceId');
    print('[ProvisionManager] Client ID: $_clientId');
    print('[ProvisionManager] 配网状态: $_isProvisioned');
  }

  /// 加载存储的数据
  Future<void> _loadStoredData() async {
    _deviceId = _prefs?.getString(_prefsDeviceId);
    _deviceName = _prefs?.getString(_prefsDeviceName);
    _clientId = _prefs?.getString(_prefsClientId);
    _serverUrl = _prefs?.getString(_prefsServerUrl);
    _websocketToken = _prefs?.getString(_prefsWebsocketToken);
    _isProvisioned = _prefs?.getBool(_prefsIsProvisioned) ?? false;
  }

  /// 生成设备唯一ID
  Future<String> _generateDeviceId() async {
    try {
      final deviceInfo = DeviceInfoPlugin();
      String identifier = '';

      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        identifier = androidInfo.id ?? '';
        _deviceName = '${androidInfo.brand} ${androidInfo.model}';
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        identifier = iosInfo.identifierForVendor ?? '';
        _deviceName = iosInfo.name;
      }

      // 如果没有获取到设备ID，使用随机UUID
      if (identifier.isEmpty) {
        identifier = const Uuid().v4();
      }

      // 格式化为类似MAC地址的格式
      final bytes = utf8.encode(identifier);
      final buffer = StringBuffer();
      for (var i = 0; i < bytes.length && i < 6; i++) {
        if (i > 0) buffer.write(':');
        buffer.write(bytes[i].toRadixString(16).padLeft(2, '0'));
      }

      await _prefs?.setString(_prefsDeviceName, _deviceName ?? 'XiaoZhi Device');
      return buffer.toString().toUpperCase();
    } catch (e) {
      print('[ProvisionManager] 生成设备ID失败: $e');
      // 回退到随机生成
      final random = Random();
      final bytes = List<int>.generate(6, (_) => random.nextInt(256));
      return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':').toUpperCase();
    }
  }

  /// 执行设备配网
  /// 向OTA服务器注册设备并获取服务器配置
  Future<ProvisionResponse> provisionDevice({String? customOtaUrl}) async {
    final otaUrl = customOtaUrl ?? defaultOtaUrl;

    print('[ProvisionManager] 开始配网...');
    print('[ProvisionManager] OTA URL: $otaUrl');

    try {
      // 构建设备信息
      final deviceInfo = await _buildDeviceInfo();

      // 发送配网请求
      final response = await http.post(
        Uri.parse(otaUrl),
        headers: {
          'Content-Type': 'application/json',
          'Activation-Version': '1', // 使用简化激活流程
          'Device-Id': _deviceId ?? 'unknown',
          'Client-Id': _clientId ?? const Uuid().v4(),
          'User-Agent': 'XiaoZhi-Android/1.0.0',
          'Accept-Language': 'zh-CN',
        },
        body: jsonEncode(deviceInfo),
      );

      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body) as Map<String, dynamic>;
        final provisionResponse = ProvisionResponse.fromJson(jsonData);

        // 保存配网结果
        await _saveProvisionResult(provisionResponse);

        print('[ProvisionManager] 配网成功!');
        if (provisionResponse.activationCode != null) {
          print('[ProvisionManager] 激活码: ${provisionResponse.activationCode}');
          print('[ProvisionManager] 请访问 xiaozhi.me 绑定设备');
        } else {
          print('[ProvisionManager] 设备已激活');
        }

        return provisionResponse;
      } else {
        throw Exception('配网失败: HTTP ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      print('[ProvisionManager] 配网错误: $e');
      throw Exception('配网失败: $e');
    }
  }

  /// 构建设备信息
  Future<Map<String, dynamic>> _buildDeviceInfo() async {
    final deviceInfo = DeviceInfoPlugin();
    Map<String, dynamic> board = {};
    Map<String, dynamic> application = {};

    try {
      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        board = {
          'type': 'android',
          'name': _deviceName ?? 'Android Device',
          'ssid': '',
          'rssi': '0',
          'channel': '1',
          'ip': '',
          'mac': _deviceId ?? '00:00:00:00:00:00',
        };
        application = {
          'name': 'xiaozhi-android-client',
          'version': '1.0.0',
          'compile_time': DateTime.now().toIso8601String(),
          'idf_version': 'flutter',
          'elf_sha256': '',
        };
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        board = {
          'type': 'ios',
          'name': _deviceName ?? 'iOS Device',
          'ssid': '',
          'rssi': '0',
          'channel': '1',
          'ip': '',
          'mac': _deviceId ?? '00:00:00:00:00:00',
        };
        application = {
          'name': 'xiaozhi-android-client',
          'version': '1.0.0',
          'compile_time': DateTime.now().toIso8601String(),
          'idf_version': 'flutter',
          'elf_sha256': '',
        };
      }
    } catch (e) {
      print('[ProvisionManager] 获取设备信息失败: $e');
    }

    return {
      'version': 2,
      'flash_size': 0,
      'psram_size': 0,
      'minimum_free_heap_size': 0,
      'mac_address': _deviceId ?? '00:00:00:00:00:00',
      'uuid': _clientId ?? const Uuid().v4(),
      'chip_model_name': Platform.isAndroid ? 'android' : 'ios',
      'chip_info': {
        'model': 1,
        'cores': 2,
        'revision': 0,
        'features': 0,
      },
      'application': application,
      'partition_table': [],
      'ota': {'label': 'ota_0'},
      'board': board,
    };
  }

  /// 保存配网结果
  Future<void> _saveProvisionResult(ProvisionResponse response) async {
    _serverUrl = response.websocketUrl;
    _websocketToken = response.websocketToken;
    _isProvisioned = true;

    await _prefs?.setString(_prefsServerUrl, _serverUrl ?? '');
    await _prefs?.setString(_prefsWebsocketToken, _websocketToken ?? '');
    await _prefs?.setBool(_prefsIsProvisioned, true);
    await _prefs?.setInt(_prefsLastProvisionTime, DateTime.now().millisecondsSinceEpoch);
  }

  /// 获取服务器URL（优先返回配网获取的URL，否则返回硬编码fallback）
  String getServerUrl() {
    if (_serverUrl != null && _serverUrl!.isNotEmpty) {
      return _serverUrl!;
    }
    // 返回硬编码的fallback地址
    return fallbackWebsocketUrl;
  }

  /// 获取WebSocket Token
  String? getWebsocketToken() {
    return _websocketToken;
  }

  /// 获取设备ID
  String? getDeviceId() {
    return _deviceId;
  }

  /// 获取设备名称
  String? getDeviceName() {
    return _deviceName;
  }

  /// 获取激活码（如果设备未激活）
  Future<String?> getActivationCode() async {
    // 如果还没有配网，先执行配网
    if (!_isProvisioned) {
      try {
        final response = await provisionDevice();
        return response.activationCode;
      } catch (e) {
        print('[ProvisionManager] 获取激活码失败: $e');
        return null;
      }
    }
    return null;
  }

  /// 检查设备是否已配网
  bool isProvisioned() {
    return _isProvisioned;
  }

  /// 重置配网状态（用于重新配网或切换服务器）
  Future<void> resetProvisioning() async {
    print('[ProvisionManager] 重置配网状态...');

    _serverUrl = null;
    _websocketToken = null;
    _isProvisioned = false;

    await _prefs?.remove(_prefsServerUrl);
    await _prefs?.remove(_prefsWebsocketToken);
    await _prefs?.setBool(_prefsIsProvisioned, false);
    await _prefs?.remove(_prefsLastProvisionTime);

    print('[ProvisionManager] 配网状态已重置');
  }

  /// 强制使用硬编码服务器地址（跳过配网）
  Future<void> useHardcodedServer() async {
    _serverUrl = fallbackWebsocketUrl;
    _websocketToken = null;
    _isProvisioned = true;

    await _prefs?.setString(_prefsServerUrl, _serverUrl!);
    await _prefs?.setBool(_prefsIsProvisioned, true);
    await _prefs?.setInt(_prefsLastProvisionTime, DateTime.now().millisecondsSinceEpoch);

    print('[ProvisionManager] 已切换到硬编码服务器: $_serverUrl');
  }

  /// 获取配网信息摘要（用于调试显示）
  Map<String, dynamic> getProvisionSummary() {
    return {
      'device_id': _deviceId,
      'device_name': _deviceName,
      'client_id': _clientId,
      'is_provisioned': _isProvisioned,
      'server_url': _serverUrl,
      'websocket_token': _websocketToken != null ? '***已设置***' : '未设置',
      'fallback_url': fallbackWebsocketUrl,
    };
  }
}
