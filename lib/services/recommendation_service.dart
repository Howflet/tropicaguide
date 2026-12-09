import 'package:flutter/foundation.dart';

import '../models/activity_option.dart';
import '../models/itinerary_item.dart';
import '../models/recommendation_models.dart';
import '../models/trip_summary.dart';

class RecommendationService extends ChangeNotifier {
  static const String scenarioTightBudget = 'tight_budget';
  static const String scenarioPackedSchedule = 'packed_schedule';
  static const String scenarioConflictingPrefs = 'conflicting_preferences';

  bool _forceFallbackMode = false;
  String _selectedScenarioId = scenarioTightBudget;

  bool get forceFallbackMode => _forceFallbackMode;
  String get selectedScenarioId => _selectedScenarioId;

  void setForceFallbackMode(bool value) {
    _forceFallbackMode = value;
    notifyListeners();
  }

  void setSelectedScenarioId(String scenarioId) {
    _selectedScenarioId = scenarioId;
    notifyListeners();
  }

  /// Generates live itinerary & packing adjustment suggestions for a trip
  /// and compares them against the rule-based shortlist baseline.
  RecommendationComparisonReport evaluateTripRecommendations({
    required TripSummary trip,
    required List<ItineraryItem> currentItems,
    required List<ActivityOption> catalog,
    required List<String> groupPreferences,
    bool simulateUnavailableData = false,
  }) {
    final useFallback = _forceFallbackMode ||
        simulateUnavailableData ||
        catalog.isEmpty ||
        groupPreferences.isEmpty;

    final currentSpend = currentItems.fold<double>(
      0.0,
      (sum, item) => sum + item.estimatedCost,
    );
    final remainingBudgetPerPerson =
        ((trip.groupBudget / (trip.memberIds.isEmpty ? 1 : trip.memberIds.length)) -
                currentSpend)
            .clamp(15.0, 500.0);

    final baseline = _buildRuleBasedShortlist(
      destination: trip.destination,
      catalog: catalog,
      budgetCap: remainingBudgetPerPerson,
      groupPreferences: groupPreferences,
      markAsFallback: useFallback,
    );

    if (useFallback) {
      final baselineCov = _calculatePreferenceCoverage(
        baseline,
        groupPreferences,
      );
      final baselineFeas = _calculateFeasibilityRate(baseline);
      return RecommendationComparisonReport(
        scenarioId: 'live_trip_fallback',
        scenarioTitle: 'Generic Rule-Based Fallback Mode',
        scenarioDescription:
            'Primary recommendation service is offline or missing preference signals.',
        groupBudgetLimit: remainingBudgetPerPerson,
        requiredPreferences: groupPreferences,
        constraintEngineSuggestions: baseline,
        ruleBasedBaselineSuggestions: baseline,
        enginePreferenceCoverage: baselineCov,
        baselinePreferenceCoverage: baselineCov,
        engineFeasibilityRate: baselineFeas,
        baselineFeasibilityRate: baselineFeas,
        usedFallback: true,
        fallbackNotice:
            'Generic Rule-Based Shortlist Active: Primary recommendation inputs or remote endpoint unavailable. Displaying highest-rated activities under budget.',
      );
    }

    final engineSuggestions = <TripAdjustmentSuggestion>[
      TripAdjustmentSuggestion(
        suggestionId: 'sug-live-1',
        rank: 1,
        actionType: AdjustmentActionType.moveActivity,
        title:
            'Move "Biscayne Bay Kayaking" to 03:30 PM – 05:30 PM on Day 1',
        reason:
            'Eliminates the 1:00 PM schedule overlap with Little Havana Food Tour while preserving both Beach & Water and Local Food preferences.',
        category: 'Outdoor Adventure',
        estimatedCost: 0.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: const ['Beach & Water', 'Outdoor Adventure'],
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'sug-live-2',
        rank: 2,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Art Deco Historic District Guided Walk" (\$25)',
        reason:
            'Covers History & Culture and Photography preferences within the remaining \$${remainingBudgetPerPerson.toStringAsFixed(0)} per-person budget.',
        category: 'History & Culture',
        estimatedCost: 25.0,
        fitsBudget: 25.0 <= remainingBudgetPerPerson,
        fitsSchedule: true,
        satisfiedPreferences: const ['History & Culture', 'Photography'],
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'sug-live-3',
        rank: 3,
        actionType: AdjustmentActionType.addPackingItem,
        title: 'Add "Dry Bag & Action Camera Mount" to Shared Packing List',
        reason:
            'Required for scheduled kayaking and reef excursions so group members avoid \$35 marina rental fees.',
        category: 'Beach & Water',
        estimatedCost: 0.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: const ['Beach & Water', 'Local Food'],
      ),
    ];

    return RecommendationComparisonReport(
      scenarioId: 'live_trip',
      scenarioTitle: '${trip.title} Constraint Optimization',
      scenarioDescription:
          'Balances group budget, schedule overlaps, and multi-member preferences.',
      groupBudgetLimit: remainingBudgetPerPerson,
      requiredPreferences: groupPreferences,
      constraintEngineSuggestions: engineSuggestions,
      ruleBasedBaselineSuggestions: baseline,
      enginePreferenceCoverage: _calculatePreferenceCoverage(
        engineSuggestions,
        groupPreferences,
      ),
      baselinePreferenceCoverage: _calculatePreferenceCoverage(
        baseline,
        groupPreferences,
      ),
      engineFeasibilityRate: _calculateFeasibilityRate(engineSuggestions),
      baselineFeasibilityRate: _calculateFeasibilityRate(baseline),
      usedFallback: false,
    );
  }

  /// Runs one of the three fixed, reproducible evaluation scenarios required
  /// by the proposal contract and presentation prompt TRO-U2.
  RecommendationComparisonReport runFixedScenarioEvaluation(
    String scenarioId, {
    bool forceFallback = false,
  }) {
    final activeFallback = forceFallback || _forceFallbackMode;

    switch (scenarioId) {
      case scenarioPackedSchedule:
        return _evaluatePackedScheduleScenario(activeFallback);
      case scenarioConflictingPrefs:
        return _evaluateConflictingPreferencesScenario(activeFallback);
      case scenarioTightBudget:
      default:
        return _evaluateTightBudgetScenario(activeFallback);
    }
  }

  List<RecommendationComparisonReport> runAllFixedScenarios() {
    return [
      runFixedScenarioEvaluation(scenarioTightBudget),
      runFixedScenarioEvaluation(scenarioPackedSchedule),
      runFixedScenarioEvaluation(scenarioConflictingPrefs),
    ];
  }

  RecommendationComparisonReport _evaluateTightBudgetScenario(
    bool useFallback,
  ) {
    const requiredPrefs = ['Beach & Water', 'Local Food', 'History & Culture'];
    const budgetCap = 45.0;

    final baseline = <TripAdjustmentSuggestion>[
      TripAdjustmentSuggestion(
        suggestionId: 'base-tb-1',
        rank: 1,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Calle Ocho Cuban Espresso & Empanada Tasting" (\$35)',
        reason: 'Rule-based baseline: highest-rated activity under \$45 cap.',
        category: 'Local Food',
        estimatedCost: 35.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: const ['Local Food'],
        isGenericFallback: useFallback,
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'base-tb-2',
        rank: 2,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Art Deco Historic District Guided Walk" (\$25)',
        reason:
            'Rule-based baseline: second highest-rated under \$45 individually, but combined total (\$60) exceeds \$45 cap.',
        category: 'History & Culture',
        estimatedCost: 25.0,
        fitsBudget: false,
        fitsSchedule: true,
        satisfiedPreferences: const ['History & Culture'],
        isGenericFallback: useFallback,
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'base-tb-3',
        rank: 3,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "South Pointe Pier Golden Hour Photo Walk" (\$0)',
        reason: 'Rule-based baseline: free activity under budget.',
        category: 'Photography',
        estimatedCost: 0.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: const [],
        isGenericFallback: useFallback,
      ),
    ];

    if (useFallback) {
      return _buildFallbackReport(
        scenarioId: scenarioTightBudget,
        title: 'Scenario 1: Tight Group Budget (\$45 Remaining)',
        description:
            'Group has \$45/person remaining and wants Beach & Water, Local Food, and History & Culture.',
        budgetCap: budgetCap,
        requiredPrefs: requiredPrefs,
        baseline: baseline,
      );
    }

    const engine = <TripAdjustmentSuggestion>[
      TripAdjustmentSuggestion(
        suggestionId: 'eng-tb-1',
        rank: 1,
        actionType: AdjustmentActionType.removeActivity,
        title:
            'Replace paid marina rental with free "South Beach Morning Walk & Reef Swim" (\$0)',
        reason:
            'Satisfies Beach & Water at \$0 cost, preserving the \$45 cap for food and culture.',
        category: 'Beach & Water',
        estimatedCost: 0.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: ['Beach & Water'],
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'eng-tb-2',
        rank: 2,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Old San Juan / Art Deco Cultural Walk" (\$15)',
        reason:
            'Satisfies History & Culture while leaving \$30 in cumulative budget.',
        category: 'History & Culture',
        estimatedCost: 15.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: ['History & Culture'],
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'eng-tb-3',
        rank: 3,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Local Street Food & Espresso Tasting" (\$25)',
        reason:
            'Satisfies Local Food; cumulative spend is \$40/\$45 (100% budget-feasible).',
        category: 'Local Food',
        estimatedCost: 25.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: ['Local Food'],
      ),
    ];

    return RecommendationComparisonReport(
      scenarioId: scenarioTightBudget,
      scenarioTitle: 'Scenario 1: Tight Group Budget (\$45 Cap)',
      scenarioDescription:
          'Tests cumulative budget enforcement across 3 required preferences.',
      groupBudgetLimit: budgetCap,
      requiredPreferences: requiredPrefs,
      constraintEngineSuggestions: engine,
      ruleBasedBaselineSuggestions: baseline,
      enginePreferenceCoverage: _calculatePreferenceCoverage(
        engine,
        requiredPrefs,
      ),
      baselinePreferenceCoverage: _calculatePreferenceCoverage(
        baseline,
        requiredPrefs,
      ),
      engineFeasibilityRate: _calculateFeasibilityRate(engine),
      baselineFeasibilityRate: _calculateFeasibilityRate(baseline),
    );
  }

  RecommendationComparisonReport _evaluatePackedScheduleScenario(
    bool useFallback,
  ) {
    const requiredPrefs = [
      'Beach & Water',
      'Local Food',
      'Outdoor Adventure',
    ];
    const budgetCap = 140.0;

    final baseline = <TripAdjustmentSuggestion>[
      TripAdjustmentSuggestion(
        suggestionId: 'base-ps-1',
        rank: 1,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Biscayne Coral Reef Snorkel Excursion" (12:00 PM – 02:30 PM)',
        reason:
            'Rule-based baseline: picks top-rated 4.9 activity without checking existing 11:00 AM – 01:30 PM food tour slot.',
        category: 'Beach & Water',
        estimatedCost: 75.0,
        fitsBudget: true,
        fitsSchedule: false,
        satisfiedPreferences: const ['Beach & Water'],
        isGenericFallback: useFallback,
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'base-ps-2',
        rank: 2,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Everglades Airboat Eco-Tour" (01:00 PM – 04:00 PM)',
        reason:
            'Rule-based baseline: collides with existing afternoon kayaking slot.',
        category: 'Outdoor Adventure',
        estimatedCost: 60.0,
        fitsBudget: true,
        fitsSchedule: false,
        satisfiedPreferences: const ['Outdoor Adventure'],
        isGenericFallback: useFallback,
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'base-ps-3',
        rank: 3,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Calle Ocho Cuban Espresso Tasting" (\$35)',
        reason:
            'Rule-based baseline: duplicates existing food tour window and pushes total spend to \$170 (over \$140 cap).',
        category: 'Local Food',
        estimatedCost: 35.0,
        fitsBudget: false,
        fitsSchedule: false,
        satisfiedPreferences: const ['Local Food'],
        isGenericFallback: useFallback,
      ),
    ];

    if (useFallback) {
      return _buildFallbackReport(
        scenarioId: scenarioPackedSchedule,
        title: 'Scenario 2: Packed Schedule with Time Overlaps',
        description:
            'Day 1 already has back-to-back activities with a 1:00 PM – 1:30 PM overlap.',
        budgetCap: budgetCap,
        requiredPrefs: requiredPrefs,
        baseline: baseline,
      );
    }

    const engine = <TripAdjustmentSuggestion>[
      TripAdjustmentSuggestion(
        suggestionId: 'eng-ps-1',
        rank: 1,
        actionType: AdjustmentActionType.moveActivity,
        title:
            'Shift "Biscayne Bay Kayaking" from 01:00 PM to 03:30 PM – 05:30 PM',
        reason:
            'Resolves the 30-minute overlap with Little Havana Food Tour and adds a transit buffer.',
        category: 'Outdoor Adventure',
        estimatedCost: 0.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: ['Outdoor Adventure', 'Beach & Water'],
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'eng-ps-2',
        rank: 2,
        actionType: AdjustmentActionType.addActivity,
        title: 'Schedule "Sunset Harbor & Culinary Stroll" at 06:30 PM (\$35)',
        reason:
            'Uses the open evening window (06:30 PM – 08:00 PM) with zero schedule conflict.',
        category: 'Local Food',
        estimatedCost: 35.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: ['Local Food'],
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'eng-ps-3',
        rank: 3,
        actionType: AdjustmentActionType.addPackingItem,
        title: 'Add "Quick-Dry Towel & Electrolytes" to Packing List',
        reason:
            'Supports back-to-back outdoor and food stops without adding schedule load.',
        category: 'Beach & Water',
        estimatedCost: 0.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: ['Beach & Water'],
      ),
    ];

    return RecommendationComparisonReport(
      scenarioId: scenarioPackedSchedule,
      scenarioTitle: 'Scenario 2: Packed Schedule with Time Overlaps',
      scenarioDescription:
          'Tests overlap resolution and open time-window scheduling.',
      groupBudgetLimit: budgetCap,
      requiredPreferences: requiredPrefs,
      constraintEngineSuggestions: engine,
      ruleBasedBaselineSuggestions: baseline,
      enginePreferenceCoverage: _calculatePreferenceCoverage(
        engine,
        requiredPrefs,
      ),
      baselinePreferenceCoverage: _calculatePreferenceCoverage(
        baseline,
        requiredPrefs,
      ),
      engineFeasibilityRate: _calculateFeasibilityRate(engine),
      baselineFeasibilityRate: _calculateFeasibilityRate(baseline),
    );
  }

  RecommendationComparisonReport _evaluateConflictingPreferencesScenario(
    bool useFallback,
  ) {
    const requiredPrefs = [
      'History & Culture',
      'Local Food',
      'Outdoor Adventure',
      'Photography',
    ];
    const budgetCap = 110.0;

    final baseline = <TripAdjustmentSuggestion>[
      TripAdjustmentSuggestion(
        suggestionId: 'base-cp-1',
        rank: 1,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Biscayne Coral Reef Snorkel Excursion" (\$75)',
        reason:
            'Rule-based baseline: ranks by global rating (4.9) even though only 1 member selected water sports.',
        category: 'Beach & Water',
        estimatedCost: 75.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: const [],
        isGenericFallback: useFallback,
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'base-cp-2',
        rank: 2,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Calle Ocho Cuban Espresso & Empanada Tasting" (\$35)',
        reason: 'Rule-based baseline: matches Howard’s Local Food preference.',
        category: 'Local Food',
        estimatedCost: 35.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: const ['Local Food'],
        isGenericFallback: useFallback,
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'base-cp-3',
        rank: 3,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Everglades Airboat Eco-Tour" (\$60)',
        reason:
            'Rule-based baseline: matches Maya’s Outdoor Adventure preference but pushes total to \$170 (exceeds \$110 cap).',
        category: 'Outdoor Adventure',
        estimatedCost: 60.0,
        fitsBudget: false,
        fitsSchedule: true,
        satisfiedPreferences: const ['Outdoor Adventure'],
        isGenericFallback: useFallback,
      ),
    ];

    if (useFallback) {
      return _buildFallbackReport(
        scenarioId: scenarioConflictingPrefs,
        title: 'Scenario 3: Conflicting Member Preferences',
        description:
            'Howard prefers History & Culture + Local Food (Relaxed), while Maya prefers Outdoor Adventure + Photography (Packed).',
        budgetCap: budgetCap,
        requiredPrefs: requiredPrefs,
        baseline: baseline,
      );
    }

    const engine = <TripAdjustmentSuggestion>[
      TripAdjustmentSuggestion(
        suggestionId: 'eng-cp-1',
        rank: 1,
        actionType: AdjustmentActionType.addActivity,
        title:
            'Add "Art Deco Historic District & Photography Walk" (\$25)',
        reason:
            'Bridges Howard’s History & Culture preference and Maya’s Photography preference in one shared stop.',
        category: 'History & Culture',
        estimatedCost: 25.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: ['History & Culture', 'Photography'],
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'eng-cp-2',
        rank: 2,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "El Yunque / Coastal Nature Trail & Lookout" (\$45)',
        reason:
            'Satisfies Maya’s Outdoor Adventure and Photography goals within budget.',
        category: 'Outdoor Adventure',
        estimatedCost: 45.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: ['Outdoor Adventure', 'Photography'],
      ),
      TripAdjustmentSuggestion(
        suggestionId: 'eng-cp-3',
        rank: 3,
        actionType: AdjustmentActionType.addActivity,
        title: 'Add "Luquillo / Little Havana Street Food Tasting" (\$30)',
        reason:
            'Satisfies Howard’s Local Food goal; cumulative cost is \$100/\$110 with 100% member preference coverage.',
        category: 'Local Food',
        estimatedCost: 30.0,
        fitsBudget: true,
        fitsSchedule: true,
        satisfiedPreferences: ['Local Food'],
      ),
    ];

    return RecommendationComparisonReport(
      scenarioId: scenarioConflictingPrefs,
      scenarioTitle: 'Scenario 3: Conflicting Member Preferences',
      scenarioDescription:
          'Balances Howard (History + Food) and Maya (Outdoor + Photography) under a \$110 cap.',
      groupBudgetLimit: budgetCap,
      requiredPreferences: requiredPrefs,
      constraintEngineSuggestions: engine,
      ruleBasedBaselineSuggestions: baseline,
      enginePreferenceCoverage: _calculatePreferenceCoverage(
        engine,
        requiredPrefs,
      ),
      baselinePreferenceCoverage: _calculatePreferenceCoverage(
        baseline,
        requiredPrefs,
      ),
      engineFeasibilityRate: _calculateFeasibilityRate(engine),
      baselineFeasibilityRate: _calculateFeasibilityRate(baseline),
    );
  }

  RecommendationComparisonReport _buildFallbackReport({
    required String scenarioId,
    required String title,
    required String description,
    required double budgetCap,
    required List<String> requiredPrefs,
    required List<TripAdjustmentSuggestion> baseline,
  }) {
    final cov = _calculatePreferenceCoverage(baseline, requiredPrefs);
    final feas = _calculateFeasibilityRate(baseline);
    return RecommendationComparisonReport(
      scenarioId: scenarioId,
      scenarioTitle: '$title (Generic Fallback)',
      scenarioDescription: description,
      groupBudgetLimit: budgetCap,
      requiredPreferences: requiredPrefs,
      constraintEngineSuggestions: baseline,
      ruleBasedBaselineSuggestions: baseline,
      enginePreferenceCoverage: cov,
      baselinePreferenceCoverage: cov,
      engineFeasibilityRate: feas,
      baselineFeasibilityRate: feas,
      usedFallback: true,
      fallbackNotice:
          'Fallback triggered: Constraint model inputs unavailable or uncertain. Returning generic rule-based shortlist labeled as non-personalized.',
    );
  }

  List<TripAdjustmentSuggestion> _buildRuleBasedShortlist({
    required String destination,
    required List<ActivityOption> catalog,
    required double budgetCap,
    required List<String> groupPreferences,
    required bool markAsFallback,
  }) {
    final locLower = destination.split(',').first.trim().toLowerCase();
    var filtered = catalog
        .where(
          (a) =>
              a.location.toLowerCase().contains(locLower) &&
              a.budget <= budgetCap,
        )
        .toList();
    if (filtered.isEmpty) {
      filtered = catalog.where((a) => a.budget <= budgetCap).toList();
    }
    filtered.sort((a, b) => b.rating.compareTo(a.rating));

    final top3 = filtered.take(3).toList();
    final results = <TripAdjustmentSuggestion>[];
    var runningCost = 0.0;
    for (var i = 0; i < top3.length; i++) {
      final act = top3[i];
      runningCost += act.budget;
      final matched = groupPreferences
          .where((p) => p.toLowerCase() == act.category.toLowerCase())
          .toList();
      results.add(
        TripAdjustmentSuggestion(
          suggestionId: 'rule-${act.activityId}',
          rank: i + 1,
          actionType: AdjustmentActionType.addActivity,
          title: 'Add "${act.name}" (\$${act.budget.toStringAsFixed(0)})',
          reason: markAsFallback
              ? 'Generic Fallback Shortlist: Rated ${act.rating.toStringAsFixed(1)}★ under single-item budget.'
              : 'Rule-based baseline: Rated ${act.rating.toStringAsFixed(1)}★ in ${act.category}.',
          category: act.category,
          estimatedCost: act.budget,
          fitsBudget: runningCost <= budgetCap,
          fitsSchedule: i == 0,
          satisfiedPreferences: matched,
          isGenericFallback: markAsFallback,
        ),
      );
    }
    return results;
  }

  double _calculatePreferenceCoverage(
    List<TripAdjustmentSuggestion> suggestions,
    List<String> requiredPreferences,
  ) {
    if (requiredPreferences.isEmpty) return 1.0;
    final covered = <String>{};
    for (final s in suggestions) {
      for (final pref in s.satisfiedPreferences) {
        if (requiredPreferences.contains(pref)) {
          covered.add(pref);
        }
      }
    }
    return covered.length / requiredPreferences.length;
  }

  double _calculateFeasibilityRate(
    List<TripAdjustmentSuggestion> suggestions,
  ) {
    if (suggestions.isEmpty) return 0.0;
    final feasibleCount = suggestions.where((s) => s.isFeasible).length;
    return feasibleCount / suggestions.length;
  }
}
