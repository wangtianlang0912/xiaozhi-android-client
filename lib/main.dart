import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/config_provider.dart';
import 'providers/xiaozhi_provision_manager.dart';
import 'services/xiaozhi_websocket_manager.dart';
import 'screens/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 初始化配置
  final configProvider = ConfigProvider();
  await configProvider.initialize();

  // 初始化配网管理器
  final provisionManager = XiaoZhiProvisionManager();
  await provisionManager.initialize();

  // 初始化 WebSocket 管理器
  final webSocketManager = XiaoZhiWebSocketManager();
  await webSocketManager.initialize(
    onMessage: (message) {
      print('[Main] 收到消息: $message');
    },
    onStateChanged: (state) {
      print('[Main] WebSocket状态: $state');
    },
  );

  // 自动连接（如果已配网）
  if (provisionManager.isProvisioned()) {
    await webSocketManager.connect();
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => configProvider),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '小智AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  final List<Widget> _screens = [
    const ChatScreen(),
    const SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: '对话',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '设置',
          ),
        ],
      ),
    );
  }
}

/// 对话页面占位符
class ChatScreen extends StatelessWidget {
  const ChatScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final webSocketManager = XiaoZhiWebSocketManager();
    final provisionManager = XiaoZhiProvisionManager();

    return Scaffold(
      appBar: AppBar(
        title: const Text('小智AI'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              await webSocketManager.reconnect();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('重新连接中...')),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              webSocketManager.isConnected()
                  ? Icons.check_circle
                  : Icons.error_outline,
              size: 64,
              color: webSocketManager.isConnected() ? Colors.green : Colors.red,
            ),
            const SizedBox(height: 16),
            Text(
              webSocketManager.isConnected() ? '已连接到服务器' : '未连接',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              '设备: ${provisionManager.getDeviceName() ?? "未知"}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            Text(
              '服务器: ${provisionManager.getServerUrl()}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 32),
            if (!provisionManager.isProvisioned())
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SettingsScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.settings),
                label: const Text('前往设置配网'),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          // 发送测试消息
          if (webSocketManager.isConnected()) {
            webSocketManager.sendText('你好，小智！');
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('已发送测试消息')),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('未连接到服务器')),
            );
          }
        },
        child: const Icon(Icons.mic),
      ),
    );
  }
}
