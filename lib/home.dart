import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/cupertino.dart';
import 'package:window_manager/window_manager.dart';
import 'package:material_dialogs/material_dialogs.dart';
import 'package:material_dialogs/widgets/buttons/icon_button.dart';
import 'package:material_dialogs/widgets/buttons/icon_outline_button.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:totodo/API.dart';
import 'package:confetti/confetti.dart';
import 'package:custom_refresh_indicator/custom_refresh_indicator.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:system_tray/system_tray.dart';
import 'package:intl/intl.dart';

bool conn = false;

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});
  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> with WindowListener {
  Timer? _reappearTimer;
  late ConfettiController _confettiController;
  final ScrollController _scrollController = ScrollController();
  bool _isPinned = false;
  List<DLGroup> dlList = [];

  Future<void> _checkSectionComplete(TodoSection section) async {
    final isAllDone = section.items.every((item) => item.isDone);
    if (isAllDone && section.proof == null) {
      final proof = await _showProofDialog(section.proof);
      if (proof != null) {
        setState(() => section.proof = proof);
        final taskId = section.items.first.id;
        await ApiService.submitProof(taskId, proof);
      } else {
        // 使用者按了取消 → 撤銷全部勾選
        setState(() {
          for (final item in section.items) {
            item.isDone = false;
          }
        });
      }
    }
  }

  Widget buildStyledExpansionTile({required String title, required List<Widget> children, Widget? trailing, bool initiallyExpanded = true, Color? color}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.15), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Theme(
        data: ThemeData().copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          collapsedBackgroundColor: Colors.transparent,
          backgroundColor: Colors.transparent,
          initiallyExpanded: initiallyExpanded,
          title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          trailing: trailing,
          childrenPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          children: children,
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _loadTasks();
    windowManager.setPreventClose(false);
    _confettiController = ConfettiController(duration: const Duration(milliseconds: 300)); // 噴一下就收
    windowManager.show();
    _loadAndCheckTasks();
  }

  Future<void> _loadAndCheckTasks() async {
    // 1. 先撈資料
    final list = await ApiService.fetchTasks();
    if (!mounted) return;
    setState(() => dlList = list);

    // 2. delay 到畫面 build 完，才能呼 showDialog
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAllCompleted();
    });
  }

  void _checkAllCompleted() {
    final now = DateTime.now();
    // 只看「過期」的那幾組
    for (final dl in dlList.where((g) => g.dueDate.isBefore(now))) {
      for (final section in dl.sections) {
        // 如果這個 section 有任何 item 還沒打勾，就跳對話框
        if (section.items.any((item) => !item.isDone)) {
          _showUnfinishedReasonDialog(dl, section);
          return; // 只跳一次
        }
      }
    }
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _confettiController.dispose();
    _reappearTimer?.cancel();
    super.dispose();
  }

  void _togglePin() async {
    _isPinned = !_isPinned;
    await windowManager.setAlwaysOnTop(_isPinned);
    setState(() {});
  }

  Future<void> _loadTasks() async {
    try {
      final tasks = await ApiService.fetchTasks();
      setState(() {
        dlList = tasks;
      });
    } catch (e) {
      print("載入任務失敗：$e");
    }
  }

  Future<void> _hideAndScheduleReappear() async {
    // 先隱藏視窗
    windowManager.hide();

    // 如果之前有排過，就先取消
    _reappearTimer?.cancel();

    final baseDir = await getApplicationSupportDirectory();
    final appDir = Directory(p.join(baseDir.path, 'ToDoToDo'));
    if (!appDir.existsSync()) {
      appDir.createSync(recursive: true);
    }
    final filePath = p.join(appDir.path, 'watchdog_config.json');
    final configFile = File(filePath);
    if (await configFile.exists()) {
      _hideAndScheduleReappear();
      return;
    }
    // 10 分鐘後再叫回來
    _reappearTimer = Timer(const Duration(minutes: 1), () async {
      await windowManager.show();
      await windowManager.focus();
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const MyHomePage()), // 或是你這一頁的 widget
      );
      _reappearTimer = null; // 用完就清掉
    });
  }

  @override
  Widget build(BuildContext context) {
    Size screenSize = MediaQuery.of(context).size;
    double width = screenSize.width; // 獲取視窗寬度
    double height = screenSize.height; // 獲取視窗高度
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: SpeedDial(
        shape: const CircleBorder(),
        icon: Icons.menu,
        activeIcon: Icons.close,
        backgroundColor: const Color.fromARGB(255, 144, 177, 206),
        foregroundColor: Colors.white,
        activeBackgroundColor: Colors.red,
        activeForegroundColor: Colors.white,
        spacing: 10,
        spaceBetweenChildren: 10,
        children: [
          SpeedDialChild(child: const Icon(Icons.add, color: Color.fromARGB(255, 40, 67, 90)), label: '添加工作', onTap: () => _showAddTaskDialog(), shape: const CircleBorder()),
          SpeedDialChild(child: const Icon(Icons.schedule, color: Color.fromARGB(255, 40, 67, 90)), label: '休息時間', onTap: () => gametime(context), shape: const CircleBorder()),
          SpeedDialChild(
            child: const Icon(Icons.replay, color: Color.fromARGB(255, 40, 67, 90)),
            label: '更新清單',
            onTap: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const MyHomePage()), // 或是你這一頁的 widget
              );
            },
            shape: const CircleBorder(),
          ),
        ],
      ),
      backgroundColor: Color.fromARGB(255, 255, 255, 255),
      body: Column(
        children: [
          WindowTitleBarBox(
            child: PreferredSize(
              preferredSize: const Size.fromHeight(40),
              child: Container(
                color: const Color.fromARGB(255, 233, 233, 233),
                height: 70,
                child: Row(
                  children: [
                    Expanded(
                      child: MoveWindow(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(width: 130),
                            const Text("趕快做事好嗎😩😩", style: TextStyle(fontFamily: 'GenJyuu', fontWeight: FontWeight.w500, color: Colors.black, fontSize: 20.0, height: 1)),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(_isPinned ? Icons.push_pin : Icons.push_pin_outlined, size: 15, color: const Color.fromARGB(255, 124, 114, 45)),
                      tooltip: _isPinned ? '取消釘選' : '釘選視窗',
                      onPressed: _togglePin,
                    ),
                    MinimizeWindowButton(),
                    CloseWindowButton(
                      onPressed: () {
                        isclose();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ListView.builder(
                    itemCount: dlList.length,
                    itemBuilder: (context, dlIndex) {
                      final dl = dlList[dlIndex];
                      final isExpired = dl.dueDate.isBefore(DateTime.now());
                      return buildStyledExpansionTile(
                        initiallyExpanded: !isExpired,
                        title: "📅期限： ${DateFormat('yyyy-MM-dd HH:mm').format(dl.dueDate.toLocal())}",
                        color: isExpired ? const Color.fromARGB(255, 233, 255, 227) : const Color.fromARGB(255, 255, 255, 255),
                        trailing: isExpired ? Icon(Icons.check, color: Color.fromARGB(255, 83, 190, 92)) : null,
                        children:
                            dl.sections.map((section) {
                              return buildStyledExpansionTile(
                                initiallyExpanded: section.proof == null,
                                title: section.title,
                                trailing:
                                    section.proof != null
                                        ? IconButton(
                                          icon: const Icon(Icons.edit, color: Color.fromARGB(255, 83, 190, 92)),
                                          onPressed: () async {
                                            final newProof = await _showProofDialog(section.proof);
                                            if (!mounted) return;
                                            setState(() => section.proof = newProof);
                                          },
                                        )
                                        : null,
                                children:
                                    section.items.map((item) {
                                      return CheckboxListTile(
                                        contentPadding: EdgeInsets.zero,
                                        title: SelectableText(
                                          // 把字串裡的 '\n' 轉成真正換行
                                          item.title.replaceAll(r'\n', '\n'),
                                          showCursor: true,
                                          // 改用 contextMenuBuilder 自訂選單
                                          contextMenuBuilder: (BuildContext context, EditableTextState editableTextState) {
                                            return AdaptiveTextSelectionToolbar.buttonItems(
                                              anchors: editableTextState.contextMenuAnchors,
                                              buttonItems: [
                                                ContextMenuButtonItem(
                                                  onPressed: () {
                                                    // 複製選取的文字
                                                    editableTextState.copySelection(SelectionChangedCause.toolbar);
                                                    Navigator.of(context).pop();
                                                  },
                                                  label: '複製',
                                                ),
                                                ContextMenuButtonItem(
                                                  onPressed: () {
                                                    // 全選所有文字
                                                    editableTextState.selectAll(SelectionChangedCause.toolbar);
                                                    Navigator.of(context).pop();
                                                  },
                                                  label: '全選',
                                                ),
                                              ],
                                            );
                                          },
                                          // 如果想要限制可選行數、字體樣式，都可像 Text 一樣加參數：
                                          // style: TextStyle(fontSize: 16),
                                          // maxLines: null,
                                        ),
                                        value: item.isDone,
                                        onChanged: (val) async {
                                          final newDone = val ?? false;

                                          // 1. 保險起見：Widget 還在樹上才更新
                                          if (!mounted) return;
                                          setState(() {
                                            item.isDone = newDone;
                                          });

                                          try {
                                            // 2. 呼叫後端更新狀態
                                            if (newDone) {
                                              await ApiService.submitProof(item.id, section.proof ?? '');
                                            } else {
                                              await ApiService.submitReason(item.id, section.unfinishedReason ?? '');
                                            }

                                            // 3. 成功後再做後續處理
                                            if (!mounted) return;
                                            if (newDone) _confettiController.play();
                                            _checkSectionComplete(section);
                                          } catch (e) {
                                            // 4. 失敗回滾並提示
                                            if (!mounted) return;
                                            setState(() {
                                              item.isDone = !newDone;
                                            });
                                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('更新狀態失敗：$e')));
                                          }
                                        },
                                      );
                                    }).toList(),
                              );
                            }).toList(),
                      );
                    },
                  ),
                ),

                Positioned.fill(
                  child: Align(
                    alignment: Alignment.center,
                    child: ConfettiWidget(
                      confettiController: _confettiController,
                      blastDirection: -pi / 2, // 上噴
                      maxBlastForce: 10,
                      minBlastForce: 5,
                      emissionFrequency: 0.5,
                      numberOfParticles: 10,
                      gravity: 0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // @override
  // void onWindowBlur() async {
  //   _hideAndScheduleReappear();
  // }

  void isclose() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        final dialogWidth = MediaQuery.of(context).size.width * 0.45;
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: dialogWidth,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 16),
                Text("你確定真的要關掉嗎？:(", style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w500, color: Color.fromARGB(255, 0, 0, 0), fontSize: 20.0)),
                const SizedBox(height: 20),
                Text("你確定真的真的要關掉這個這麼有用的APP嗎...?", style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w300, color: Color.fromARGB(255, 0, 0, 0), fontSize: 16.0)),
                Container(
                  width: dialogWidth,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: dialogWidth * 0.3,
                        child: IconsOutlineButton(
                          onPressed: () {
                            Navigator.pop(context);
                          },
                          text: '再努力一下',
                          iconData: Icons.bolt,
                          textStyle: TextStyle(color: Colors.grey),
                          iconColor: const Color.fromARGB(255, 140, 169, 185),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Container(
                        width: dialogWidth * 0.3,
                        child: IconsButton(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                          onPressed: () async {
                            Navigator.pop(context);
                            againClose();
                          },
                          text: "關掉",
                          iconData: Icons.cancel,
                          color: Colors.red,
                          textStyle: TextStyle(color: Colors.white),
                          iconColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void againClose() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        final dialogWidth = MediaQuery.of(context).size.width * 0.45;
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: dialogWidth,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 16),
                Text("等等 你先別打開遊戲:)", style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w500, color: Color.fromARGB(255, 0, 0, 0), fontSize: 20.0)),
                const SizedBox(height: 20),
                Text(
                  "我才不會幫你做關掉的功能呢^^，但也不要用工作管理員關謝謝，我會學Adobe那樣一直打開的:D",
                  style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w300, color: Color.fromARGB(255, 0, 0, 0), fontSize: 16.0),
                ),
                Container(
                  width: dialogWidth,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: dialogWidth * 0.4,
                        child: IconsButton(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                          onPressed: () async {
                            Navigator.pop(context);
                            // windowManager.minimize();
                            // windowManager.destroy();
                            windowManager.hide();
                            _hideAndScheduleReappear();
                          },
                          text: "好的乖乖繼續努力吧:D",
                          iconData: Icons.bolt,
                          color: const Color.fromARGB(255, 54, 104, 124),
                          textStyle: TextStyle(color: Colors.white),
                          iconColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<String?> _showProofDialog(String? existingProof) {
    final controller = TextEditingController(text: existingProof);
    bool canSubmit = controller.text.trim().isNotEmpty;

    return showDialog<String>(
      context: context,
      builder: (BuildContext context) {
        final dialogWidth = MediaQuery.of(context).size.width * 0.45;
        return StatefulBuilder(
          builder: (context, setState) {
            controller.addListener(() {
              setState(() {
                canSubmit = controller.text.trim().isNotEmpty;
              });
            });

            return Dialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                width: dialogWidth,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 16),
                    Text("完成證明:)", style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w500, color: Color.fromARGB(255, 0, 0, 0), fontSize: 20.0)),
                    const SizedBox(height: 20),
                    Text("請提供一下你的成果\n像是HackMD的網址或是痾描述一下", style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w300, color: Color.fromARGB(255, 0, 0, 0), fontSize: 16.0)),
                    TextField(controller: controller, decoration: const InputDecoration(hintText: '輸入網址或文字說明')),
                    Container(
                      width: dialogWidth,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: dialogWidth * 0.3,
                            child: IconsOutlineButton(
                              onPressed: () {
                                Navigator.pop(context);
                              },
                              text: '還沒完成',
                              iconData: Icons.cancel,
                              textStyle: TextStyle(color: Colors.grey),
                              iconColor: const Color.fromARGB(255, 140, 169, 185),
                            ),
                          ),
                          const SizedBox(width: 20),
                          Container(
                            width: dialogWidth * 0.3,
                            child: IconsButton(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                              onPressed: canSubmit ? () => Navigator.pop(context, controller.text) : () {},
                              text: "提交！",
                              iconData: Icons.cancel,
                              color: canSubmit ? Colors.red : Colors.grey,
                              textStyle: TextStyle(color: Colors.white),
                              iconColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showUnfinishedReasonDialog(DLGroup dl, TodoSection section) async {
    await windowManager.show();
    await windowManager.focus();
    await windowManager.setAlwaysOnTop(true);

    await Future.delayed(const Duration(seconds: 1));
    await windowManager.setAlwaysOnTop(false);

    final controller = TextEditingController();
    bool canSubmit = controller.text.trim().isNotEmpty;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        final dialogWidth = MediaQuery.of(context).size.width * 0.45;
        return StatefulBuilder(
          builder: (context, setState) {
            controller.addListener(() {
              setState(() {
                canSubmit = controller.text.trim().isNotEmpty;
              });
            });
            return Dialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                width: dialogWidth,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 16),
                    Text(
                      "⏰ ${DateFormat('yyyy-MM-dd HH:mm').format(dl.dueDate.toLocal())}｜${section.title} 未完成:(",
                      style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w500, color: Color.fromARGB(255, 0, 0, 0), fontSize: 20.0),
                    ),
                    const SizedBox(height: 20),
                    TextField(controller: controller, decoration: const InputDecoration(hintText: '來 給你解釋一下')),
                    Container(
                      width: dialogWidth,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: dialogWidth * 0.3,
                            child: IconsButton(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                              onPressed:
                                  canSubmit
                                      ? () async {
                                        final reason = controller.text;
                                        final taskId = section.items.first.id;
                                        print("1");

                                        await ApiService.submitReason(taskId, reason);
                                        print("2");
                                        setState(() {
                                          section.unfinishedReason = reason;
                                        });
                                        print("3");
                                        Navigator.pop(context);
                                      }
                                      : () {},
                              text: "送出原因",
                              iconData: Icons.cancel,
                              color: canSubmit ? Colors.red : Colors.grey,
                              textStyle: TextStyle(color: Colors.white),
                              iconColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showAddTaskDialog() async {
    final titleController = TextEditingController();
    final categoryController = TextEditingController();
    DateTime? dueDate;
    bool canSubmit = false;

    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        final dialogWidth = MediaQuery.of(context).size.width * 0.5;
        return StatefulBuilder(
          builder: (context, setState) {
            void updateSubmitStatus() {
              canSubmit = titleController.text.trim().isNotEmpty && categoryController.text.trim().isNotEmpty && dueDate != null;
            }

            return Dialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                width: dialogWidth,
                padding: const EdgeInsets.all(24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("新增自訂任務", style: TextStyle(fontFamily: 'GenJyuu', fontWeight: FontWeight.w600, fontSize: 20)),
                      const SizedBox(height: 20),
                      TextField(controller: titleController, decoration: const InputDecoration(labelText: '大分類'), onChanged: (_) => setState(updateSubmitStatus)),
                      TextField(controller: categoryController, decoration: const InputDecoration(labelText: '細項'), onChanged: (_) => setState(updateSubmitStatus)),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Text(dueDate != null ? DateFormat('yyyy-MM-dd HH:mm').format(dueDate!.toLocal()) : '尚未選擇期限'),
                          const SizedBox(width: 20),
                          Container(
                            width: dialogWidth * 0.3,
                            child: IconsButton(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                              onPressed: () async {
                                // 1. 選日期
                                final pickedDate = await showDatePicker(context: context, initialDate: dueDate ?? DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime(2100));
                                if (pickedDate == null) return;

                                // 2. 選時間
                                final pickedTime = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(dueDate ?? DateTime.now()));
                                if (pickedTime == null) return;

                                // 3. 組成新的 DateTime
                                final newDue = DateTime(pickedDate.year, pickedDate.month, pickedDate.day, pickedTime.hour, pickedTime.minute);

                                setState(() {
                                  dueDate = newDue;
                                  updateSubmitStatus();
                                });
                              },
                              text: "選擇日期",
                              color: const Color.fromARGB(255, 60, 85, 122),
                              iconData: Icons.event,
                              textStyle: TextStyle(color: Colors.white),
                              iconColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 30),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: dialogWidth * 0.3,
                            child: IconsOutlineButton(
                              onPressed: () {
                                Navigator.pop(context);
                              },
                              text: '取消',
                              iconData: Icons.cancel,
                              textStyle: TextStyle(color: Colors.grey),
                              iconColor: const Color.fromARGB(255, 174, 175, 175),
                            ),
                          ),
                          const SizedBox(width: 20),
                          const SizedBox(width: 20),
                          Container(
                            width: dialogWidth * 0.3,
                            child: IconsButton(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                              onPressed:
                                  canSubmit
                                      ? () async {
                                        final newTask = DLGroup(
                                          dueDate: dueDate!,
                                          sections: [
                                            TodoSection(
                                              title: titleController.text.trim(),
                                              items: [TodoItem(id: DateTime.now().millisecondsSinceEpoch, title: categoryController.text.trim(), isDone: false)],
                                            ),
                                          ],
                                        );
                                        setState() {
                                          dlList.add(newTask); // 加入本地清單
                                        }

                                        await ApiService.submitTask(titleController.text.trim(), categoryController.text.trim(), dueDate!);
                                        Navigator.pop(context);
                                      }
                                      : () {},
                              text: "新增",
                              iconData: Icons.add,
                              color: canSubmit ? const Color.fromARGB(255, 38, 136, 59) : Colors.grey,
                              textStyle: TextStyle(color: Colors.white),
                              iconColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void setting() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        final dialogWidth = MediaQuery.of(context).size.width * 0.45;
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: dialogWidth,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 16),
                Text("之後會更新:D", style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w500, color: Color.fromARGB(255, 0, 0, 0), fontSize: 20.0)),
                const SizedBox(height: 20),
                Container(
                  width: dialogWidth,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: dialogWidth * 0.4,
                        child: IconsButton(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                          onPressed: () async {
                            Navigator.pop(context);
                          },
                          text: "關閉",
                          iconData: Icons.cancel,
                          color: const Color.fromARGB(255, 124, 54, 54),
                          textStyle: TextStyle(color: Colors.white),
                          iconColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> disableWatchdogTemporarily(Duration duration) async {
    final configFile = File('watchdog_config.json');
    final cooldownTime = DateTime.now().add(duration);

    final config = {"enabled": false, "cooldown_until": cooldownTime.toIso8601String()};

    await configFile.writeAsString(jsonEncode(config));
  }

  Future<void> gametime(BuildContext context) async {
    final baseDir = await getApplicationSupportDirectory();
    final appDir = Directory(p.join(baseDir.path, 'ToDoToDo'));
    if (!appDir.existsSync()) {
      appDir.createSync(recursive: true);
    }
    final filePath = p.join(appDir.path, 'watchdog_config.json');
    final configFile = File(filePath);
    if (await configFile.exists()) {
      final content = await configFile.readAsString();
      final config = jsonDecode(content);
      if (config['enabled'] == false && config['cooldown_until'] != null) {
        final until = DateTime.parse(config['cooldown_until']);
        final now = DateTime.now();
        if (now.isBefore(until)) {
          final diff = until.difference(now);
          final mins = diff.inMinutes % 60;
          final hrs = diff.inHours;
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (BuildContext context) {
              final dialogWidth = MediaQuery.of(context).size.width * 0.45;
              return Dialog(
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Container(
                  width: dialogWidth,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 16),
                      Text("正在休息中", style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w500, color: Color.fromARGB(255, 0, 0, 0), fontSize: 20.0)),
                      const SizedBox(height: 20),
                      Text("剩餘 ${hrs} 小時 ${mins} 分鐘", style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w300, color: Color.fromARGB(255, 0, 0, 0), fontSize: 16.0)),
                      Container(
                        width: dialogWidth,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: dialogWidth * 0.3,
                              child: IconsButton(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                                onPressed: () async {
                                  final baseDir = await getApplicationSupportDirectory();
                                  final appDir = Directory(p.join(baseDir.path, 'ToDoToDo'));
                                  if (!appDir.existsSync()) {
                                    appDir.createSync(recursive: true);
                                  }
                                  final filePath = p.join(appDir.path, 'watchdog_config.json');
                                  final configFile = File(filePath);
                                  if (await configFile.exists()) {
                                    await configFile.delete(); // 刪除設定檔
                                  }
                                  Navigator.pop(context); // 關閉 Dialog
                                },
                                text: "取消休息",
                                iconData: Icons.cancel,
                                color: Color.fromARGB(255, 124, 54, 54),
                                textStyle: TextStyle(color: Colors.white),
                                iconColor: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 20),
                            Container(
                              width: dialogWidth * 0.3,
                              child: IconsButton(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                                onPressed: () async {
                                  Navigator.pop(context);
                                },
                                text: "好的繼續",
                                iconData: Icons.check,
                                color: Color.fromARGB(255, 54, 124, 61),
                                textStyle: TextStyle(color: Colors.white),
                                iconColor: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
          return;
        }
      }
    }

    int selectedHour = 0;
    int selectedMinute = 0;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        final dialogWidth = MediaQuery.of(context).size.width * 0.45;
        return StatefulBuilder(
          builder: (context, setState) {
            return Dialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                width: dialogWidth,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 16),
                    Text("休息時間設定", style: TextStyle(fontFamily: 'GenJyuu', height: 1, fontWeight: FontWeight.w500, color: Color.fromARGB(255, 0, 0, 0), fontSize: 20.0)),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        DropdownButton<int>(
                          value: selectedHour,
                          items: List.generate(7, (i) => DropdownMenuItem(value: i, child: Text("$i 小時"))),
                          onChanged: (val) => setState(() => selectedHour = val!),
                        ),
                        const SizedBox(width: 16),
                        DropdownButton<int>(
                          value: selectedMinute,
                          items: List.generate(12, (i) => DropdownMenuItem(value: i * 5, child: Text("${i * 5} 分"))),
                          onChanged: (val) => setState(() => selectedMinute = val!),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Container(
                          width: dialogWidth * 0.3,
                          child: IconsButton(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                            onPressed: () => Navigator.pop(context),
                            text: "取消",
                            iconData: Icons.cancel,
                            color: Color.fromARGB(255, 124, 54, 54),
                            textStyle: TextStyle(color: Colors.white),
                            iconColor: Colors.white,
                          ),
                        ),
                        Container(
                          width: dialogWidth * 0.3,
                          child: IconsButton(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                            onPressed: () async {
                              // 1. 取得 LocalAppData\ToDoToDo 路徑
                              final baseDir = await getApplicationSupportDirectory();
                              final appDir = Directory(p.join(baseDir.path, 'ToDoToDo'));
                              if (!appDir.existsSync()) {
                                appDir.createSync(recursive: true);
                              }

                              // 2. 寫 JSON
                              final until = DateTime.now().add(Duration(hours: selectedHour, minutes: selectedMinute));
                              final config = {"enabled": false, "cooldown_until": until.toIso8601String()};
                              final filePath = p.join(appDir.path, 'watchdog_config.json');
                              await File(filePath).writeAsString(jsonEncode(config));

                              Navigator.pop(context);
                            },
                            text: "確定",
                            iconData: Icons.check,
                            color: Color.fromARGB(255, 54, 124, 61),
                            textStyle: TextStyle(color: Colors.white),
                            iconColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
