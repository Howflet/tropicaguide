import 'package:flutter/material.dart';

import '../models/trip_summary.dart';
import '../services/auth_service.dart';
import '../services/collaboration_service.dart';
import '../theme/tropica_theme.dart';

class TripChecklistScreen extends StatefulWidget {
  final TripSummary trip;
  final AuthService authService;
  final CollaborationService collaborationService;

  const TripChecklistScreen({
    super.key,
    required this.trip,
    required this.authService,
    required this.collaborationService,
  });

  @override
  State<TripChecklistScreen> createState() => _TripChecklistScreenState();
}

class _TripChecklistScreenState extends State<TripChecklistScreen> {
  final _taskLabelController = TextEditingController();
  late String _selectedAssigneeUid;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _selectedAssigneeUid = widget.trip.memberIds.first;
  }

  @override
  void dispose() {
    _taskLabelController.dispose();
    super.dispose();
  }

  Future<void> _addTask(TripSummary activeTrip, String actorUid) async {
    setState(() {
      _statusMessage = null;
      _isError = false;
    });
    try {
      final assigneeName =
          widget.authService.displayNameForUid(_selectedAssigneeUid);
      await widget.collaborationService.addChecklistTask(
        trip: activeTrip,
        actorUid: actorUid,
        label: _taskLabelController.text,
        assigneeUid: _selectedAssigneeUid,
        assigneeName: assigneeName,
      );
      _taskLabelController.clear();
      setState(() {
        _statusMessage = 'Checklist task added and assigned to $assigneeName.';
        _isError = false;
      });
    } on CollaborationException catch (e) {
      setState(() {
        _statusMessage = e.message;
        _isError = true;
      });
    }
  }

  Future<void> _resetChecklist(TripSummary activeTrip, String actorUid) async {
    try {
      await widget.collaborationService.resetChecklistCompletion(
        trip: activeTrip,
        actorUid: actorUid,
      );
      setState(() {
        _statusMessage =
            'Checklist reset for reuse. Previous completion state saved in backup.';
        _isError = false;
      });
    } on CollaborationException catch (e) {
      setState(() {
        _statusMessage = e.message;
        _isError = true;
      });
    }
  }

  Future<void> _restoreChecklist(
    TripSummary activeTrip,
    String actorUid,
  ) async {
    try {
      await widget.collaborationService.restoreChecklistCompletion(
        trip: activeTrip,
        actorUid: actorUid,
      );
      setState(() {
        _statusMessage = 'Restored prior checklist completion state.';
        _isError = false;
      });
    } on CollaborationException catch (e) {
      setState(() {
        _statusMessage = e.message;
        _isError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.collaborationService,
        widget.authService,
      ]),
      builder: (context, _) {
        final activeTrip =
            widget.authService.tripById(widget.trip.tripId) ?? widget.trip;
        final actorUid =
            widget.authService.currentProfile?.uid ?? 'uid-howard';
        final canEdit = activeTrip.canEdit(actorUid);
        final tasks =
            widget.collaborationService.checklistForTrip(activeTrip.tripId);
        final doneCount = tasks.where((t) => t.done).length;
        final hasBackup = widget.collaborationService
            .hasChecklistBackup(activeTrip.tripId);

        if (!activeTrip.memberIds.contains(_selectedAssigneeUid)) {
          _selectedAssigneeUid = activeTrip.memberIds.first;
        }

        return ListView(
          key: const Key('checklist_scroll_list'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            if (_statusMessage != null)
              Container(
                key: const Key('checklist_status_banner'),
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: _isError ? Colors.red.shade50 : Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        _isError ? Colors.red.shade300 : Colors.teal.shade300,
                  ),
                ),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    color:
                        _isError ? Colors.red.shade900 : Colors.teal.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Text(
                          'Reusable Trip Checklist ($doneCount / ${tasks.length} Done)',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                        if (canEdit)
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                key: const Key('reset_checklist_button'),
                                onPressed: () =>
                                    _resetChecklist(activeTrip, actorUid),
                                icon: const Icon(Icons.restart_alt, size: 18),
                                label: const Text('Reset All'),
                              ),
                              if (hasBackup)
                                ElevatedButton.icon(
                                  key: const Key('restore_checklist_button'),
                                  onPressed: () =>
                                      _restoreChecklist(activeTrip, actorUid),
                                  icon: const Icon(Icons.undo, size: 18),
                                  label: const Text('Restore Prior State'),
                                ),
                            ],
                          ),
                      ],
                    ),
                    if (!canEdit) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Read-only Viewer mode: Only trip owners and editors can modify checklist tasks.',
                        style: TextStyle(
                          fontSize: 13,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                    if (canEdit) ...[
                      const Divider(height: 20),
                      TextField(
                        key: const Key('new_checklist_task_input'),
                        controller: _taskLabelController,
                        decoration: const InputDecoration(
                          labelText: 'New Preparation Task',
                          hintText: 'e.g., Print boarding passes & hotel vouchers',
                          prefixIcon: Icon(Icons.add_task),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const Key('checklist_assignee_dropdown'),
                              initialValue: _selectedAssigneeUid,
                              decoration: const InputDecoration(
                                labelText: 'Assign Owner',
                                prefixIcon: Icon(Icons.person_pin_outlined),
                              ),
                              items: activeTrip.memberIds.map((uid) {
                                return DropdownMenuItem(
                                  value: uid,
                                  child: Text(
                                    widget.authService.displayNameForUid(uid),
                                  ),
                                );
                              }).toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() {
                                    _selectedAssigneeUid = value;
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            key: const Key('add_checklist_task_button'),
                            onPressed: () => _addTask(activeTrip, actorUid),
                            icon: const Icon(Icons.add),
                            label: const Text('Add Task'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            ...tasks.map((task) {
              return Card(
                key: Key('checklist_card_${task.taskId}'),
                child: CheckboxListTile(
                  key: Key('checklist_checkbox_${task.taskId}'),
                  value: task.done,
                  onChanged: canEdit
                      ? (value) {
                          widget.collaborationService.toggleChecklistTask(
                            trip: activeTrip,
                            actorUid: actorUid,
                            taskId: task.taskId,
                            targetDoneState: value,
                          );
                        }
                      : null,
                  title: Text(
                    task.label,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: task.done
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                  ),
                  subtitle: Text(
                    'Assigned to: ${task.assigneeName} · v${task.version}',
                    style: TextStyle(color: Colors.blueGrey.shade700),
                  ),
                  secondary: CircleAvatar(
                    backgroundColor: task.done
                        ? TropicaTheme.oceanTeal
                        : TropicaTheme.lagoonMint.withValues(alpha: 0.35),
                    child: Icon(
                      task.done ? Icons.check : Icons.assignment_ind_outlined,
                      color: task.done ? Colors.white : TropicaTheme.deepNavy,
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}
