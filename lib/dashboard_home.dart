import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class DashboardHome extends StatelessWidget {
  const DashboardHome({super.key});

  @override
  Widget build(BuildContext context) {
    return const MyDashboardHome();
  }
}

enum TaskPriority { low, medium, high }

class StudyTask {
  const StudyTask({
    required this.id,
    required this.title,
    required this.category,
    required this.dueDate,
    required this.priority,
    this.isCompleted = false,
  });

  final String id;
  final String title;
  final String category;
  final DateTime dueDate;
  final TaskPriority priority;
  final bool isCompleted;

  factory StudyTask.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> document,
      ) {
    final Map<String, dynamic> data = document.data() ?? {};
    final Object? dueDateValue = data['dueDate'];
    final Object? priorityValue = data['priority'];

    final DateTime dueDate = switch (dueDateValue) {
      Timestamp timestamp => timestamp.toDate(),
      String dateString => DateTime.tryParse(dateString) ?? DateTime.now(),
      _ => DateTime.now(),
    };

    final TaskPriority priority = TaskPriority.values.firstWhere(
          (value) => value.name == priorityValue,
      orElse: () => TaskPriority.medium,
    );

    return StudyTask(
      id: document.id,
      title: data['title'] as String? ?? 'Untitled task',
      category: data['category'] as String? ?? 'General',
      dueDate: dueDate,
      priority: priority,
      isCompleted: data['isCompleted'] as bool? ?? false,
    );
  }

  Map<String, Object?> toFirestore({required String ownerId}) {
    return <String, Object?>{
      'title': title,
      'category': category,
      'dueDate': Timestamp.fromDate(dueDate),
      'priority': priority.name,
      'isCompleted': isCompleted,
      'ownerId': ownerId,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
class MyDashboardHome extends StatefulWidget {
  const MyDashboardHome({super.key});

  @override
  State<MyDashboardHome> createState() => _MyDashboardHomeState();
}

class _MyDashboardHomeState extends State<MyDashboardHome> {
  static const Color backgroundColor = Color(0xFFF8F8F8);
  static const Color brandBlue = Color(0xFF1747B7);
  static const Color accentBlue = Color(0xFF3978F6);

  int _selectedIndex = 0;

  User? get _currentUser => FirebaseAuth.instance.currentUser;

  DocumentReference<Map<String, dynamic>> _userDocument(User user) {
    return FirebaseFirestore.instance.collection('users').doc(user.uid);
  }

  CollectionReference<Map<String, dynamic>> _tasksCollection(User user) {
    return _userDocument(user).collection('tasks');
  }

  @override
  void initState() {
    super.initState();
    _saveUserProfile();
  }

  Future<void> _saveUserProfile() async {
    final User? user = _currentUser;
    if (user == null) return;

    try {
      final DocumentReference<Map<String, dynamic>> userDocument =
      _userDocument(user);
      final DocumentSnapshot<Map<String, dynamic>> snapshot =
      await userDocument.get();

      final Map<String, Object?> profileData = <String, Object?>{
        'uid': user.uid,
        'email': user.email,
        'displayName': _userDisplayName(user),
        'lastLoginAt': FieldValue.serverTimestamp(),
      };

      if (!snapshot.exists) {
        profileData['createdAt'] = FieldValue.serverTimestamp();
      }

      await userDocument.set(profileData, SetOptions(merge: true));
    } on FirebaseException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Unable to save the user profile.');
    }
  }

  Stream<List<StudyTask>> _tasksStream(User user) {
    return _tasksCollection(user).snapshots().map((snapshot) {
      final List<StudyTask> tasks = snapshot.docs
          .map(StudyTask.fromFirestore)
          .toList();

      tasks.sort((first, second) => first.dueDate.compareTo(second.dueDate));
      return tasks;
    });
  }

  void _changePage(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  Future<void> _toggleTask(StudyTask task) async {
    final User? user = _currentUser;
    if (user == null) return;

    try {
      await _tasksCollection(user).doc(task.id).update(<String, Object?>{
        'isCompleted': !task.isCompleted,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Unable to update the task.');
    }
  }

  Future<void> _deleteTask(String taskId) async {
    final User? user = _currentUser;
    if (user == null) return;

    try {
      await _tasksCollection(user).doc(taskId).delete();
      if (!mounted) return;
      _showMessage('Task deleted.');
    } on FirebaseException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Unable to delete the task.');
    }
  }

  Future<void> _addTask(StudyTask newTask) async {
    final User? user = _currentUser;
    if (user == null) {
      throw StateError('You must be signed in to add a task.');
    }

    try {
      await _tasksCollection(user).add(
        newTask.toFirestore(ownerId: user.uid),
      );

      if (!mounted) return;
      setState(() {
        _selectedIndex = 0;
      });
      _showMessage('Task added successfully!');
    } on FirebaseException catch (error) {
      throw Exception(error.message ?? 'Unable to add the task.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final User? user = _currentUser;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: backgroundColor,
        elevation: 0,
        centerTitle: true,
        title: Image.asset(
          'lib/images_app/study_simple.png',
          height: 42,
          width: 190,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return const Text(
              'StudySimple',
              style: TextStyle(
                color: brandBlue,
                fontSize: 25,
                fontWeight: FontWeight.bold,
                fontFamily: 'Oswald',
              ),
            );
          },
        ),
      ),
      body: user == null
          ? const Center(
        child: Text('Please sign in again to view your tasks.'),
      )
          : StreamBuilder<List<StudyTask>>(
        stream: _tasksStream(user),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _DatabaseErrorPage(error: snapshot.error);
          }

          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final List<StudyTask> tasks = snapshot.data ?? <StudyTask>[];
          final List<Widget> pages = <Widget>[
            _DashboardPage(
              tasks: tasks,
              onToggleTask: _toggleTask,
              onViewAll: () => _changePage(1),
              onAddTask: () => _changePage(2),
            ),
            _TasksPage(
              tasks: tasks,
              onToggleTask: _toggleTask,
              onDeleteTask: _deleteTask,
            ),
            _AddTaskPage(onTaskAdded: _addTask),
            const _ProfilePage(),
          ];

          return IndexedStack(index: _selectedIndex, children: pages);
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        indicatorColor: accentBlue.withValues(alpha: 0.15),
        backgroundColor: Colors.white,
        onDestinationSelected: _changePage,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: brandBlue),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.checklist_outlined),
            selectedIcon: Icon(Icons.checklist, color: brandBlue),
            label: 'Tasks',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle, color: brandBlue),
            label: 'Add',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: brandBlue),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _DatabaseErrorPage extends StatelessWidget {
  const _DatabaseErrorPage({required this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 54,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 12),
            const Text(
              'Unable to load tasks from Firestore.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              error.toString(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
class _DashboardPage extends StatelessWidget {
  const _DashboardPage({
    required this.tasks,
    required this.onToggleTask,
    required this.onViewAll,
    required this.onAddTask,
  });

  final List<StudyTask> tasks;
  final void Function(StudyTask task) onToggleTask;
  final VoidCallback onViewAll;
  final VoidCallback onAddTask;

  static const Color brandBlue = Color(0xFF1747B7);
  static const Color accentBlue = Color(0xFF3978F6);
  static const Color brandGreen = Color(0xFF70C55A);

  @override
  Widget build(BuildContext context) {
    final User? user = FirebaseAuth.instance.currentUser;
    final String userName = _userDisplayName(user);

    final int completedCount =
        tasks.where((task) => task.isCompleted).length;

    final int dueSoonCount = tasks.where((task) {
      final int daysUntilDue = _daysFromToday(task.dueDate);
      return !task.isCompleted && daysUntilDue >= 0 && daysUntilDue <= 3;
    }).length;

    final double progress = tasks.isEmpty ? 0 : completedCount / tasks.length;

    final List<StudyTask> upcomingTasks = tasks
        .where((task) => !task.isCompleted)
        .toList()
      ..sort((first, second) => first.dueDate.compareTo(second.dueDate));

    final List<StudyTask> displayedTasks = upcomingTasks.take(3).toList();

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_greeting()}, $userName!',
                        style: const TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                          fontFamily: 'Oswald',
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _formatFullDate(DateTime.now()),
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.blueGrey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Stay focused!',
                          style: TextStyle(
                            color: brandBlue,
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Oswald',
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Small progress every day adds up!',
                          style: TextStyle(
                            color: Colors.black54,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset(
                      'lib/images_app/study_cat.jpg',
                      width: 105,
                      height: 105,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return const SizedBox(
                          width: 105,
                          height: 105,
                          child: Icon(
                            Icons.menu_book_rounded,
                            size: 58,
                            color: accentBlue,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _SummaryCard(
                    title: 'Total',
                    value: tasks.length.toString(),
                    icon: Icons.assignment_outlined,
                    iconColor: brandBlue,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryCard(
                    title: 'Due Soon',
                    value: dueSoonCount.toString(),
                    icon: Icons.schedule_rounded,
                    iconColor: Colors.orange,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryCard(
                    title: 'Completed',
                    value: completedCount.toString(),
                    icon: Icons.task_alt_rounded,
                    iconColor: brandGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _ProgressCard(
              completed: completedCount,
              total: tasks.length,
              progress: progress,
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Upcoming Tasks',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Oswald',
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onViewAll,
                  child: const Text(
                    'View All',
                    style: TextStyle(color: brandBlue),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            if (displayedTasks.isEmpty)
              const _EmptyTasksCard()
            else
              ...displayedTasks.map(
                    (task) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _TaskCard(
                    task: task,
                    onToggle: () => onToggleTask(task),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: onAddTask,
                icon: const Icon(Icons.add),
                label: const Text(
                  'Add New Task',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: brandBlue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.iconColor,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 25),
          const SizedBox(height: 7),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.completed,
    required this.total,
    required this.progress,
  });

  final int completed;
  final int total;
  final double progress;

  static const Color brandGreen = Color(0xFF70C55A);

  @override
  Widget build(BuildContext context) {
    final int percentage = (progress * 100).round();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1747B7), Color(0xFF3978F6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Overall Progress',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Oswald',
                  ),
                ),
              ),
              Text(
                '$percentage%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(brandGreen),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '$completed of $total tasks completed',
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onToggle,
    this.onDelete,
  });

  final StudyTask task;
  final VoidCallback onToggle;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE9EDF5)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
        leading: Checkbox(
          value: task.isCompleted,
          activeColor: const Color(0xFF1747B7),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          onChanged: (_) => onToggle(),
        ),
        title: Text(
          task.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            decoration:
            task.isCompleted ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${task.category} • ${_dueLabel(task.dueDate)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
          ),
        ),
        trailing: onDelete == null
            ? _PriorityBadge(priority: task.priority)
            : IconButton(
          tooltip: 'Delete task',
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
        ),
      ),
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({required this.priority});

  final TaskPriority priority;

  @override
  Widget build(BuildContext context) {
    late final String label;
    late final Color background;
    late final Color foreground;

    switch (priority) {
      case TaskPriority.high:
        label = 'High';
        background = const Color(0xFFFFE5E5);
        foreground = const Color(0xFFCC3030);
        break;
      case TaskPriority.medium:
        label = 'Med';
        background = const Color(0xFFFFF0D9);
        foreground = const Color(0xFFB66A00);
        break;
      case TaskPriority.low:
        label = 'Low';
        background = const Color(0xFFE5F6E1);
        foreground = const Color(0xFF3D8733);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _EmptyTasksCard extends StatelessWidget {
  const _EmptyTasksCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Column(
        children: [
          Icon(Icons.task_alt_rounded, size: 44, color: Color(0xFF70C55A)),
          SizedBox(height: 9),
          Text(
            'You are all caught up!',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 4),
          Text(
            'Add a new task when you are ready.',
            style: TextStyle(color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class _TasksPage extends StatelessWidget {
  const _TasksPage({
    required this.tasks,
    required this.onToggleTask,
    required this.onDeleteTask,
  });

  final List<StudyTask> tasks;
  final void Function(StudyTask task) onToggleTask;
  final void Function(String taskId) onDeleteTask;

  @override
  Widget build(BuildContext context) {
    final List<StudyTask> sortedTasks = [...tasks]
      ..sort((first, second) {
        if (first.isCompleted != second.isCompleted) {
          return first.isCompleted ? 1 : -1;
        }
        return first.dueDate.compareTo(second.dueDate);
      });

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'My Tasks',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.bold,
                fontFamily: 'Oswald',
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${tasks.length} task${tasks.length == 1 ? '' : 's'} total',
              style: TextStyle(color: Colors.blueGrey.shade600),
            ),
            const SizedBox(height: 18),
            Expanded(
              child: sortedTasks.isEmpty
                  ? const Center(child: _EmptyTasksCard())
                  : ListView.separated(
                itemCount: sortedTasks.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final StudyTask task = sortedTasks[index];
                  return _TaskCard(
                    task: task,
                    onToggle: () => onToggleTask(task),
                    onDelete: () => onDeleteTask(task.id),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddTaskPage extends StatefulWidget {
  const _AddTaskPage({required this.onTaskAdded});

  final Future<void> Function(StudyTask task) onTaskAdded;

  @override
  State<_AddTaskPage> createState() => _AddTaskPageState();
}

class _AddTaskPageState extends State<_AddTaskPage> {
  static const Color brandBlue = Color(0xFF1747B7);

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _categoryController = TextEditingController();

  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  TaskPriority _selectedPriority = TaskPriority.medium;
  bool _isSaving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final DateTime? selected = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );

    if (selected != null && mounted) {
      setState(() {
        _selectedDate = selected;
      });
    }
  }

  Future<void> _submitTask() async {
    if (!(_formKey.currentState?.validate() ?? false) || _isSaving) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      await widget.onTaskAdded(
        StudyTask(
          id: '',
          title: _titleController.text.trim(),
          category: _categoryController.text.trim(),
          dueDate: _selectedDate,
          priority: _selectedPriority,
        ),
      );

      if (!mounted) return;
      _titleController.clear();
      _categoryController.clear();
      setState(() {
        _selectedDate = DateTime.now().add(const Duration(days: 1));
        _selectedPriority = TaskPriority.medium;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: brandBlue),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFE2E7F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: brandBlue, width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 30),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Add New Task',
                style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Oswald',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Enter the details for your assignment.',
                style: TextStyle(color: Colors.blueGrey.shade600),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                decoration: _inputDecoration(
                  label: 'Task title',
                  icon: Icons.edit_note_rounded,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a task title.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 15),
              TextFormField(
                controller: _categoryController,
                textCapitalization: TextCapitalization.words,
                decoration: _inputDecoration(
                  label: 'Class or category',
                  icon: Icons.school_outlined,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a class or category.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 15),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(16),
                child: InputDecorator(
                  decoration: _inputDecoration(
                    label: 'Due date',
                    icon: Icons.calendar_month_outlined,
                  ),
                  child: Text(_formatFullDate(_selectedDate)),
                ),
              ),
              const SizedBox(height: 15),
              DropdownButtonFormField<TaskPriority>(
                initialValue: _selectedPriority,
                decoration: _inputDecoration(
                  label: 'Priority',
                  icon: Icons.flag_outlined,
                ),
                items: const [
                  DropdownMenuItem(
                    value: TaskPriority.low,
                    child: Text('Low'),
                  ),
                  DropdownMenuItem(
                    value: TaskPriority.medium,
                    child: Text('Medium'),
                  ),
                  DropdownMenuItem(
                    value: TaskPriority.high,
                    child: Text('High'),
                  ),
                ],
                onChanged: (priority) {
                  if (priority != null) {
                    setState(() {
                      _selectedPriority = priority;
                    });
                  }
                },
              ),
              const SizedBox(height: 26),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _submitTask,
                  icon: _isSaving
                      ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Icon(Icons.add_task_rounded),
                  label: Text(
                    _isSaving ? 'Saving...' : 'Create Task',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brandBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfilePage extends StatefulWidget {
  const _ProfilePage();

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  static const Color brandBlue = Color(0xFF1747B7);
  bool _isSigningOut = false;

  Future<void> _signOut() async {
    setState(() {
      _isSigningOut = true;
    });

    try {
      await FirebaseAuth.instance.signOut();

      if (!mounted) return;

      // Your LoginScreen is the home route of the MaterialApp, so returning
      // to '/' shows the login screen again without importing login_screen.dart.
      Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to log out. Please try again.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSigningOut = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final User? user = FirebaseAuth.instance.currentUser;
    final String name = _userDisplayName(user);
    final String email = user?.email ?? 'No email available';

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Profile',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.bold,
                fontFamily: 'Oswald',
              ),
            ),
            const SizedBox(height: 28),
            Center(
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 48,
                    backgroundColor: brandBlue.withValues(alpha: 0.12),
                    child: const Icon(
                      Icons.person,
                      size: 52,
                      color: brandBlue,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Oswald',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(email, style: TextStyle(color: Colors.blueGrey.shade600)),
                ],
              ),
            ),
            const SizedBox(height: 30),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  const ListTile(
                    leading: Icon(Icons.email_outlined, color: brandBlue),
                    title: Text('Account email'),
                    subtitle: Text('Connected through Firebase Authentication'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout, color: Colors.redAccent),
                    title: const Text('Log Out'),
                    trailing: _isSigningOut
                        ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : const Icon(Icons.chevron_right),
                    onTap: _isSigningOut ? null : _signOut,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _userDisplayName(User? user) {
  final String? displayName = user?.displayName?.trim();
  if (displayName != null && displayName.isNotEmpty) {
    return displayName;
  }

  final String emailName = (user?.email ?? 'Student').split('@').first;
  if (emailName.isEmpty) return 'Student';

  return emailName[0].toUpperCase() + emailName.substring(1);
}

String _greeting() {
  final int hour = DateTime.now().hour;
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

int _daysFromToday(DateTime date) {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final DateTime target = DateTime(date.year, date.month, date.day);
  return target.difference(today).inDays;
}

String _dueLabel(DateTime date) {
  final int days = _daysFromToday(date);
  if (days < 0) return 'Overdue';
  if (days == 0) return 'Due today';
  if (days == 1) return 'Due tomorrow';
  return 'Due ${_formatShortDate(date)}';
}

String _formatFullDate(DateTime date) {
  const List<String> weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  const List<String> months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
}

String _formatShortDate(DateTime date) {
  const List<String> months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  return '${months[date.month - 1]} ${date.day}';
}
