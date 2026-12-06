import 'package:flutter/material.dart';

import '../models/trip_summary.dart';
import '../services/auth_service.dart';
import '../services/collaboration_service.dart';
import '../theme/tropica_theme.dart';

class SharedPackingListScreen extends StatefulWidget {
  final TripSummary trip;
  final AuthService authService;
  final CollaborationService collaborationService;

  const SharedPackingListScreen({
    super.key,
    required this.trip,
    required this.authService,
    required this.collaborationService,
  });

  @override
  State<SharedPackingListScreen> createState() =>
      _SharedPackingListScreenState();
}

class _SharedPackingListScreenState extends State<SharedPackingListScreen> {
  static const List<String> _categories = [
    'Essentials',
    'Beach Gear',
    'Electronics',
    'Apparel',
    'Documents',
  ];

  final _itemLabelController = TextEditingController();
  String _selectedCategory = _categories.first;
  String? _feedbackMessage;
  bool _isError = false;

  @override
  void dispose() {
    _itemLabelController.dispose();
    super.dispose();
  }

  Future<void> _addItem(TripSummary activeTrip, String actorUid) async {
    setState(() {
      _feedbackMessage = null;
      _isError = false;
    });
    try {
      final created = await widget.collaborationService.addPackingItem(
        trip: activeTrip,
        actorUid: actorUid,
        label: _itemLabelController.text,
        category: _selectedCategory,
      );
      _itemLabelController.clear();
      setState(() {
        _feedbackMessage =
            'Added "${created.label}" (${created.category}) to shared packing list.';
        _isError = false;
      });
    } on CollaborationException catch (e) {
      setState(() {
        _feedbackMessage = e.message;
        _isError = true;
      });
    }
  }

  Future<void> _simulateSimultaneousCheckOff(TripSummary activeTrip) async {
    final items =
        widget.collaborationService.packingListForTrip(activeTrip.tripId);
    if (items.isEmpty) return;

    final target = items.firstWhere(
      (i) => !i.packed,
      orElse: () => items.first,
    );

    final conflict =
        await widget.collaborationService.simulateSimultaneousCheckOff(
      trip: activeTrip,
      itemId: target.itemId,
    );

    if (!mounted) return;
    setState(() {
      _feedbackMessage = conflict.resolutionSummary;
      _isError = false;
    });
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
        final actorName = widget.authService.displayNameForUid(actorUid);
        final canEdit = activeTrip.canEdit(actorUid);
        final items =
            widget.collaborationService.packingListForTrip(activeTrip.tripId);
        final packedCount = items.where((i) => i.packed).length;
        final conflicts =
            widget.collaborationService.conflictsForTrip(activeTrip.tripId);

        return ListView(
          key: const Key('packing_scroll_list'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            if (_feedbackMessage != null)
              Container(
                key: Key(
                  _isError
                      ? 'packing_error_banner'
                      : 'packing_feedback_banner',
                ),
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
                  _feedbackMessage!,
                  style: TextStyle(
                    color:
                        _isError ? Colors.red.shade900 : Colors.teal.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (conflicts.isNotEmpty)
              Container(
                key: const Key('packing_conflict_resolution_banner'),
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.shade700, width: 1.4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.sync_problem_outlined,
                          color: Colors.amber.shade900,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Per-Item Conflict Resolution Log (TRO-U1)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.amber.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      conflicts.first.resolutionSummary,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.amber.shade900,
                      ),
                    ),
                  ],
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
                          'Shared Packing List ($packedCount / ${items.length} Packed)',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                        if (canEdit)
                          OutlinedButton.icon(
                            key: const Key(
                              'simulate_simultaneous_checkoff_button',
                            ),
                            onPressed: () =>
                                _simulateSimultaneousCheckOff(activeTrip),
                            icon: const Icon(Icons.bolt, size: 18),
                            label: const Text('Test Simultaneous Check-Off'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Atomic per-item writes prevent duplicate items and resolve simultaneous check-offs cleanly.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (canEdit) ...[
                      const Divider(height: 20),
                      TextField(
                        key: const Key('new_packing_item_input'),
                        controller: _itemLabelController,
                        decoration: const InputDecoration(
                          labelText: 'Packing Item Name',
                          hintText: 'e.g., Polarized Sunglasses',
                          prefixIcon: Icon(Icons.luggage_outlined),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const Key('packing_category_dropdown'),
                              initialValue: _selectedCategory,
                              decoration: const InputDecoration(
                                labelText: 'Category',
                                prefixIcon: Icon(Icons.category_outlined),
                              ),
                              items: _categories
                                  .map(
                                    (cat) => DropdownMenuItem(
                                      value: cat,
                                      child: Text(cat),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() {
                                    _selectedCategory = value;
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            key: const Key('add_packing_item_button'),
                            onPressed: () => _addItem(activeTrip, actorUid),
                            icon: const Icon(Icons.add),
                            label: const Text('Add Item'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            ...items.map((item) {
              return Card(
                key: Key('packing_card_${item.itemId}'),
                child: CheckboxListTile(
                  key: Key('packing_checkbox_${item.itemId}'),
                  value: item.packed,
                  onChanged: canEdit
                      ? (value) {
                          if (value == null) return;
                          widget.collaborationService
                              .setPackingItemStateAtomically(
                            trip: activeTrip,
                            actorUid: actorUid,
                            actorName: actorName,
                            itemId: item.itemId,
                            desiredPacked: value,
                            expectedVersion: item.version,
                          );
                        }
                      : null,
                  title: Text(
                    item.label,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: item.packed
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                  ),
                  subtitle: Text(
                    item.packed
                        ? '${item.category} · Packed by ${item.packedByName ?? "Member"} · v${item.version}'
                        : '${item.category} · Unpacked · v${item.version}',
                    style: TextStyle(color: Colors.blueGrey.shade700),
                  ),
                  secondary: CircleAvatar(
                    backgroundColor: item.packed
                        ? TropicaTheme.oceanTeal
                        : TropicaTheme.lagoonMint.withValues(alpha: 0.35),
                    child: Icon(
                      item.packed
                          ? Icons.inventory_2
                          : Icons.backpack_outlined,
                      color: item.packed ? Colors.white : TropicaTheme.deepNavy,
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
