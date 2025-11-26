import 'dart:convert';
import 'dart:io';
import 'package:process_run/shell.dart';
import 'package:path/path.dart' as p;

Future<void> main() async {
  print('[Watchdog] 啟動 watchdog…');

  // 1. 取得 LocalAppData\ToDoToDo 資料夾
  final localAppData = Platform.environment['LOCALAPPDATA'];
  if (localAppData == null) {
    print('[Watchdog] 無法取得 LOCALAPPDATA');
    return;
  }
  final appDir = Directory(p.join(localAppData, 'ToDoToDo'));
  if (!appDir.existsSync()) {
    // 如果資料夾不存在，就直接檢查（UI 端會先幫你建立）
    print('[Watchdog] 找不到設定資料夾 ${appDir.path}，直接執行檢查');
  }

  // 2. 以同一路徑建立設定檔路徑
  final configPath = p.join(appDir.path, 'watchdog_config.json');
  final configFile = File(configPath);

  // 預設要檢查
  var shouldCheck = true;

  if (configFile.existsSync()) {
    // 設定檔存在才做 enabled/cooldown 判斷
    Map<String, dynamic> config;
    try {
      config = jsonDecode(configFile.readAsStringSync());
    } catch (e) {
      print('[Watchdog] 解析設定檔失敗，仍進行檢查：$e');
      config = {};
    }

    final enabled = config['enabled'] ?? true;
    final cooldownStr = config['cooldown_until'] as String?;
    final now = DateTime.now();

    if (enabled == false && cooldownStr != null) {
      final cooldownTime = DateTime.tryParse(cooldownStr);
      if (cooldownTime != null && now.isBefore(cooldownTime)) {
        shouldCheck = false;
      }
    }
  } else {
    print('[Watchdog] 找不到設定檔，正常檢查與重啟流程');
  }

  if (shouldCheck) {
    await _launchMainIfNotRunning();
  } else {
    print('[Watchdog] 在冷卻期間，跳過本次檢查');
  }
}

Future<void> _launchMainIfNotRunning() async {
  final shell = Shell();
  final results = await shell.run('tasklist');
  final output = results.map((r) => r.stdout).join('\n');

  if (output.contains('totodo.exe')) {
    print('[Watchdog] totodo.exe 仍在執行');
  } else {
    print('[Watchdog] 未偵測到 totodo.exe，重新啟動中…');
    await shell.run(r'"C:\Program Files\ToDoToDo\totodo.exe"');
  }
}
