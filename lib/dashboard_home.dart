import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

part 'tasks_page.dart';
part 'add_task_page.dart';
part 'profile_page.dart';

class DashboardHome extends StatefulWidget {
  const DashboardHome({super.key});

  @override
  State<DashboardHome> createState() => _DashboardHomeState();
}

class _DashboardHomeState extends State<DashboardHome> {
  static const Color backgroundColor = Color(0xFFF8F8F8);
  final FirestoreTaskService _taskService = FirestoreTaskService();

  int _selectedIndex = 0;

  User? get _currentUser => FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _saveUserProfile();
  }

  Future<void> _saveUserProfile() async {
    final User? user = _currentUser;

    if (user == null) return;

    try {
      await _taskService.saveUserProfile(user);
    } on FirebaseException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Unable to save the user profile.');
    }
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
      await _taskService.toggleTask(user, task);
    } on FirebaseException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Unable to update the task.');
    }
  }

  Future<void> _deleteTask(String taskId) async {
    final User? user = _currentUser;

    if (user == null) return;

    try {
      await _taskService.deleteTask(user, taskId);

      if (!mounted) return;
      _showMessage('Task deleted.');
    } on FirebaseException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Unable to delete the task.');
    }
  }

  Future<void> _addTask(StudyTask task) async {
    final User? user = _currentUser;

    if (user == null) {
      throw StateError('You must be signed in to add a task.');
    }

    try {
      await _taskService.addTask(user, task);

      if (!mounted) return;

      setState(() {
        _selectedIndex = 0;
      });

      _showMessage('Task added successfully!');
    } on FirebaseException catch (error) {
      throw Exception(error.message ?? 'Unable to add the task.');
    }
  }

  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();

    if (!mounted) return;

    Navigator.of(context).pushNamedAndRemoveUntil('/', (Route<dynamic> route) {
      return false;
    });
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
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: backgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.white,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        title: Image.asset(
          'lib/images_app/study_simple.png',
          height: 42,
          width: 190,
          fit: BoxFit.contain,
        ),
      ),
      body: user == null
          ? const Center(
              child: Text('Please sign in again to view your tasks.'),
            )
          : StreamBuilder<List<StudyTask>>(
              stream: _taskService.watchTasks(user),
              builder: (
                BuildContext context,
                AsyncSnapshot<List<StudyTask>> snapshot,
              ) {
                if (snapshot.hasError) {
                  return _DatabaseErrorPage(error: snapshot.error);
                }

                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final List<StudyTask> tasks =
                    snapshot.data ?? <StudyTask>[];
                final String name = userDisplayName(user);
                final String email = user.email ?? 'No email available';

                final List<Widget> pages = <Widget>[
                  _HomeContent(
                    tasks: tasks,
                    userName: name,
                    onToggleTask: _toggleTask,
                    onViewAll: () => _changePage(1),
                    onAddTask: () => _changePage(2),
                  ),
                  TasksPage(
                    tasks: tasks,
                    onToggleTask: _toggleTask,
                    onDeleteTask: _deleteTask,
                  ),
                  AddTaskPage(onTaskAdded: _addTask),
                  ProfilePage(
                    name: name,
                    email: email,
                    onSignOut: _signOut,
                  ),
                ];

                return IndexedStack(
                  index: _selectedIndex,
                  children: pages,
                );
              },
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        indicatorColor: AppColors.accentBlue.withValues(alpha: 0.15),
        backgroundColor: Colors.white,
        onDestinationSelected: _changePage,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(
              Icons.home,
              color: AppColors.brandBlue,
            ),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.checklist_outlined),
            selectedIcon: Icon(
              Icons.checklist,
              color: AppColors.brandBlue,
            ),
            label: 'Tasks',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(
              Icons.add_circle,
              color: AppColors.brandBlue,
            ),
            label: 'Add',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(
              Icons.person,
              color: AppColors.brandBlue,
            ),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _HomeContent extends StatelessWidget {
  const _HomeContent({
    required this.tasks,
    required this.userName,
    required this.onToggleTask,
    required this.onViewAll,
    required this.onAddTask,
  });

  final List<StudyTask> tasks;
  final String userName;
  final void Function(StudyTask task) onToggleTask;
  final VoidCallback onViewAll;
  final VoidCallback onAddTask;

  @override
  Widget build(BuildContext context) {
    final int completedCount =
        tasks.where((StudyTask task) => task.isCompleted).length;

    final int dueSoonCount = tasks.where((StudyTask task) {
      final int daysUntilDue = daysFromToday(task.dueDate);
      return !task.isCompleted && daysUntilDue >= 0 && daysUntilDue <= 3;
    }).length;

    final double progress =
        tasks.isEmpty ? 0 : completedCount / tasks.length;

    final List<StudyTask> upcomingTasks = tasks
        .where((StudyTask task) => !task.isCompleted)
        .toList()
      ..sort(
        (StudyTask first, StudyTask second) =>
            first.dueDate.compareTo(second.dueDate),
      );

    final List<StudyTask> displayedTasks = upcomingTasks.take(3).toList();

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${greeting()}, $userName!',
              style: const TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
                fontFamily: 'Oswald',
              ),
            ),
            const SizedBox(height: 3),
            Text(
              formatFullDate(DateTime.now()),
              style: TextStyle(
                fontSize: 14,
                color: Colors.blueGrey.shade600,
              ),
            ),
            const SizedBox(height: 20),
            const _MotivationCard(),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _SummaryCard(
                    title: 'Total',
                    value: tasks.length.toString(),
                    icon: Icons.assignment_outlined,
                    iconColor: AppColors.brandBlue,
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
                    iconColor: AppColors.brandGreen,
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
                    style: TextStyle(color: AppColors.brandBlue),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            if (displayedTasks.isEmpty)
              const EmptyTasksCard()
            else
              ...displayedTasks.map(
                (StudyTask task) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TaskCard(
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
                  backgroundColor: AppColors.brandBlue,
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

class _MotivationCard extends StatelessWidget {
  const _MotivationCard();

  @override
  Widget build(BuildContext context) {
    return Container(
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
                    color: AppColors.brandBlue,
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
                    color: AppColors.accentBlue,
                  ),
                );
              },
            ),
          ),
        ],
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
            style: TextStyle(
              fontSize: 11,
              color: Colors.blueGrey.shade600,
            ),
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

  @override
  Widget build(BuildContext context) {
    final int percentage = (progress * 100).round();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.brandBlue, AppColors.accentBlue],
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
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppColors.brandGreen,
              ),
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
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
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
    final Map<String, dynamic> data = document.data() ?? <String, dynamic>{};
    final Object? dueDateValue = data['dueDate'];
    final Object? priorityValue = data['priority'];

    final DateTime dueDate = switch (dueDateValue) {
      Timestamp timestamp => timestamp.toDate(),
      String dateString => DateTime.tryParse(dateString) ?? DateTime.now(),
      _ => DateTime.now(),
    };

    final TaskPriority priority = TaskPriority.values.firstWhere(
      (TaskPriority value) => value.name == priorityValue,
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



class FirestoreTaskService {
  FirestoreTaskService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _userDocument(User user) {
    return _firestore.collection('users').doc(user.uid);
  }

  CollectionReference<Map<String, dynamic>> _tasksCollection(User user) {
    return _userDocument(user).collection('tasks');
  }

  Future<void> saveUserProfile(User user) async {
    final DocumentReference<Map<String, dynamic>> userDocument =
        _userDocument(user);
    final DocumentSnapshot<Map<String, dynamic>> snapshot =
        await userDocument.get();

    final Map<String, Object?> profileData = <String, Object?>{
      'uid': user.uid,
      'email': user.email,
      'displayName': userDisplayName(user),
      'lastLoginAt': FieldValue.serverTimestamp(),
    };

    if (!snapshot.exists) {
      profileData['createdAt'] = FieldValue.serverTimestamp();
    }

    await userDocument.set(profileData, SetOptions(merge: true));
  }

  Stream<List<StudyTask>> watchTasks(User user) {
    return _tasksCollection(user).snapshots().map(
      (QuerySnapshot<Map<String, dynamic>> snapshot) {
        final List<StudyTask> tasks = snapshot.docs
            .map((document) => StudyTask.fromFirestore(document))
            .toList();

        tasks.sort(
          (StudyTask first, StudyTask second) =>
              first.dueDate.compareTo(second.dueDate),
        );

        return tasks;
      },
    );
  }

  Future<void> addTask(User user, StudyTask task) async {
    await _tasksCollection(user).add(
      task.toFirestore(ownerId: user.uid),
    );
  }

  Future<void> toggleTask(User user, StudyTask task) async {
    await _tasksCollection(user).doc(task.id).update(<String, Object?>{
      'isCompleted': !task.isCompleted,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteTask(User user, String taskId) async {
    await _tasksCollection(user).doc(taskId).delete();
  }
}


class AppColors {
  AppColors._();

  static const Color background = Color(0xFFF8F8F8);
  static const Color brandBlue = Color(0xFF00BCD4);
  static const Color accentBlue = Color(0xFF4DD0E1);
  static const Color brandGreen = Color(0xFF70C55A);
}

int daysFromToday(DateTime date) {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final DateTime target = DateTime(date.year, date.month, date.day);
  return target.difference(today).inDays;
}

String dueLabel(DateTime date) {
  final int days = daysFromToday(date);

  if (days < 0) return 'Overdue';
  if (days == 0) return 'Due today';
  if (days == 1) return 'Due tomorrow';

  return 'Due ${formatShortDate(date)}';
}

String formatFullDate(DateTime date) {
  const List<String> weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  const List<String> months = <String>[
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

String formatShortDate(DateTime date) {
  const List<String> months = <String>[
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

String greeting() {
  final int hour = DateTime.now().hour;

  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';

  return 'Good evening';
}


String userDisplayName(User? user) {
  final String? displayName = user?.displayName?.trim();

  if (displayName != null && displayName.isNotEmpty) {
    return displayName;
  }

  final String emailName = (user?.email ?? 'Student').split('@').first;

  if (emailName.isEmpty) return 'Student';

  return emailName[0].toUpperCase() + emailName.substring(1);
}



class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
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
          activeColor: AppColors.brandBlue,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
          ),
          onChanged: (_) => onToggle(),
        ),
        title: Text(
          task.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            decoration: task.isCompleted ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${task.category} • ${dueLabel(task.dueDate)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.blueGrey.shade600,
              fontSize: 12,
            ),
          ),
        ),
        trailing: onDelete == null
            ? PriorityBadge(priority: task.priority)
            : IconButton(
                tooltip: 'Delete task',
                onPressed: onDelete,
                icon: const Icon(
                  Icons.delete_outline,
                  color: Colors.redAccent,
                ),
              ),
      ),
    );
  }
}

class PriorityBadge extends StatelessWidget {
  const PriorityBadge({
    super.key,
    required this.priority,
  });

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



class EmptyTasksCard extends StatelessWidget {
  const EmptyTasksCard({super.key});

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
          Icon(
            Icons.task_alt_rounded,
            size: 44,
            color: AppColors.brandGreen,
          ),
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
