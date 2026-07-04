part of 'dashboard_home.dart';

class TasksPage extends StatelessWidget {
  const TasksPage({
    super.key,
    required this.tasks,
    required this.onToggleTask,
    required this.onDeleteTask,
  });

  final List<StudyTask> tasks;
  final void Function(StudyTask task) onToggleTask;
  final void Function(String taskId) onDeleteTask;

  @override
  Widget build(BuildContext context) {
    final List<StudyTask> sortedTasks = <StudyTask>[...tasks]
      ..sort((StudyTask first, StudyTask second) {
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
                  ? const Center(child: EmptyTasksCard())
                  : ListView.separated(
                      itemCount: sortedTasks.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (BuildContext context, int index) {
                        final StudyTask task = sortedTasks[index];

                        return TaskCard(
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
