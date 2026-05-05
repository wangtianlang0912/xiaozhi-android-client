# 小智AI Android 客户端 - 配网功能实现文档

## 概述

本项目实现了与小智固件端兼容的设备配网（Provisioning）功能，使 Android 客户端能够：

1. 自动向配网服务器注册设备
2. 获取 WebSocket 服务器地址和认证令牌
3. 支持设备激活流程
4. 提供服务器地址的 fallback 机制

## 核心组件

### 1. XiaoZhiProvisionManager（配网管理器）

**文件**: `lib/providers/xiaozhi_provision_manager.dart`

负责设备注册、服务器 URL 管理和本地数据持久化。

#### 主要功能：
- 设备唯一 ID 生成（基于设备硬件信息）
- 向 OTA 服务器发送配网请求
- 解析配网响应（WebSocket URL、Token、激活码等）
- 本地数据持久化（SharedPreferences）

#### 硬编码配置：
```dart
// 默认OTA服务器地址
static const String defaultOtaUrl = 'https://api.tenclass.net/xiaozhi/ota/';

// 备用WebSocket服务器地址
static const String fallbackWebsocketUrl = 'wss://api.tenclass.net/xiaozhi/v1/';
```

#### 关键方法：
- `initialize()` - 初始化配网管理器
- `provisionDevice()` - 执行设备配网
- `getServerUrl()` - 获取服务器 URL（优先配网结果，fallback 到硬编码）
- `resetProvisioning()` - 重置配网状态
- `useHardcodedServer()` - 强制使用硬编码服务器

### 2. XiaoZhiWebSocketManager（WebSocket 管理器）

**文件**: `lib/services/xiaozhi_websocket_manager.dart`

管理 WebSocket 连接，使用配网管理器提供的服务器地址。

#### 主要功能：
- 自动获取配网服务器 URL
- WebSocket 连接管理（连接、断开、重连）
- 心跳保活机制
- 消息收发

#### 关键方法：
- `initialize()` - 初始化并设置回调
- `connect()` - 连接到配网获取的服务器
- `sendMessage()` - 发送消息
- `resetProvisioningAndReconnect()` - 重置配网并重新连接
- `useHardcodedServerAndReconnect()` - 使用硬编码服务器并重连

### 3. SettingsScreen（设置界面）

**文件**: `lib/screens/settings_screen.dart`

简化的设置界面，移除了手动输入服务器 URL 的功能。

#### 主要功能：
- 显示设备信息和配网状态
- 显示连接状态
- **开始配网**按钮 - 执行设备配网
- **使用默认服务器**按钮 - 跳过配网使用硬编码地址
- **重置设备**按钮 - 清除配网信息

## 配网流程

```
┌─────────────────┐
│   启动应用       │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│ 初始化配网管理器  │
│  - 加载本地配置   │
│  - 生成设备ID    │
└────────┬────────┘
         │
         ▼
┌─────────────────┐     已配网    ┌─────────────────┐
│ 检查配网状态？   │ ───────────▶ │  连接到服务器    │
└────────┬────────┘              └─────────────────┘
         │ 未配网
         ▼
┌─────────────────┐
│  显示设置页面    │
│ 提示用户进行配网 │
└────────┬────────┘
         │
    ┌────┴────┐
    ▼         ▼
┌────────┐  ┌─────────────────┐
│开始配网 │  │ 使用默认服务器   │
└───┬────┘  └────────┬────────┘
    │                │
    ▼                ▼
┌─────────────────────────────┐
│  发送配网请求到 OTA 服务器   │
│  POST /xiaozhi/ota/         │
│  Headers:                   │
│   - Device-Id               │
│   - Client-Id               │
│   - Activation-Version: 1   │
└─────────────┬───────────────┘
              │
              ▼
┌─────────────────────────────┐
│      解析配网响应            │
│  - websocket.url            │
│  - websocket.token          │
│  - activation.code (如未激活)│
└─────────────┬───────────────┘
              │
      ┌───────┴───────┐
      ▼               ▼
┌─────────────┐  ┌─────────────────┐
│   已激活     │  │ 显示激活码       │
│ 保存配置     │  │ 提示用户绑定设备  │
└──────┬──────┘  └────────┬────────┘
       │                   │
       └─────────┬─────────┘
                 ▼
        ┌─────────────────┐
        │  连接到WebSocket │
        │  服务器          │
        └─────────────────┘
```

## 与小智固件端的兼容性

本实现参考了小智 ESP32 固件的配网协议：

### OTA 请求头：
```http
POST https://api.tenclass.net/xiaozhi/ota/
Content-Type: application/json
Activation-Version: 1
Device-Id: XX:XX:XX:XX:XX:XX
Client-Id: xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
User-Agent: XiaoZhi-Android/1.0.0
```

### 请求体：
```json
{
  "version": 2,
  "mac_address": "XX:XX:XX:XX:XX:XX",
  "uuid": "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx",
  "chip_model_name": "android",
  "application": {
    "name": "xiaozhi-android-client",
    "version": "1.0.0"
  },
  "board": {
    "type": "android",
    "name": "Device Name",
    "mac": "XX:XX:XX:XX:XX:XX"
  }
}
```

### 响应格式：
```json
{
  "websocket": {
    "url": "wss://api.tenclass.net/xiaozhi/v1/",
    "token": "xxx"
  },
  "activation": {
    "code": "539000",
    "message": "xiaozhi.me\n539000"
  }
}
```

## 使用说明

### 首次使用：

1. 打开应用
2. 进入"设置"页面
3. 点击"开始配网"按钮
4. 等待配网完成
5. 如果显示激活码，访问 https://xiaozhi.me 绑定设备
6. 返回应用，自动连接到服务器

### 切换服务器：

- 点击"使用默认服务器"可跳过配网，直接使用硬编码地址
- 点击"重置设备"可清除配网信息，重新配网

### Fallback 机制：

当配网失败时，应用会自动使用硬编码的服务器地址：
```
wss://api.tenclass.net/xiaozhi/v1/
```

## 依赖库

```yaml
dependencies:
  provider: ^6.1.1
  shared_preferences: ^2.2.2
  web_socket_channel: ^2.4.0
  http: ^1.1.0
  device_info_plus: ^9.1.2
  uuid: ^4.2.2
```

## 集成到现有项目

1. 复制以下文件到项目：
   - `lib/providers/xiaozhi_provision_manager.dart`
   - `lib/services/xiaozhi_websocket_manager.dart`
   - `lib/screens/settings_screen.dart`（或根据需求修改）

2. 添加依赖到 `pubspec.yaml`

3. 在 `main.dart` 中初始化：
```dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final provisionManager = XiaoZhiProvisionManager();
  await provisionManager.initialize();

  final webSocketManager = XiaoZhiWebSocketManager();
  await webSocketManager.initialize();

  // 自动连接
  if (provisionManager.isProvisioned()) {
    await webSocketManager.connect();
  }

  runApp(MyApp());
}
```

## 注意事项

1. **设备ID**：基于设备硬件信息生成，卸载重装后保持不变（除非清除应用数据）
2. **激活码**：每个设备只需要激活一次，激活后服务器不再返回激活码
3. **网络权限**：需要互联网权限访问配网服务器
4. **Fallback**：当配网服务器不可用时，会自动使用硬编码地址

## 自定义配置

如需使用自定义 OTA 服务器，修改 `xiaozhi_provision_manager.dart`：

```dart
// 修改默认OTA服务器地址
static const String defaultOtaUrl = 'https://your-ota-server.com/ota/';

// 修改备用WebSocket服务器地址
static const String fallbackWebsocketUrl = 'wss://your-server.com/xiaozhi/v1/';
```

或在调用时传入自定义地址：
```dart
await provisionManager.provisionDevice(
  customOtaUrl: 'https://your-server.com/ota/',
);
```
