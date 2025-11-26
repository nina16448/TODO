import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'home.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'dart:io';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:auto_updater/auto_updater.dart';
import 'package:system_tray/system_tray.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  WindowOptions windowOptions = const WindowOptions(
    size: Size(1000, 600),
    center: true,
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.hidden, // 隱藏原生標題列
  );
  windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  PackageInfo packageInfo = await PackageInfo.fromPlatform();
  launchAtStartup.setup(appName: packageInfo.appName, appPath: Platform.resolvedExecutable, packageName: 'dev.leanflutter.examples.launchatstartupexample');
  if (!await launchAtStartup.isEnabled()) {
    await launchAtStartup.enable();
  }
  windowManager.setPreventClose(true);
  String feedURL = 'https://nina16448.github.io/todo-update/appcast.xml';
  await autoUpdater.setFeedURL(feedURL);
  await autoUpdater.checkForUpdates();
  await autoUpdater.setScheduledCheckInterval(3600);

  final SystemTray tray = SystemTray();
  String iconPath = 'assets/images/logo.ico';
  await tray.initSystemTray(title: "ToDoToDo", iconPath: iconPath);

  // 3. 設定右鍵選單
  final Menu menu = Menu();
  await menu.buildFrom([
    MenuItemLabel(
      label: 'Show',
      onClicked: (menuItem) {
        windowManager.show();
      },
    ),
    MenuItemLabel(
      label: 'Minimize',
      onClicked: (menuItem) {
        windowManager.hide();
      },
    ),
    MenuItemLabel(
      label: 'Quit',
      onClicked: (menuItem) {
        windowManager.close();
        tray.destroy();
      },
    ),
  ]);
  await tray.setContextMenu(menu);

  tray.registerSystemTrayEventHandler((eventName) {
    switch (eventName) {
      case kSystemTrayEventClick: // 左鍵點一下
        windowManager.isVisible().then((visible) {
          if (visible) {
            windowManager.hide();
          } else {
            windowManager.show();
            windowManager.focus();
          }
        });
        break;
      case kSystemTrayEventRightClick: // 右鍵點一下
        tray.popUpContextMenu(); // 手動跳出你剛剛 set 的 menu
        break;
      default:
        break;
    }
  });

  runApp(MyApp());
}

class MyApp extends StatefulWidget {
  @override
  _MyAppState createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      key: _scaffoldKey,
      debugShowCheckedModeBanner: false,
      title: 'TototototDo!!',
      theme: ThemeData(
        textTheme: GoogleFonts.montserratTextTheme(Theme.of(context).textTheme),
        fontFamily: 'Montserrat',
        colorScheme: ColorScheme.fromSeed(seedColor: const Color.fromARGB(255, 255, 255, 255)),
        useMaterial3: true,
      ),
      onGenerateRoute: (settings) {
        final uri = Uri.parse(settings.name!);
        if (settings.name == '/') {
          return PageRouteBuilder(settings: settings, pageBuilder: (context, animation1, animation2) => const MyHomePage(), transitionDuration: const Duration(seconds: 0));
        }
        return null;
      },
    );
  }
}
