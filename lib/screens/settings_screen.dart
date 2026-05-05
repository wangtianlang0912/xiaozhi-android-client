import 'package:flutter/material.dart';
import '../providers/xiaozhi_provision_manager.dart';
import '../services/xiaozhi_websocket_manager.dart';

/// 设置页面
/// 简化版本：移除了服务器URL手动输入，使用配网自动获取
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({Key? key}) : super(key: key);

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final XiaoZhiProvisionManager _provisionManager = XiaoZhiProvisionManager();
  final XiaoZhiWebSocketManager _webSocketManager = XiaoZhiWebSocketManager();

  bool _isLoading = false;
  Map<String, dynamic> _provisionInfo = {};
  Map<String, dynamic> _connectionInfo = {};

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  /// 加载设备信息
  Future<void> _loadInfo() async {
    setState(() {
      _provisionInfo = _provisionManager.getProvisionSummary();
      _connectionInfo = _webSocketManager.getConnectionInfo();
    });
  }

  /// 显示加载对话框
  void _showLoading(String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Text(message),
          ],
        ),
      ),
    );
  }

  /// 隐藏加载对话框
  void _hideLoading() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  /// 显示消息对话框
  void _showMessage(String title, String message, {bool isError = false}) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  /// 执行配网
  Future<void> _provisionDevice() async {
    setState(() => _isLoading = true);
    _showLoading('正在配网...');

    try {
      final response = await _provisionManager.provisionDevice();
      _hideLoading();

      if (response.activationCode != null) {
        // 设备未激活，显示激活码
        _showActivationDialog(response.activationCode!, response.activationMessage ?? '');
      } else {
        // 设备已激活
        _showMessage('配网成功', '设备已激活，可以正常使用！');
      }

      // 重新连接WebSocket
      await _webSocketManager.reconnect();
      await _loadInfo();
    } catch (e) {
      _hideLoading();
      _showMessage('配网失败', e.toString(), isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  /// 显示激活码对话框
  void _showActivationDialog(String code, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('设备需要激活'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('请使用以下激活码在 xiaozhi.me 绑定设备：'),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue),
              ),
              child: Text(
                code,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 8,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _loadInfo();
            },
            child: const Text('我已绑定'),
          ),
        ],
      ),
    );
  }

  /// 重置设备
  Future<void> _resetDevice() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重置设备'),
        content: const Text('确定要重置设备吗？这将清除所有配网信息，需要重新配网。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('重置'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isLoading = true);
      _showLoading('正在重置...');

      try {
        await _webSocketManager.resetProvisioningAndReconnect();
        _hideLoading();
        _showMessage('重置成功', '设备已重置，请重新配网。');
        await _loadInfo();
      } catch (e) {
        _hideLoading();
        _showMessage('重置失败', e.toString(), isError: true);
      } finally {
        setState(() => _isLoading = false);
      }
    }
  }

  /// 使用硬编码服务器
  Future<void> _useHardcodedServer() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('使用默认服务器'),
        content: const Text('确定要使用默认服务器地址吗？这将跳过配网流程。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确定'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isLoading = true);
      _showLoading('正在切换...');

      try {
        await _webSocketManager.useHardcodedServerAndReconnect();
        _hideLoading();
        _showMessage('切换成功', '已切换到默认服务器。');
        await _loadInfo();
      } catch (e) {
        _hideLoading();
        _showMessage('切换失败', e.toString(), isError: true);
      } finally {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadInfo,
            tooltip: '刷新',
          ),
        ],
      ),
      body: ListView(
        children: [
          // 设备信息卡片
          _buildDeviceCard(),

          const Divider(),

          // 连接状态卡片
          _buildConnectionCard(),

          const Divider(),

          // 操作按钮
          _buildActionButtons(),

          const Divider(),

          // 调试信息
          _buildDebugInfo(),
        ],
      ),
    );
  }

  /// 构建设备信息卡片
  Widget _buildDeviceCard() {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.devices, color: Colors.blue),
                const SizedBox(width: 8),
                const Text(
                  '设备信息',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: (_provisionInfo['is_provisioned'] == true)
                        ? Colors.green.shade100
                        : Colors.orange.shade100,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    (_provisionInfo['is_provisioned'] == true) ? '已配网' : '未配网',
                    style: TextStyle(
                      color: (_provisionInfo['is_provisioned'] == true)
                          ? Colors.green.shade800
                          : Colors.orange.shade800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildInfoRow('设备名称', _provisionInfo['device_name']?.toString() ?? '未知'),
            _buildInfoRow('设备ID', _provisionInfo['device_id']?.toString() ?? '未知'),
            _buildInfoRow('服务器地址', _provisionInfo['server_url']?.toString() ?? '未设置'),
          ],
        ),
      ),
    );
  }

  /// 构建连接状态卡片
  Widget _buildConnectionCard() {
    final state = _connectionInfo['state']?.toString() ?? 'disconnected';
    Color stateColor;
    String stateText;

    switch (state) {
      case 'WebSocketState.connected':
        stateColor = Colors.green;
        stateText = '已连接';
        break;
      case 'WebSocketState.connecting':
        stateColor = Colors.orange;
        stateText = '连接中...';
        break;
      case 'WebSocketState.error':
        stateColor = Colors.red;
        stateText = '连接错误';
        break;
      default:
        stateColor = Colors.grey;
        stateText = '未连接';
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.wifi_tethering, color: stateColor),
                const SizedBox(width: 8),
                const Text(
                  '连接状态',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: stateColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    stateText,
                    style: TextStyle(
                      color: stateColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildInfoRow('当前服务器', _provisionManager.getServerUrl()),
            if (_connectionInfo['reconnect_attempts'] != null &&
                (_connectionInfo['reconnect_attempts'] as int) > 0)
              _buildInfoRow('重连次数', '${_connectionInfo['reconnect_attempts']}'),
          ],
        ),
      ),
    );
  }

  /// 构建操作按钮
  Widget _buildActionButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 配网按钮
          ElevatedButton.icon(
            onPressed: _isLoading ? null : _provisionDevice,
            icon: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_upload),
            label: Text(_isLoading ? '配网中...' : '开始配网'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          const SizedBox(height: 8),

          // 使用默认服务器按钮
          OutlinedButton.icon(
            onPressed: _isLoading ? null : _useHardcodedServer,
            icon: const Icon(Icons.dns),
            label: const Text('使用默认服务器'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          const SizedBox(height: 8),

          // 重置设备按钮
          OutlinedButton.icon(
            onPressed: _isLoading ? null : _resetDevice,
            icon: const Icon(Icons.restore, color: Colors.red),
            label: const Text('重置设备'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              foregroundColor: Colors.red,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建调试信息
  Widget _buildDebugInfo() {
    return ExpansionTile(
      title: const Text('调试信息'),
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '配网信息:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                const JsonEncoder.withIndent('  ').convert(_provisionInfo),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              const SizedBox(height: 16),
              const Text(
                '连接信息:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                const JsonEncoder.withIndent('  ').convert(_connectionInfo),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 构建信息行
  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
