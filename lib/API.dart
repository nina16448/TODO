import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class ApiService {
  static const baseUrl = "https://uvicorn-main-production-6d9d.up.railway.app";

  static Future<List<DLGroup>> fetchTasks() async {
    final uri = Uri.parse("$baseUrl/tasks");
    final response = await http.get(uri);
    print("📥 GET $uri → ${response.statusCode}");
    print("📥 body: ${utf8.decode(response.bodyBytes)}");
    if (response.statusCode == 200) {
      final List data = jsonDecode(utf8.decode(response.bodyBytes));

      final flatTasks = data.map((e) => FlatTask.fromJson(e)).toList();
      flatTasks.sort((a, b) => a.id.compareTo(b.id));
      return _groupFlatTasks(flatTasks);
    } else {
      throw Exception("載入任務失敗");
    }
  }

  static Future<void> submitProof(int taskId, String proof) async {
    await http.post(Uri.parse("$baseUrl/tasks/complete"), headers: {'Content-Type': 'application/json'}, body: jsonEncode({"task_id": taskId, "proof": proof}));
  }

  static Future<void> submitReason(int taskId, String reason) async {
    await http.post(Uri.parse("$baseUrl/tasks/unfinished_reason"), headers: {'Content-Type': 'application/json'}, body: jsonEncode({"task_id": taskId, "reason": reason}));
  }

  static List<DLGroup> _groupFlatTasks(List<FlatTask> tasks) {
    final Map<String, DLGroup> dlMap = {};

    for (final task in tasks) {
      final dateStr = task.dueDate.toLocal().toString().split('.')[0];
      dlMap.putIfAbsent(dateStr, () => DLGroup(dueDate: task.dueDate, sections: []));

      // 解析 section 與 item
      final parts = task.title.split(" - ");
      final sectionTitle = parts.length >= 3 ? parts[1] : "未分類";
      final itemTitle = parts.length >= 3 ? parts[2] : task.title;

      final dlGroup = dlMap[dateStr]!;

      final section = dlGroup.sections.firstWhere(
        (s) => s.title == sectionTitle,
        orElse: () {
          final newSection = TodoSection(title: sectionTitle, items: []);
          dlGroup.sections.add(newSection);
          return newSection;
        },
      );
      debugPrint("======== 這裡 ${task.completed}");

      section.items.add(TodoItem(id: task.id, title: itemTitle, isDone: task.completed));
      section.proof = task.proof;
      section.unfinishedReason = task.unfinishedReason;
    }

    return dlMap.values.toList();
  }

  static Future<void> submitTask(String sectionTitle, String taskTitle, DateTime date) async {
    final response = await http.post(
      Uri.parse("$baseUrl/tasks/create"),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({"title": "${date.toIso8601String().split('T')[0]} - $sectionTitle - $taskTitle", "date": date.toIso8601String().split('T')[0]}),
    );

    if (response.statusCode != 200) {
      throw Exception("任務新增失敗：${response.body}");
    }
  }
}

// class DLGroup {
//   final String date; // 顯示用
//   final DateTime dueDate; // 判斷用
//   final List<TodoSection> sections;

//   DLGroup({required this.date, required this.dueDate, required this.sections});
// }
class DLGroup {
  final DateTime dueDate;
  final List<TodoSection> sections;
  DLGroup({required this.dueDate, required this.sections});
}

class TodoSection {
  final String title;
  final List<TodoItem> items;
  String? proof;
  String? unfinishedReason;

  TodoSection({required this.title, required this.items});
}

class TodoItem {
  final int id;
  final String title;
  bool isDone;

  TodoItem({required this.id, required this.title, this.isDone = false});
}

class FlatTask {
  final int id;
  final String title;
  final DateTime dueDate;
  final bool required;
  final bool expired;
  final bool completed;
  final String? proof;
  final String? unfinishedReason;

  FlatTask({required this.id, required this.title, required this.dueDate, required this.required, required this.expired, required this.completed, this.proof, this.unfinishedReason});

  factory FlatTask.fromJson(Map<String, dynamic> json) {
    return FlatTask(
      id: json['id'],
      title: json['title'] ?? '',
      dueDate: DateTime.parse(json['due_datetime']),
      required: json['required'] ?? true,
      expired: json['expired'] ?? false,
      completed: json['completed'] ?? false,
      proof: json['proof'],
      unfinishedReason: json['unfinished_reason'],
    );
  }
}
