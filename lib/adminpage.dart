import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final TextEditingController taskController = TextEditingController();
  final TextEditingController subTaskController = TextEditingController();
  List<Map<String, dynamic>> tasks = [];
  List<Map<String, dynamic>> pendingApprovals = [];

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
      _loadPendingApprovals();

    } catch (e) {
      print('Firebase initialization error: $e');
      setState(() {
        _isFirebaseInitialized = false;
        _isLoading = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Firebase Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Load error: $error'),
            backgroundColor: Colors.red,
          ),
        );
      }
    });
  }

  void _loadPendingApprovals() {
    if (!_isFirebaseInitialized) return;

    _approvalsRef.onValue.listen((DatabaseEvent event) {
      final data = event.snapshot.value;
      if (mounted) {
        setState(() {
          pendingApprovals = [];
          if (data != null && data is Map) {
            data.forEach((key, value) {
              if (value is Map && (value['status'] == null || value['status'] == 'pending')) {
                pendingApprovals.add({
                  'approvalId': key.toString(),
                  'taskId': value['taskId'],
                  'taskTitle': value['taskTitle'],
                  'userId': value['userId'],
                  'requestedAt': value['requestedAt'],
                  'status': value['status'] ?? 'pending',
                });
              }
            });
          }
          pendingApprovals.sort((a, b) => (b['requestedAt'] ?? 0).compareTo(a['requestedAt'] ?? 0));
        });
      }
    }, onError: (error) {
      print('Firebase approvals listen error: $error');
    });
  }

  Future<void> _addTask() async {
    if (taskController.text.isEmpty || !_isFirebaseInitialized) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a task name'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      final newTaskRef = _databaseRef.push();
      await newTaskRef.set({
        'title': taskController.text.trim(),
        'subtasks': [],
        'completed': false,
        'approved': false,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });

      if (mounted) {
        setState(() {
          taskController.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Task added successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      print('Error adding task: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to add task: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _addSubTask(String taskId) async {
    if (subTaskController.text.isEmpty || !_isFirebaseInitialized) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a subtask name'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      final taskRef = _databaseRef.child(taskId);
      final DatabaseEvent event = await taskRef.once();
      final dynamic taskData = event.snapshot.value;

      if (taskData != null && taskData is Map) {
        List<dynamic> subtasks = List.from(taskData['subtasks'] ?? []);
        subtasks.add({
          'title': subTaskController.text.trim(),
          'completed': false,
        });

        await taskRef.update({
          'subtasks': subtasks,
          'completed': false,
          'approved': false,
        });

        if (mounted) {
          setState(() {
            subTaskController.clear();
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Subtask added successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      print('Error adding subtask: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to add subtask: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteTask(String taskId) async {
    if (!_isFirebaseInitialized) return;

    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Task'),
        content: const Text('Are you sure you want to delete this task?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _databaseRef.child(taskId).remove();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Task deleted successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      print('Error deleting task: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete task: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _approveTask(String approvalId, String taskId) async {
    if (!_isFirebaseInitialized) return;

    try {
      await _databaseRef.child(taskId).update({
        'approved': true,
        'completed': true,
      });

      await _approvalsRef.child(approvalId).update({
        'status': 'approved',
        'approvedAt': DateTime.now().millisecondsSinceEpoch,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Task approved successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      print('Error approving task: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to approve task: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _rejectTask(String approvalId, String taskId) async {
    if (!_isFirebaseInitialized) return;

    try {
      await _databaseRef.child(taskId).update({
        'completed': false,
        'approved': false,
      });
      await _approvalsRef.child(approvalId).update({
        'status': 'rejected',
        'rejectedAt': DateTime.now().millisecondsSinceEpoch,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Task rejected!'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      print('Error rejecting task: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to reject task: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin Dashboard'),
          backgroundColor: Colors.indigoAccent,
          foregroundColor: Colors.white,
          elevation: 2,
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.task), text: 'Tasks'),
              Tab(icon: Icon(Icons.pending_actions), text: 'Pending Approvals'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFE0EAFC), Color(0xFFCFDEF3)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: TabBarView(
            children: [
              // Tasks Tab
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Card(
                      elevation: 2,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            TextField(
                              controller: taskController,
                              decoration: InputDecoration(
                                labelText: 'Enter Task Name',
                                prefixIcon: const Icon(Icons.task_alt),
                                filled: true,
                                fillColor: Colors.white,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onSubmitted: (_) => _addTask(),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton.icon(
                              onPressed: _addTask,
                              icon: const Icon(Icons.add),
                              label: const Text("Add Task"),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.indigo,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),
                    if (!_isFirebaseInitialized)
                      Card(
                        color: Colors.orange[100],
                        child: const Padding(
                          padding: EdgeInsets.all(8.0),
                          child: Text(
                            'Firebase not initialized. Check your configuration.',
                            style: TextStyle(color: Colors.orange),
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    const Text(
                      'Tasks List',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.indigo,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: tasks.isEmpty
                          ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.task, size: 64, color: Colors.grey),
                            SizedBox(height: 16),
                            Text(
                              "No tasks yet",
                              style: TextStyle(fontSize: 18, color: Colors.grey),
                            ),
                          ],
                        ),
                      )
                          : ListView.builder(
                        itemCount: tasks.length,
                        itemBuilder: (context, i) {
                          final task = tasks[i];
                          final subtasks = task['subtasks'] is List ? task['subtasks'] : [];
                          final isApproved = task['approved'] == true;
                          final isCompleted = task['completed'] == true;

                          return Card(
                            margin: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 3,
                            child: ExpansionTile(
                              leading: isApproved
                                  ? const Icon(Icons.verified, color: Colors.green)
                                  : isCompleted
                                  ? const Icon(Icons.pending, color: Colors.orange)
                                  : const Icon(Icons.pending_actions, color: Colors.grey),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      task['title']?.toString() ?? 'Untitled',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        decoration: isApproved ? TextDecoration.lineThrough : null,
                                        color: isApproved ? Colors.grey : null,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete, color: Colors.red),
                                    onPressed: () => _deleteTask(task['id']),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                'Subtasks: ${subtasks.length}',
                                style: const TextStyle(fontSize: 12),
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
                                  for (var sub in subtasks)
                                    ListTile(
                                      dense: true,
                                      leading: Icon(
                                        sub['completed'] == true
                                            ? Icons.check_box
                                            : Icons.check_box_outline_blank,
                                        color: sub['completed'] == true ? Colors.green : Colors.grey,
                                      ),
                                      title: Text(sub['title']?.toString() ?? 'Untitled'),
                                    ),
                                ],
                                Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: subTaskController,
                                          decoration: InputDecoration(
                                            labelText: 'Add Subtask',
                                            filled: true,
                                            fillColor: Colors.grey[200],
                                            border: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                          ),
                                          onSubmitted: (_) => _addSubTask(task['id']),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      ElevatedButton.icon(
                                        onPressed: () => _addSubTask(task['id']),
                                        icon: const Icon(Icons.add_task),
                                        label: const Text("Add"),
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
                  ],
                ),
              ),

              // Pending Approvals Tab
              pendingApprovals.isEmpty
                  ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.pending_actions, size: 64, color: Colors.grey),
                    SizedBox(height: 16),
                    Text(
                      "No pending approvals",
                      style: TextStyle(fontSize: 18, color: Colors.grey),
                    ),
                  ],
                ),
              )
                  : ListView.builder(
                itemCount: pendingApprovals.length,
                padding: const EdgeInsets.all(12),
                itemBuilder: (context, i) {
                  final approval = pendingApprovals[i];
                  return Card(
                    elevation: 4,
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    child: ListTile(
                      leading: const Icon(Icons.pending_actions, color: Colors.orange),
                      title: Text(approval['taskTitle']?.toString() ?? 'Untitled Task'),
                      subtitle: Text(
                        'Requested by: ${approval['userId'] ?? 'User'}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.check, color: Colors.green),
                            onPressed: () => _approveTask(
                                approval['approvalId'],
                                approval['taskId']),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.red),
                            onPressed: () => _rejectTask(
                                approval['approvalId'],
                                approval['taskId']),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}