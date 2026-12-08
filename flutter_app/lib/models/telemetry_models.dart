enum OperatingMode { live, userData }

class TelemetryRecord {
  final DateTime timestamp;
  final String buildingId;
  final String zoneId;
  final OperatingMode mode;
  final double temperature;
  final double humidity;
  final double co2Level;
  final int occupancy;
  final double activeLoadKw;
  final double hvacCurrentA;
  final double normalizedCoolingDemand;
  final double vfdModulationBeta;
  final double baselineFanSpeed;
  final double baselinePowerKw;
  final double optimizedPowerKw;
  final bool gbiCo2Compliant;
  final bool gbiThermalCompliant;
  final String gbiStatus; // OPTIMAL, WARNING, BREACH

  const TelemetryRecord({
    required this.timestamp,
    required this.buildingId,
    required this.zoneId,
    required this.mode,
    required this.temperature,
    required this.humidity,
    required this.co2Level,
    required this.occupancy,
    required this.activeLoadKw,
    required this.hvacCurrentA,
    required this.normalizedCoolingDemand,
    required this.vfdModulationBeta,
    required this.baselineFanSpeed,
    required this.baselinePowerKw,
    required this.optimizedPowerKw,
    required this.gbiCo2Compliant,
    required this.gbiThermalCompliant,
    required this.gbiStatus,
  });

  factory TelemetryRecord.fromJson(Map<String, dynamic> json) {
    return TelemetryRecord(
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      buildingId: json['building_id']?.toString() ?? 'Bangunan_Setia_1',
      zoneId: json['zone_id']?.toString() ?? 'Zone_01',
      mode: json['mode'] == 'user_data'
          ? OperatingMode.userData
          : OperatingMode.live,
      temperature: (json['temperature'] as num).toDouble(),
      humidity: (json['humidity'] as num).toDouble(),
      co2Level: (json['co2_level'] as num).toDouble(),
      occupancy: (json['occupancy'] as num).toInt(),
      activeLoadKw: (json['active_load_kw'] as num).toDouble(),
      hvacCurrentA: (json['hvac_current_a'] as num?)?.toDouble() ??
          ((json['active_load_kw'] as num).toDouble() * 1000.0 / 240.0),
      normalizedCoolingDemand:
          (json['normalized_cooling_demand'] as num).toDouble(),
      vfdModulationBeta: (json['vfd_modulation_beta'] as num).toDouble(),
      baselineFanSpeed: (json['baseline_fan_speed'] as num).toDouble(),
      baselinePowerKw: (json['baseline_power_kw'] as num).toDouble(),
      optimizedPowerKw: (json['optimized_power_kw'] as num).toDouble(),
      gbiCo2Compliant: json['gbi_co2_compliant'] as bool? ?? true,
      gbiThermalCompliant: json['gbi_thermal_compliant'] as bool? ?? true,
      gbiStatus: json['gbi_status']?.toString() ?? 'OPTIMAL',
    );
  }
}

class WorkOrder {
  final String ticketId;
  final String assetId;
  final String eventId;
  final String faultType;
  final String rootCause;
  final String severity;
  String status;
  final DateTime dispatchedAt;
  final double dispatchLatencyMs;
  final OperatingMode mode;

  WorkOrder({
    required this.ticketId,
    required this.assetId,
    required this.eventId,
    required this.faultType,
    required this.rootCause,
    required this.severity,
    required this.status,
    required this.dispatchedAt,
    required this.dispatchLatencyMs,
    required this.mode,
  });

  factory WorkOrder.fromJson(Map<String, dynamic> json) {
    return WorkOrder(
      ticketId: json['ticket_id'].toString(),
      assetId: json['asset_id'].toString(),
      eventId: json['event_id'].toString(),
      faultType: json['fault_type'].toString(),
      rootCause: json['root_cause'].toString(),
      severity: json['severity'].toString(),
      status: json['status'].toString(),
      dispatchedAt: DateTime.tryParse(json['dispatched_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      dispatchLatencyMs:
          (json['dispatch_latency_ms'] as num?)?.toDouble() ?? 12.0,
      mode: json['mode'] == 'user_data'
          ? OperatingMode.userData
          : OperatingMode.live,
    );
  }
}

class SummaryMetrics {
  final int totalTimesteps;
  final double baselineEnergyKwh;
  final double optimizedEnergyKwh;
  final double energySavingsPct;
  final double peakBaselineKw;
  final double peakOptimizedKw;
  final double gbiCo2UptimePct;
  final double gbiThermalUptimePct;

  const SummaryMetrics({
    required this.totalTimesteps,
    required this.baselineEnergyKwh,
    required this.optimizedEnergyKwh,
    required this.energySavingsPct,
    required this.peakBaselineKw,
    required this.peakOptimizedKw,
    required this.gbiCo2UptimePct,
    required this.gbiThermalUptimePct,
  });
}

class RfFeatureImportance {
  final String name;
  final String key;
  final double value;
  final double importance;

  const RfFeatureImportance({
    required this.name,
    required this.key,
    required this.value,
    required this.importance,
  });

  factory RfFeatureImportance.fromJson(Map<String, dynamic> json) {
    return RfFeatureImportance(
      name: json['name'].toString(),
      key: json['key'].toString(),
      value: (json['value'] as num).toDouble(),
      importance: (json['importance'] as num).toDouble(),
    );
  }
}

class RfSplitStep {
  final int depth;
  final String featureName;
  final double actualValue;
  final double threshold;
  final bool wentLeft;
  final double nodePrediction;
  final double leftPrediction;
  final double rightPrediction;
  final int samples;

  const RfSplitStep({
    required this.depth,
    required this.featureName,
    required this.actualValue,
    required this.threshold,
    required this.wentLeft,
    required this.nodePrediction,
    required this.leftPrediction,
    required this.rightPrediction,
    required this.samples,
  });

  factory RfSplitStep.fromJson(Map<String, dynamic> json) {
    return RfSplitStep(
      depth: (json['depth'] as num).toInt(),
      featureName: json['feature_name'].toString(),
      actualValue: (json['actual_value'] as num).toDouble(),
      threshold: (json['threshold'] as num).toDouble(),
      wentLeft: json['went_left'] as bool,
      nodePrediction: (json['node_prediction'] as num).toDouble(),
      leftPrediction: (json['left_prediction'] as num).toDouble(),
      rightPrediction: (json['right_prediction'] as num).toDouble(),
      samples: (json['samples'] as num).toInt(),
    );
  }
}

class RfExplanation {
  final int nEstimators;
  final double modelR2;
  final double modelRmse;
  final int selectedTreeIndex;
  final double selectedTreePrediction;
  final List<double> treePredictions;
  final double treeMin;
  final double treeMax;
  final double treeStd;
  final double yOpt;
  final List<RfFeatureImportance> featureImportances;
  final List<RfSplitStep> decisionPath;
  final double thermalTerm;
  final double co2Term;
  final double rawBeta;
  final double clampedBeta;
  final double baselineSpeed;
  final double baselinePowerKw;
  final double optimizedPowerKw;

  const RfExplanation({
    required this.nEstimators,
    required this.modelR2,
    required this.modelRmse,
    required this.selectedTreeIndex,
    required this.selectedTreePrediction,
    required this.treePredictions,
    required this.treeMin,
    required this.treeMax,
    required this.treeStd,
    required this.yOpt,
    required this.featureImportances,
    required this.decisionPath,
    required this.thermalTerm,
    required this.co2Term,
    required this.rawBeta,
    required this.clampedBeta,
    required this.baselineSpeed,
    required this.baselinePowerKw,
    required this.optimizedPowerKw,
  });

  factory RfExplanation.fromJson(Map<String, dynamic> json) {
    final eq = json['equation'] as Map<String, dynamic>;
    return RfExplanation(
      nEstimators: (json['n_estimators'] as num).toInt(),
      modelR2: (json['model_r2'] as num).toDouble(),
      modelRmse: (json['model_rmse'] as num).toDouble(),
      selectedTreeIndex: (json['selected_tree_index'] as num).toInt(),
      selectedTreePrediction:
          (json['selected_tree_prediction'] as num).toDouble(),
      treePredictions: (json['tree_predictions'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(),
      treeMin: (json['tree_min'] as num).toDouble(),
      treeMax: (json['tree_max'] as num).toDouble(),
      treeStd: (json['tree_std'] as num).toDouble(),
      yOpt: (json['y_opt'] as num).toDouble(),
      featureImportances: (json['feature_importances'] as List<dynamic>)
          .map((e) => RfFeatureImportance.fromJson(e as Map<String, dynamic>))
          .toList(),
      decisionPath: (json['decision_path'] as List<dynamic>)
          .map((e) => RfSplitStep.fromJson(e as Map<String, dynamic>))
          .toList(),
      thermalTerm: (eq['thermal_term'] as num).toDouble(),
      co2Term: (eq['co2_term'] as num).toDouble(),
      rawBeta: (eq['raw_beta'] as num).toDouble(),
      clampedBeta: (eq['clamped_beta'] as num).toDouble(),
      baselineSpeed: (eq['baseline_speed'] as num).toDouble(),
      baselinePowerKw: (eq['baseline_power_kw'] as num).toDouble(),
      optimizedPowerKw: (eq['optimized_power_kw'] as num).toDouble(),
    );
  }
}

class DatabaseStatusInfo {
  final String engine;
  final String location;
  final bool isCloud;
  final int totalRecords;
  final int liveRecords;
  final int userDataRecords;
  final int importSessions;
  final int workOrdersTotal;
  final int activeWorkOrders;
  final int profilesCount;

  const DatabaseStatusInfo({
    required this.engine,
    required this.location,
    required this.isCloud,
    required this.totalRecords,
    required this.liveRecords,
    required this.userDataRecords,
    required this.importSessions,
    required this.workOrdersTotal,
    required this.activeWorkOrders,
    required this.profilesCount,
  });

  factory DatabaseStatusInfo.fromJson(Map<String, dynamic> json) {
    return DatabaseStatusInfo(
      engine: json['engine']?.toString() ?? 'SQLite',
      location: json['location']?.toString() ?? 'greennxt.db',
      isCloud: json['is_cloud'] == true,
      totalRecords: (json['total_records'] as num?)?.toInt() ?? 0,
      liveRecords: (json['live_records'] as num?)?.toInt() ?? 0,
      userDataRecords: (json['user_data_records'] as num?)?.toInt() ?? 0,
      importSessions: (json['import_sessions'] as num?)?.toInt() ?? 0,
      workOrdersTotal: (json['work_orders_total'] as num?)?.toInt() ?? 0,
      activeWorkOrders: (json['active_work_orders'] as num?)?.toInt() ?? 0,
      profilesCount: (json['profiles_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class SavedDatasetSession {
  final int id;
  final String filename;
  final String source;
  final int rowsCount;
  final double baselineEnergyKwh;
  final double optimizedEnergyKwh;
  final double energySavingsPct;
  final double gbiCo2UptimePct;
  final double gbiThermalUptimePct;
  final int workOrdersCount;
  final DateTime createdAt;

  const SavedDatasetSession({
    required this.id,
    required this.filename,
    required this.source,
    required this.rowsCount,
    required this.baselineEnergyKwh,
    required this.optimizedEnergyKwh,
    required this.energySavingsPct,
    required this.gbiCo2UptimePct,
    required this.gbiThermalUptimePct,
    required this.workOrdersCount,
    required this.createdAt,
  });

  factory SavedDatasetSession.fromJson(Map<String, dynamic> json) {
    return SavedDatasetSession(
      id: (json['id'] as num).toInt(),
      filename: json['filename']?.toString() ?? 'Dataset',
      source: json['source']?.toString() ?? 'excel_upload',
      rowsCount: (json['rows_count'] as num?)?.toInt() ?? 0,
      baselineEnergyKwh: (json['baseline_energy_kwh'] as num?)?.toDouble() ?? 0,
      optimizedEnergyKwh:
          (json['optimized_energy_kwh'] as num?)?.toDouble() ?? 0,
      energySavingsPct: (json['energy_savings_pct'] as num?)?.toDouble() ?? 0,
      gbiCo2UptimePct: (json['gbi_co2_uptime_pct'] as num?)?.toDouble() ?? 100,
      gbiThermalUptimePct:
          (json['gbi_thermal_uptime_pct'] as num?)?.toDouble() ?? 100,
      workOrdersCount: (json['work_orders_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

class DatabaseTablePage {
  final String table;
  final List<String> columns;
  final int totalCount;
  final int returnedCount;
  final List<Map<String, dynamic>> rows;

  const DatabaseTablePage({
    required this.table,
    required this.columns,
    required this.totalCount,
    required this.returnedCount,
    required this.rows,
  });

  factory DatabaseTablePage.fromJson(Map<String, dynamic> json) {
    final cols = (json['columns'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final rawRows = (json['rows'] as List<dynamic>? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return DatabaseTablePage(
      table: json['table']?.toString() ?? '',
      columns: cols,
      totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
      returnedCount: (json['returned_count'] as num?)?.toInt() ?? rawRows.length,
      rows: rawRows,
    );
  }
}
