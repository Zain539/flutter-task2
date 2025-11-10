import 'package:flutter/cupertino.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
class UserPage extends StatefulWidget {
  const UserPage({super.key});

  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> {
  List<Map<String, dynamic>> tasks = [];
  late DatabaseReference _databaseRef;
  late DatabaseReference _approvalsRef;
  bool _isFirebaseInitialized = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeFirebase();
  }

  void _initializeFirebase() async {
    try {
      _databaseRef = FirebaseDatabase.instance.ref().child('tasks');
      _approvalsRef = FirebaseDatabase.instance.ref().child('pendingApprovals');


      await _databaseRef.once();

      setState(() {
        _isFirebaseInitialized = true;
        _isLoading = false;
      });

      _loadTasksFromFirebase();
    } catch (e) {
      print('Firebase initialization error: $e');
      setState(() {
        _isFirebaseInitialized = false;
        _isLoading = false;
      });
    }
  }

  void _loadTasksFromFirebase() {
    if (!_isFirebaseInitialized) return;

    _databaseRef.onValue.listen((DatabaseEvent event) {
      final data = event.snapshot.value;
      if (mounted) {
        setState(() {
          tasks = [];
          if (data != null && data is Map) {
            data.forEach((key, value) {
              if (value is Map) {
                tasks.add({
                  'id': key.toString(),
                  'title': value['title']?.toString() ?? 'Untitled',
                  'subtasks': value['subtasks'] is List ? List.from(value['subtasks']) : [],
                  'completed': value['completed'] == true,
                  'approved': value['approved'] == true,
                });
              }
            });
          }
          tasks.sort((a, b) => (b['createdAt'] ?? 0).compareTo(a['createdAt'] ?? 0));
        });
      }
    }, onError: (error) {
      print('Firebase listen error: $error');
    });
  }

  Future<void> toggleSubTask(int taskIndex, int subIndex) async {
    if (!_isFirebaseInitialized) return;

    final task = tasks[taskIndex];
    final taskId = task['id'];
    final subtasks = List.from(task['subtasks']);

    if (subIndex < subtasks.length) {
      subtasks[subIndex]['completed'] = !(subtasks[subIndex]['completed'] == true);

      setState(() {
        tasks[taskIndex]['subtasks'] = subtasks;
      });

      try {
        await _databaseRef.child(taskId).update({
          'subtasks': subtasks,
        });

        _checkCompletion(taskIndex, taskId);
      } catch (e) {
        print('Error updating subtask: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to update: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _checkCompletion(int taskIndex, String taskId) async {
    final task = tasks[taskIndex];
    final subtasks = task['subtasks'] is List ? task['subtasks'] : [];
    final allDone = subtasks.isNotEmpty &&
        subtasks.every((s) => s['completed'] == true);

    if (allDone && task['completed'] != true && task['approved'] != true) {
      setState(() {
        task['completed'] = true;
      });

      if (_isFirebaseInitialized) {
        await _databaseRef.child(taskId).update({
          'completed': true,
        });


        await _sendApprovalRequest(taskId, task['title']);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("All subtasks completed! Approval request sent to admin."),
            backgroundColor: Colors.blue,
          ),
        );
      }
    }
  }

  Future<void> _sendApprovalRequest(String taskId, String taskTitle) async {
    if (!_isFirebaseInitialized) return;

    try {
      await _approvalsRef.push().set({
        'taskId': taskId,
        'taskTitle': taskTitle,
        'userId': 'user_${DateTime.now().millisecondsSinceEpoch}', // Unique user ID
        'requestedAt': DateTime.now().millisecondsSinceEpoch,
        'status': 'pending',
      });
    } catch (e) {
      print('Error sending approval request: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to send approval: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  double getProgress(List subtasks) {
    if (subtasks.isEmpty) return 0.0;
    final completed = subtasks.where((s) => s['completed'] == true).length;
    return completed / subtasks.length;
  }

  String getTaskStatus(Map<String, dynamic> task) {
    if (task['approved'] == true) return 'Approved ✅';
    if (task['completed'] == true) return 'Pending Approval ⏳';
    return 'In Progress';
  }

  Color getStatusColor(Map<String, dynamic> task) {
    if (task['approved'] == true) return Colors.green;
    if (task['completed'] == true) return Colors.orange;
    return Colors.blue;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Tasks'),
        backgroundColor: Colors.purpleAccent,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFFBD3E9), Color(0xFFBB377D)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: tasks.isEmpty
            ? const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.task, size: 64, color: Colors.white54),
              SizedBox(height: 16),
              Text(
                "No tasks assigned yet",
                style: TextStyle(fontSize: 18, color: Colors.white),
              ),
            ],
          ),
        )
            : ListView.builder(
          itemCount: tasks.length,
          padding: const EdgeInsets.all(12),
          itemBuilder: (context, i) {
            final task = tasks[i];
            final subtasks = task['subtasks'] is List ? task['subtasks'] : [];
            final progress = getProgress(subtasks);
            final status = getTaskStatus(task);
            final statusColor = getStatusColor(task);

            return Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 4,
              margin: const EdgeInsets.symmetric(vertical: 8),
              child: ExpansionTile(
                leading: Icon(
                  task['approved'] == true
                      ? Icons.verified
                      : task['completed'] == true
                      ? Icons.pending_actions
                      : Icons.radio_button_unchecked,
                  color: statusColor,
                ),
                title: Text(
                  task['title']?.toString() ?? 'Untitled',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    decoration: task['approved'] == true ? TextDecoration.lineThrough : null,
                    color: task['approved'] == true ? Colors.grey : null,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: LinearProgressIndicator(
                        value: progress,
                        color: statusColor,
                        backgroundColor: Colors.grey[200],
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    Text(
                      status,
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                children: [
                  if (subtasks.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'Subtasks:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    for (int j = 0; j < subtasks.length; j++)
                      CheckboxListTile(
                        value: subtasks[j]['completed'] == true,
                        title: Text(
                          subtasks[j]['title']?.toString() ?? 'Untitled',
                          style: TextStyle(
                            decoration: subtasks[j]['completed'] == true
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        onChanged: task['approved'] == true
                            ? null
                            : (value) => toggleSubTask(i, j),
                      ),
                  ] else
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'No subtasks yet',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Progress: ${(progress * 100).toStringAsFixed(0)}%",
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Chip(
                          label: Text(status),
                          backgroundColor: statusColor.withOpacity(0.2),
                          labelStyle: TextStyle(color: statusColor),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}