enum AdjustmentActionType {
  addActivity,
  moveActivity,
  removeActivity,
  addPackingItem,
}

class TripAdjustmentSuggestion {
  final String suggestionId;
  final int rank;
  final AdjustmentActionType actionType;
  final String title;
  final String reason;
  final String category;
  final double estimatedCost;
  final bool fitsBudget;
  final bool fitsSchedule;
  final List<String> satisfiedPreferences;
  final bool isGenericFallback;

  const TripAdjustmentSuggestion({
    required this.suggestionId,
    required this.rank,
    required this.actionType,
    required this.title,
    required this.reason,
    required this.category,
    required this.estimatedCost,
    required this.fitsBudget,
    required this.fitsSchedule,
    required this.satisfiedPreferences,
    this.isGenericFallback = false,
  });

  bool get isFeasible => fitsBudget && fitsSchedule;

  String get actionLabel {
    switch (actionType) {
      case AdjustmentActionType.addActivity:
        return 'ADD ACTIVITY';
      case AdjustmentActionType.moveActivity:
        return 'MOVE / RESCHEDULE';
      case AdjustmentActionType.removeActivity:
        return 'REMOVE / TRIM';
      case AdjustmentActionType.addPackingItem:
        return 'ADD PACKING ITEM';
    }
  }
}

class RecommendationComparisonReport {
  final String scenarioId;
  final String scenarioTitle;
  final String scenarioDescription;
  final double groupBudgetLimit;
  final List<String> requiredPreferences;
  final List<TripAdjustmentSuggestion> constraintEngineSuggestions;
  final List<TripAdjustmentSuggestion> ruleBasedBaselineSuggestions;
  final double enginePreferenceCoverage;
  final double baselinePreferenceCoverage;
  final double engineFeasibilityRate;
  final double baselineFeasibilityRate;
  final bool usedFallback;
  final String fallbackNotice;

  const RecommendationComparisonReport({
    required this.scenarioId,
    required this.scenarioTitle,
    required this.scenarioDescription,
    required this.groupBudgetLimit,
    required this.requiredPreferences,
    required this.constraintEngineSuggestions,
    required this.ruleBasedBaselineSuggestions,
    required this.enginePreferenceCoverage,
    required this.baselinePreferenceCoverage,
    required this.engineFeasibilityRate,
    required this.baselineFeasibilityRate,
    this.usedFallback = false,
    this.fallbackNotice = '',
  });
}

class PushNotificationEvent {
  final String notificationId;
  final String topic;
  final String title;
  final String body;
  final String deepLinkRoute;
  final String targetTripId;
  final String targetTabName;
  final DateTime deliveredAt;
  final bool handled;

  const PushNotificationEvent({
    required this.notificationId,
    required this.topic,
    required this.title,
    required this.body,
    required this.deepLinkRoute,
    required this.targetTripId,
    required this.targetTabName,
    required this.deliveredAt,
    this.handled = false,
  });

  PushNotificationEvent copyWith({bool? handled}) {
    return PushNotificationEvent(
      notificationId: notificationId,
      topic: topic,
      title: title,
      body: body,
      deepLinkRoute: deepLinkRoute,
      targetTripId: targetTripId,
      targetTabName: targetTabName,
      deliveredAt: deliveredAt,
      handled: handled ?? this.handled,
    );
  }
}
