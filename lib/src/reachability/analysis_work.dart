import 'dart:async';

/// Expensive work boundaries, for deterministic analysis profiling.
/// The observer is internal and zone-scoped; normal runs install no observer,
/// retain no state, and do not change results or cache anything.
enum AnalysisWork { prepareWorkspace, createAnalysisContexts }

final _observerKey = Object();

/// Observe work performed by [action], including its asynchronous operations.
T observeAnalysisWork<T>(
  T Function() action,
  void Function(AnalysisWork) observer,
) => runZoned(action, zoneValues: {_observerKey: observer});

/// Record an actual work boundary instead of relying on wall-clock thresholds.
void recordAnalysisWork(AnalysisWork work) {
  final observer = Zone.current[_observerKey] as void Function(AnalysisWork)?;
  observer?.call(work);
}
