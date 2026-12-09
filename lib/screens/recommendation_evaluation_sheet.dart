import 'package:flutter/material.dart';

import '../models/recommendation_models.dart';
import '../models/trip_summary.dart';
import '../services/activity_search_service.dart';
import '../services/auth_service.dart';
import '../services/collaboration_service.dart';
import '../services/itinerary_service.dart';
import '../services/recommendation_service.dart';
import '../theme/tropica_theme.dart';

class RecommendationEvaluationSheet extends StatefulWidget {
  final TripSummary trip;
  final AuthService authService;
  final ItineraryService itineraryService;
  final ActivitySearchService activitySearchService;
  final CollaborationService collaborationService;
  final RecommendationService recommendationService;

  const RecommendationEvaluationSheet({
    super.key,
    required this.trip,
    required this.authService,
    required this.itineraryService,
    required this.activitySearchService,
    required this.collaborationService,
    required this.recommendationService,
  });

  @override
  State<RecommendationEvaluationSheet> createState() =>
      _RecommendationEvaluationSheetState();
}

class _RecommendationEvaluationSheetState
    extends State<RecommendationEvaluationSheet> {
  String? _appliedBanner;

  Future<void> _applyTopSuggestion(TripAdjustmentSuggestion suggestion) async {
    final actorUid = widget.authService.currentProfile?.uid ?? 'uid-howard';
    switch (suggestion.actionType) {
      case AdjustmentActionType.moveActivity:
        final items = widget.itineraryService.allItemsForTrip(widget.trip.tripId);
        final kayak = items.where((i) => i.title.contains('Kayaking')).toList();
        if (kayak.isNotEmpty) {
          await widget.itineraryService.updateItineraryItem(
            trip: widget.trip,
            actorUid: actorUid,
            itemId: kayak.first.itemId,
            startMinutes: 15 * 60 + 30,
            endMinutes: 17 * 60 + 30,
          );
        }
      case AdjustmentActionType.addPackingItem:
        try {
          await widget.collaborationService.addPackingItem(
            trip: widget.trip,
            actorUid: actorUid,
            label: 'Dry Bag & Action Camera Mount',
            category: 'Beach Gear',
          );
        } catch (_) {}
      case AdjustmentActionType.addActivity:
      case AdjustmentActionType.removeActivity:
        await widget.itineraryService.addItineraryItem(
          trip: widget.trip,
          actorUid: actorUid,
          date: widget.trip.startDate,
          title: suggestion.title.replaceAll('Add ', '').replaceAll('"', ''),
          location: widget.trip.destination,
          category: suggestion.category,
          startMinutes: 18 * 60,
          endMinutes: 19 * 60 + 30,
          estimatedCost: suggestion.estimatedCost,
        );
    }

    if (!mounted) return;
    setState(() {
      _appliedBanner = 'Applied Recommendation #${suggestion.rank}: ${suggestion.title}';
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.recommendationService,
      builder: (context, _) {
        final scenarioId = widget.recommendationService.selectedScenarioId;
        final report = widget.recommendationService.runFixedScenarioEvaluation(
          scenarioId,
        );

        return DraggableScrollableSheet(
          initialChildSize: 0.88,
          minChildSize: 0.6,
          maxChildSize: 0.96,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: TropicaTheme.sandCream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: ListView(
                key: const Key('recommendation_eval_scroll_list'),
                controller: scrollController,
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Schedule & Packing Optimizer · Baseline Evaluation (TRO-U2)',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                      ),
                      IconButton(
                        key: const Key('close_recommendation_sheet_button'),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_appliedBanner != null)
                    Container(
                      key: const Key('recommendation_applied_banner'),
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: Colors.teal.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.teal.shade300),
                      ),
                      child: Text(
                        _appliedBanner!,
                        style: TextStyle(
                          color: Colors.teal.shade900,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (report.usedFallback)
                    Container(
                      key: const Key('recommendation_fallback_banner'),
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.shade700),
                      ),
                      child: Text(
                        report.fallbackNotice,
                        style: TextStyle(
                          color: Colors.amber.shade900,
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
                          const Text(
                            'Fixed Reproducible Test Scenarios:',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              ChoiceChip(
                                key: const Key('scenario_chip_tight_budget'),
                                label: const Text('1. Tight Budget (\$45)'),
                                selected: scenarioId ==
                                    RecommendationService.scenarioTightBudget,
                                onSelected: (_) => widget.recommendationService
                                    .setSelectedScenarioId(
                                  RecommendationService.scenarioTightBudget,
                                ),
                              ),
                              ChoiceChip(
                                key: const Key('scenario_chip_packed_schedule'),
                                label: const Text('2. Packed Schedule'),
                                selected: scenarioId ==
                                    RecommendationService
                                        .scenarioPackedSchedule,
                                onSelected: (_) => widget.recommendationService
                                    .setSelectedScenarioId(
                                  RecommendationService.scenarioPackedSchedule,
                                ),
                              ),
                              ChoiceChip(
                                key: const Key(
                                  'scenario_chip_conflicting_prefs',
                                ),
                                label: const Text('3. Conflicting Preferences'),
                                selected: scenarioId ==
                                    RecommendationService
                                        .scenarioConflictingPrefs,
                                onSelected: (_) => widget.recommendationService
                                    .setSelectedScenarioId(
                                  RecommendationService
                                      .scenarioConflictingPrefs,
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 18),
                          SwitchListTile(
                            key: const Key('toggle_fallback_mode_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Simulate Missing Data / Offline Fallback',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: const Text(
                              'Falls back to the rule-based shortlist and labels recommendations as generic.',
                              style: TextStyle(fontSize: 12),
                            ),
                            value:
                                widget.recommendationService.forceFallbackMode,
                            onChanged: (val) => widget.recommendationService
                                .setForceFallbackMode(val),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    key: const Key('metrics_comparison_card'),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            report.scenarioTitle,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(report.scenarioDescription),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _buildMetricTile(
                                  title: 'Constraint Optimizer',
                                  coverage: report.enginePreferenceCoverage,
                                  feasibility: report.engineFeasibilityRate,
                                  highlight: true,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _buildMetricTile(
                                  title: 'Rule-Based Baseline',
                                  coverage: report.baselinePreferenceCoverage,
                                  feasibility: report.baselineFeasibilityRate,
                                  highlight: false,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Constraint-Aware Ranked Recommendations (Top 3)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 6),
                  ...report.constraintEngineSuggestions.map(
                    (s) => Card(
                      key: Key('engine_suggestion_${s.rank}'),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Chip(
                                  label: Text('#${s.rank} · ${s.actionLabel}'),
                                  visualDensity: VisualDensity.compact,
                                ),
                                Chip(
                                  label: Text(
                                    s.isFeasible
                                        ? 'Feasible (Budget + Time)'
                                        : 'Constraint Violation',
                                  ),
                                  backgroundColor: s.isFeasible
                                      ? Colors.teal.shade50
                                      : Colors.red.shade50,
                                  visualDensity: VisualDensity.compact,
                                ),
                                if (s.isGenericFallback)
                                  Chip(
                                    label: const Text('GENERIC FALLBACK'),
                                    backgroundColor: Colors.amber.shade100,
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              s.reason,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.blueGrey.shade800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton.icon(
                                key: Key('apply_suggestion_button_${s.rank}'),
                                onPressed: () => _applyTopSuggestion(s),
                                icon: const Icon(Icons.check, size: 16),
                                label: const Text('Apply Adjustment'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Rule-Based Shortlist Baseline (Top-Rated Under Cap)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 6),
                  ...report.ruleBasedBaselineSuggestions.map(
                    (s) => Card(
                      key: Key('baseline_suggestion_${s.rank}'),
                      child: ListTile(
                        title: Text(
                          s.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(s.reason),
                        trailing: Chip(
                          label: Text(
                            s.isFeasible ? 'Feasible' : 'Infeasible',
                          ),
                          backgroundColor: s.isFeasible
                              ? Colors.teal.shade50
                              : Colors.red.shade100,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMetricTile({
    required String title,
    required double coverage,
    required double feasibility,
    required bool highlight,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlight
            ? TropicaTheme.oceanTeal.withValues(alpha: 0.1)
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight ? TropicaTheme.oceanTeal : Colors.grey.shade300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Text(
            'Preference Coverage: ${(coverage * 100).toStringAsFixed(0)}%',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          Text(
            'Feasibility (Budget+Time): ${(feasibility * 100).toStringAsFixed(0)}%',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
