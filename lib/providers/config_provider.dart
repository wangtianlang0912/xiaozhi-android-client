import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 配置提供者
/// 管理应用配置，注意：服务器URL现在由 XiaoZhiProvisionManager 管理
class ConfigProvider extends ChangeNotifier {
  static const String _prefsTheme = 'app_theme';
  static const String _prefsLanguage = 'app_language';
  static const String _prefsFirstRun = 'first_run';

  SharedPreferences? _prefs;

  // 配置项
  String _theme = 'system';
  String _language = 'zh-CN';
  bool _isFirstRun = true;

  // Getters
  String get theme => _theme;
  String get language => _language;
  bool get isFirstRun => _isFirstRun;

  /// 初始化配置
  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    await _loadConfig();
    print('[ConfigProvider] 配置初始化完成');
  }

  /// 加载配置
  Future<void> _loadConfig() async {
    _theme = _prefs?.getString(_prefsTheme) ?? 'system';
    _language = _prefs?.getString(_prefsLanguage) ?? 'zh-CN';
    _isFirstRun = _prefs?.getBool(_prefsFirstRun) ?? true;
    notifyListeners();
  }

  /// 设置主题
  Future<void> setTheme(String theme) async {
    _theme = theme;
    await _prefs?.setString(_prefsTheme, theme);
    notifyListeners();
  }

  /// 设置语言
  Future<void> setLanguage(String language) async {
    _language = language;
    await _prefs?.setString(_prefsLanguage, language);
    notifyListeners();
  }

  /// 标记已完成首次运行
  Future<void> markFirstRunComplete() async {
    _isFirstRun = false;
    await _prefs?.setBool(_prefsFirstRun, false);
    notifyListeners();
  }

  /// 重置所有配置
  Future<void> resetConfig() async {
    _theme = 'system';
    _language = 'zh-CN';
    _isFirstRun = true;

    await _prefs?.remove(_prefsTheme);
    await _prefs?.remove(_prefsLanguage);
    await _prefs?.remove(_prefsFirstRun);

    notifyListeners();
  }
}
