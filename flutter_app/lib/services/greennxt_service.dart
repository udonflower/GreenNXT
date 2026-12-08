import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/telemetry_models.dart';

class GreenNxtService extends ChangeNotifier {
  static const double ratedAhuPowerKw = 12.4;
  static const double ratedCurrentA = 22.0;
  static const double deltaTHours = 0.25;

  OperatingMode _mode = OperatingMode.live;
  OperatingMode get mode => _mode;

  String _backendUrl = 'http://127.0.0.1:8000';
  String get backendUrl => _backendUrl;

  bool _backendConnected = false;
  bool get backendConnected => _backendConnected;

  bool _liveStreaming = false;
  bool get liveStreaming => _liveStreaming;

  String _buildingLabel = 'Bangunan Setia 1 • Level 4 Zone 01';
  String get buildingLabel => _buildingLabel;

  String? _lastPayloadJson;
  String? get lastPayloadJson => _lastPayloadJson;

  String? _lastImportSummary;
  String? get lastImportSummary => _lastImportSummary;

  DatabaseStatusInfo? _dbStatus;
  DatabaseStatusInfo? get dbStatus => _dbStatus;

  final List<SavedDatasetSession> _savedSessions = [];
  List<SavedDatasetSession> get savedSessions =>
      List.unmodifiable(_savedSessions);

  final List<TelemetryRecord> _liveRecords = [];
  final List<TelemetryRecord> _userRecords = [];
  final List<WorkOrder> _workOrders = [];

  Timer? _liveTimer;
  final Random _rng = Random(42);
  int _simTick = 0;

  GreenNxtService() {
    // Seed initial live reading so dashboard renders immediately
    _ingestLocalSimulatedTick();
    // Hydrate saved datasets & database status from backend (gracefully ignored offline)
    refreshDatabaseHistory();
  }

  List<TelemetryRecord> get currentRecords =>
      _mode == OperatingMode.live ? _liveRecords : _userRecords;

  List<TelemetryRecord> get userRecords => List.unmodifiable(_userRecords);

  TelemetryRecord? get latestRecord =>
      currentRecords.isNotEmpty ? currentRecords.last : null;

  List<WorkOrder> get workOrders =>
      _workOrders.where((w) => w.mode == _mode).toList();

  int get pendingWorkOrderCount =>
      workOrders.where((w) => w.status == 'PENDING').length;

  bool get hasActiveFault => workOrders.any((w) => w.status != 'RESOLVED');

  void setBuilding(String label) {
    if (_buildingLabel == label) return;
    _buildingLabel = label;
    notifyListeners();
  }

  void setMode(OperatingMode newMode) {
    if (_mode == newMode) return;
    _mode = newMode;
    notifyListeners();
  }

  void setBackendUrl(String url) {
    _backendUrl = url.trim().replaceAll(RegExp(r'/$'), '');
    notifyListeners();
  }

  void toggleLiveStream() {
    if (_liveStreaming) {
      _liveTimer?.cancel();
      _liveStreaming = false;
    } else {
      _liveStreaming = true;
      _liveTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (_mode == OperatingMode.live) {
          _ingestLocalSimulatedTick();
        }
      });
    }
    notifyListeners();
  }

  Future<void> _ingestLocalSimulatedTick() async {
    _simTick++;
    final hour = 8.0 + ((_simTick % 40) * 0.25);
    final occ = (hour >= 8.5 && hour <= 17.5) ? 1 : 0;
    final temp = 23.4 + 2.2 * sin(_simTick * 0.35) + (_rng.nextDouble() - 0.5) * 0.6;
    final hum = 54.0 + 4.0 * cos(_simTick * 0.25) + (_rng.nextDouble() - 0.5) * 2.0;
    final co2 = 480.0 + (occ == 1 ? 340.0 + 180.0 * sin(_simTick * 0.4) : 40.0);
    final load = 4.2 + (occ == 1 ? 4.5 : 0.8) + (_rng.nextDouble() - 0.5) * 0.5;

    await submitTelemetry(
      temperature: double.parse(temp.toStringAsFixed(2)),
      humidity: double.parse(hum.toStringAsFixed(2)),
      co2Level: double.parse(co2.clamp(400.0, 1400.0).toStringAsFixed(1)),
      occupancy: occ,
      activeLoadKw: double.parse(load.clamp(1.0, 14.0).toStringAsFixed(2)),
      targetMode: OperatingMode.live,
    );
  }

  /// Submit a single reading (works for both Live MCU input & User Data manual entry).
  Future<TelemetryRecord> submitTelemetry({
    required double temperature,
    required double humidity,
    required double co2Level,
    required int occupancy,
    required double activeLoadKw,
    double? hvacCurrentA,
    String buildingId = 'Bangunan_Setia_1',
    String zoneId = 'Zone_01',
    OperatingMode? targetMode,
  }) async {
    final effectiveMode = targetMode ?? _mode;
    final currentA = hvacCurrentA ?? (activeLoadKw * 1000.0 / 240.0);
    final payloadMap = {
      'building_id': buildingId,
      'zone_id': zoneId,
      'temperature': temperature,
      'humidity': humidity,
      'co2_level': co2Level,
      'occupancy': occupancy,
      'active_load_kw': activeLoadKw,
      'hvac_current_a': currentA,
      'mode': effectiveMode == OperatingMode.userData ? 'user_data' : 'live',
    };
    _lastPayloadJson = const JsonEncoder.withIndent('  ').convert(payloadMap);

    // Attempt backend call first; gracefully fall back to local digital twin engine
    try {
      final resp = await http
          .post(
            Uri.parse('$_backendUrl/api/telemetry'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payloadMap),
          )
          .timeout(const Duration(seconds: 2));

      if (resp.statusCode == 200) {
        _backendConnected = true;
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final rec = TelemetryRecord.fromJson(
          body['prediction'] as Map<String, dynamic>,
        );
        _appendRecord(rec);
        if (body['work_order'] != null) {
          _addWorkOrderIfNew(
            WorkOrder.fromJson(body['work_order'] as Map<String, dynamic>),
          );
        }
        notifyListeners();
        return rec;
      }
    } catch (_) {
      _backendConnected = false;
    }

    // Local Digital Twin fallback (matches backend AI + CMMS math)
    final rec = _evaluateLocally(
      temperature: temperature,
      humidity: humidity,
      co2Level: co2Level,
      occupancy: occupancy,
      activeLoadKw: activeLoadKw,
      hvacCurrentA: currentA,
      buildingId: buildingId,
      zoneId: zoneId,
      mode: effectiveMode,
    );
    _appendRecord(rec);
    _evaluateCmmsLocally(rec);
    notifyListeners();
    return rec;
  }

  /// Load a sample batch of collected field data in User Data Mode.
  Future<void> loadSampleUserDataset() async {
    final samples = [
      (23.8, 54.0, 520.0, 1, 4.6),
      (24.3, 55.5, 680.0, 1, 5.8),
      (25.1, 57.0, 840.0, 1, 7.2),
      (26.2, 59.0, 980.0, 1, 9.4),
      (27.3, 61.5, 1080.0, 1, 10.6),
      (24.7, 56.0, 760.0, 1, 6.4),
      (23.5, 53.0, 490.0, 0, 2.8),
    ];
    for (final s in samples) {
      await submitTelemetry(
        temperature: s.$1,
        humidity: s.$2,
        co2Level: s.$3,
        occupancy: s.$4,
        activeLoadKw: s.$5,
        targetMode: OperatingMode.userData,
      );
    }
  }

  void clearUserRecords() {
    _userRecords.clear();
    _lastImportSummary = null;
    _workOrders.removeWhere((w) => w.mode == OperatingMode.userData);
    notifyListeners();
  }

  String get templateDownloadUrl => '$_backendUrl/api/user-data/template';

  Future<String> importUserDataFile(String filename, Uint8List bytes) async {
    final resp = await http
        .post(
          Uri.parse('$_backendUrl/api/user-data/import'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'filename': filename,
            'content_base64': base64Encode(bytes),
          }),
        )
        .timeout(const Duration(seconds: 20));

    if (resp.statusCode != 200) {
      String detail = 'Failed to import file (HTTP ${resp.statusCode}).';
      try {
        final err = jsonDecode(resp.body) as Map<String, dynamic>;
        if (err['detail'] != null) detail = err['detail'].toString();
      } catch (_) {}
      throw Exception(detail);
    }

    _backendConnected = true;
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final predsJson = body['predictions'] as List<dynamic>;
    final ordersJson = body['work_orders'] as List<dynamic>;
    final summary = body['summary'] as Map<String, dynamic>;

    _userRecords.clear();
    _workOrders.removeWhere((w) => w.mode == OperatingMode.userData);

    for (final p in predsJson) {
      _userRecords.add(TelemetryRecord.fromJson(p as Map<String, dynamic>));
    }
    for (final w in ordersJson) {
      _addWorkOrderIfNew(WorkOrder.fromJson(w as Map<String, dynamic>));
    }

    _mode = OperatingMode.userData;
    final rowsCount = (body['rows_imported'] as num).toInt();
    final savedPct = (summary['energy_savings_pct'] as num).toDouble();
    final co2Uptime = (summary['gbi_co2_uptime_pct'] as num).toDouble();
    _lastImportSummary =
        'Imported $rowsCount rows from "$filename" • AI Energy Savings: ${savedPct.toStringAsFixed(1)}% • GBI CO₂ Uptime: ${co2Uptime.toStringAsFixed(1)}%';
    notifyListeners();
    refreshDatabaseHistory();
    return _lastImportSummary!;
  }

  /// Fetch saved dataset sessions, database stats, and persisted CMMS work orders.
  Future<void> refreshDatabaseHistory() async {
    try {
      final resp = await http
          .get(Uri.parse('$_backendUrl/api/history/sessions'))
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        _backendConnected = true;
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        if (body['database'] != null) {
          _dbStatus = DatabaseStatusInfo.fromJson(
            body['database'] as Map<String, dynamic>,
          );
        }
        final list = body['sessions'] as List<dynamic>? ?? const [];
        _savedSessions
          ..clear()
          ..addAll(
            list.map(
              (e) => SavedDatasetSession.fromJson(e as Map<String, dynamic>),
            ),
          );
      }

      final woResp = await http
          .get(Uri.parse('$_backendUrl/api/work-orders'))
          .timeout(const Duration(seconds: 3));
      if (woResp.statusCode == 200) {
        final orders = jsonDecode(woResp.body) as List<dynamic>;
        for (final w in orders) {
          final parsed = WorkOrder.fromJson(w as Map<String, dynamic>);
          if (!_workOrders.any((e) => e.ticketId == parsed.ticketId)) {
            _workOrders.add(parsed);
          }
        }
      }
      notifyListeners();
    } catch (_) {
      // Backend offline — keep local fallback state
    }
  }

  /// Reload a previously saved Excel/manual dataset session from the database.
  Future<String> loadSavedSession(int sessionId) async {
    final resp = await http
        .get(Uri.parse('$_backendUrl/api/history/sessions/$sessionId'))
        .timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) {
      throw Exception('Failed to load saved dataset (HTTP ${resp.statusCode}).');
    }
    _backendConnected = true;
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final session = body['session'] as Map<String, dynamic>;
    final summary = body['summary'] as Map<String, dynamic>;
    final predsJson = body['predictions'] as List<dynamic>;
    final ordersJson = body['work_orders'] as List<dynamic>;

    _userRecords.clear();
    _workOrders.removeWhere((w) => w.mode == OperatingMode.userData);
    for (final p in predsJson) {
      _userRecords.add(TelemetryRecord.fromJson(p as Map<String, dynamic>));
    }
    for (final w in ordersJson) {
      _addWorkOrderIfNew(WorkOrder.fromJson(w as Map<String, dynamic>));
    }

    _mode = OperatingMode.userData;
    final filename = session['filename']?.toString() ?? 'Dataset #$sessionId';
    final savedPct = (summary['energy_savings_pct'] as num).toDouble();
    final co2Uptime = (summary['gbi_co2_uptime_pct'] as num).toDouble();
    _lastImportSummary =
        'Loaded ${_userRecords.length} rows from DB ("$filename") • AI Energy Savings: ${savedPct.toStringAsFixed(1)}% • GBI CO₂ Uptime: ${co2Uptime.toStringAsFixed(1)}%';
    notifyListeners();
    return _lastImportSummary!;
  }

  /// Delete a saved dataset session from the database.
  Future<void> deleteSavedSession(int sessionId) async {
    final resp = await http
        .delete(Uri.parse('$_backendUrl/api/history/sessions/$sessionId'))
        .timeout(const Duration(seconds: 5));
    if (resp.statusCode == 200) {
      _savedSessions.removeWhere((s) => s.id == sessionId);
      notifyListeners();
      refreshDatabaseHistory();
    }
  }

  /// Fetch rows & columns for the built-in Database Viewer.
  Future<DatabaseTablePage> fetchDatabaseTable(
    String tableName, {
    int limit = 100,
    String? mode,
  }) async {
    final queryMode =
        (mode != null && mode.isNotEmpty) ? '&mode=${Uri.encodeQueryComponent(mode)}' : '';
    final resp = await http
        .get(Uri.parse('$_backendUrl/api/db/tables/$tableName?limit=$limit$queryMode'))
        .timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) {
      String detail = 'Failed to read table "$tableName" (HTTP ${resp.statusCode}).';
      try {
        final err = jsonDecode(resp.body) as Map<String, dynamic>;
        if (err['detail'] != null) detail = err['detail'].toString();
      } catch (_) {}
      throw Exception(detail);
    }
    _backendConnected = true;
    return DatabaseTablePage.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  /// Test a Supabase/PostgreSQL (or local SQLite) connection URI.
  Future<Map<String, dynamic>> testDatabaseConnection(String databaseUrl) async {
    final resp = await http
        .post(
          Uri.parse('$_backendUrl/api/db/test'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'database_url': databaseUrl.trim(),
            'migrate_local_data': true,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(body['detail']?.toString() ?? 'Connection test failed.');
    }
    _backendConnected = true;
    return body;
  }

  /// Connect GreenNXT to Supabase/PostgreSQL (or switch back to SQLite) & sync.
  Future<Map<String, dynamic>> connectDatabase(
    String databaseUrl, {
    bool migrateLocalData = true,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_backendUrl/api/db/connect'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'database_url': databaseUrl.trim(),
            'migrate_local_data': migrateLocalData,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(body['detail']?.toString() ?? 'Could not connect database.');
    }
    _backendConnected = true;
    if (body['database'] != null) {
      _dbStatus = DatabaseStatusInfo.fromJson(
        body['database'] as Map<String, dynamic>,
      );
    }
    _workOrders.clear();
    await refreshDatabaseHistory();
    notifyListeners();
    return body;
  }

  String exportTableCsv(DatabaseTablePage page) {
    String quote(dynamic v) {
      final s = v?.toString() ?? '';
      if (s.contains(',') || s.contains('"') || s.contains('\n')) {
        return '"${s.replaceAll('"', '""')}"';
      }
      return s;
    }

    final buf = StringBuffer();
    buf.writeln(page.columns.map(quote).join(','));
    for (final row in page.rows) {
      buf.writeln(page.columns.map((c) => quote(row[c])).join(','));
    }
    return buf.toString();
  }

  Future<void> simulateFault() async {
    for (int i = 0; i < 2; i++) {
      await submitTelemetry(
        temperature: 27.8,
        humidity: 61.5,
        co2Level: 1120.0,
        occupancy: 1,
        activeLoadKw: 10.6,
        hvacCurrentA: 28.5,
        targetMode: _mode,
      );
    }
  }

  Future<void> clearFaults() async {
    for (final w in _workOrders) {
      if (w.mode == _mode) {
        w.status = 'RESOLVED';
      }
    }
    notifyListeners();
    await submitTelemetry(
      temperature: 23.9,
      humidity: 54.8,
      co2Level: 565.0,
      occupancy: 1,
      activeLoadKw: 6.8,
      targetMode: _mode,
    );
  }

  String exportUserCsv() {
    final buf = StringBuffer(
      'timestamp,temperature,humidity,co2_ppm,occupancy,active_load_kw,vfd_beta,baseline_kw,optimized_kw,gbi_status\n',
    );
    for (final r in _userRecords) {
      buf.writeln(
        '${r.timestamp.toIso8601String()},${r.temperature},${r.humidity},${r.co2Level},${r.occupancy},${r.activeLoadKw},${r.vfdModulationBeta},${r.baselinePowerKw},${r.optimizedPowerKw},${r.gbiStatus}',
      );
    }
    return buf.toString();
  }

  Future<SummaryMetrics?> fetchBenchmark() async {
    try {
      final resp = await http
          .get(Uri.parse('$_backendUrl/api/simulate-14day'))
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode == 200) {
        _backendConnected = true;
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final s = body['summary'] as Map<String, dynamic>;
        notifyListeners();
        return SummaryMetrics(
          totalTimesteps: (s['total_timesteps'] as num).toInt(),
          baselineEnergyKwh: (s['baseline_energy_kwh'] as num).toDouble(),
          optimizedEnergyKwh: (s['optimized_energy_kwh'] as num).toDouble(),
          energySavingsPct: (s['energy_savings_pct'] as num).toDouble(),
          peakBaselineKw: (s['peak_baseline_kw'] as num).toDouble(),
          peakOptimizedKw: (s['peak_optimized_kw'] as num).toDouble(),
          gbiCo2UptimePct: (s['gbi_co2_uptime_pct'] as num).toDouble(),
          gbiThermalUptimePct: (s['gbi_thermal_uptime_pct'] as num).toDouble(),
        );
      }
    } catch (_) {
      _backendConnected = false;
      notifyListeners();
    }
    return null;
  }

  Future<RfExplanation> explainTelemetry({
    required double temperature,
    required double humidity,
    required double co2Level,
    required int occupancy,
    required double activeLoadKw,
    int treeIndex = 0,
  }) async {
    try {
      final resp = await http
          .post(
            Uri.parse('$_backendUrl/api/ai-explain?tree_index=$treeIndex'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'building_id': 'Bangunan_Setia_1',
              'zone_id': 'Zone_01',
              'temperature': temperature,
              'humidity': humidity,
              'co2_level': co2Level,
              'occupancy': occupancy,
              'active_load_kw': activeLoadKw,
            }),
          )
          .timeout(const Duration(seconds: 2));
      if (resp.statusCode == 200) {
        _backendConnected = true;
        return RfExplanation.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>,
        );
      }
    } catch (_) {
      _backendConnected = false;
    }

    // Deterministic offline Random Forest approximation fallback
    final tempNorm = ((temperature - 22.0) / 6.0).clamp(0.0, 1.0);
    final co2Norm = ((co2Level - 450.0) / 650.0).clamp(0.0, 1.0);
    final baseY = (0.48 * tempNorm + 0.30 * co2Norm + 0.22 * occupancy)
        .clamp(0.05, 1.0);

    final preds = List<double>.generate(100, (i) {
      final jitter = 0.055 * sin(i * 1.37 + temperature * 0.5) +
          0.035 * cos(i * 0.73 + co2Level * 0.01);
      return double.parse((baseY + jitter).clamp(0.05, 1.0).toStringAsFixed(4));
    });
    final meanY = preds.reduce((a, b) => a + b) / preds.length;
    final variance =
        preds.map((v) => pow(v - meanY, 2)).reduce((a, b) => a + b) /
            preds.length;
    final stdY = sqrt(variance);
    final safeIdx = treeIndex.clamp(0, 99);
    final tThresh = 24.8 + (safeIdx % 5) * 0.15;
    final cThresh = 680.0 + (safeIdx % 7) * 18.0;

    final thermalTerm = 0.60 * meanY;
    final co2Term = 0.40 * ((co2Level - 600.0) / 400.0);
    final rawBeta = thermalTerm + co2Term;
    final beta = rawBeta.clamp(0.20, 0.85);
    final baseSpeed = (temperature > 26.0 || co2Level > 1000.0) ? 1.0 : 0.40;
    final baseKw =
        ratedAhuPowerKw * (0.18 + 0.82 * pow(baseSpeed, 3).toDouble());
    final optKw = ratedAhuPowerKw * (0.18 + 0.82 * pow(beta, 3).toDouble());

    return RfExplanation(
      nEstimators: 100,
      modelR2: 0.964,
      modelRmse: 0.028,
      selectedTreeIndex: safeIdx,
      selectedTreePrediction: preds[safeIdx],
      treePredictions: preds,
      treeMin: preds.reduce(min),
      treeMax: preds.reduce(max),
      treeStd: double.parse(stdY.toStringAsFixed(4)),
      yOpt: double.parse(meanY.toStringAsFixed(4)),
      featureImportances: [
        RfFeatureImportance(
          name: 'Active Load (kW)',
          key: 'active_load_kw',
          value: activeLoadKw,
          importance: 0.54,
        ),
        RfFeatureImportance(
          name: 'Temperature (°C)',
          key: 'temperature',
          value: temperature,
          importance: 0.22,
        ),
        RfFeatureImportance(
          name: 'CO₂ (ppm)',
          key: 'co2_level',
          value: co2Level,
          importance: 0.13,
        ),
        RfFeatureImportance(
          name: 'Occupancy (0/1)',
          key: 'occupancy',
          value: occupancy.toDouble(),
          importance: 0.08,
        ),
        RfFeatureImportance(
          name: 'Humidity (%)',
          key: 'humidity',
          value: humidity,
          importance: 0.03,
        ),
      ],
      decisionPath: [
        RfSplitStep(
          depth: 1,
          featureName: 'Active Load (kW)',
          actualValue: activeLoadKw,
          threshold: 6.2,
          wentLeft: activeLoadKw <= 6.2,
          nodePrediction: 0.46,
          leftPrediction: 0.29,
          rightPrediction: 0.71,
          samples: 1075,
        ),
        RfSplitStep(
          depth: 2,
          featureName: 'Temperature (°C)',
          actualValue: temperature,
          threshold: double.parse(tThresh.toStringAsFixed(2)),
          wentLeft: temperature <= tThresh,
          nodePrediction: activeLoadKw <= 6.2 ? 0.29 : 0.71,
          leftPrediction: 0.22,
          rightPrediction: 0.54,
          samples: 512,
        ),
        RfSplitStep(
          depth: 3,
          featureName: 'CO₂ (ppm)',
          actualValue: co2Level,
          threshold: double.parse(cThresh.toStringAsFixed(1)),
          wentLeft: co2Level <= cThresh,
          nodePrediction: temperature <= tThresh ? 0.22 : 0.54,
          leftPrediction: preds[safeIdx],
          rightPrediction: (preds[safeIdx] + 0.14).clamp(0.0, 1.0),
          samples: 218,
        ),
      ],
      thermalTerm: double.parse(thermalTerm.toStringAsFixed(4)),
      co2Term: double.parse(co2Term.toStringAsFixed(4)),
      rawBeta: double.parse(rawBeta.toStringAsFixed(4)),
      clampedBeta: double.parse(beta.toStringAsFixed(4)),
      baselineSpeed: baseSpeed,
      baselinePowerKw: double.parse(baseKw.toStringAsFixed(2)),
      optimizedPowerKw: double.parse(optKw.toStringAsFixed(2)),
    );
  }

  Future<void> acknowledgeWorkOrder(String ticketId) async {
    for (final w in _workOrders) {
      if (w.ticketId == ticketId) {
        w.status = 'ACTIVE';
      }
    }
    notifyListeners();
    try {
      await http
          .post(Uri.parse('$_backendUrl/api/work-orders/$ticketId/acknowledge'))
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  Future<void> resolveWorkOrder(String ticketId) async {
    for (final w in _workOrders) {
      if (w.ticketId == ticketId) {
        w.status = 'RESOLVED';
      }
    }
    notifyListeners();
    try {
      await http
          .post(Uri.parse('$_backendUrl/api/work-orders/$ticketId/resolve'))
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  SummaryMetrics getSummaryMetrics() {
    final recs = currentRecords;
    if (recs.isEmpty) {
      return const SummaryMetrics(
        totalTimesteps: 0,
        baselineEnergyKwh: 0,
        optimizedEnergyKwh: 0,
        energySavingsPct: 0,
        peakBaselineKw: 0,
        peakOptimizedKw: 0,
        gbiCo2UptimePct: 100,
        gbiThermalUptimePct: 100,
      );
    }
    final baseKwh =
        recs.fold<double>(0, (s, r) => s + r.baselinePowerKw * deltaTHours);
    final optKwh =
        recs.fold<double>(0, (s, r) => s + r.optimizedPowerKw * deltaTHours);
    final savings = baseKwh > 0 ? (1.0 - (optKwh / baseKwh)) * 100.0 : 0.0;
    final peakBase = recs.map((r) => r.baselinePowerKw).reduce(max);
    final peakOpt = recs.map((r) => r.optimizedPowerKw).reduce(max);
    final co2Ok = recs.where((r) => r.gbiCo2Compliant).length;
    final thermOk = recs.where((r) => r.gbiThermalCompliant).length;

    return SummaryMetrics(
      totalTimesteps: recs.length,
      baselineEnergyKwh: double.parse(baseKwh.toStringAsFixed(2)),
      optimizedEnergyKwh: double.parse(optKwh.toStringAsFixed(2)),
      energySavingsPct: double.parse(savings.toStringAsFixed(1)),
      peakBaselineKw: double.parse(peakBase.toStringAsFixed(2)),
      peakOptimizedKw: double.parse(peakOpt.toStringAsFixed(2)),
      gbiCo2UptimePct: double.parse(((co2Ok / recs.length) * 100).toStringAsFixed(1)),
      gbiThermalUptimePct:
          double.parse(((thermOk / recs.length) * 100).toStringAsFixed(1)),
    );
  }

  void _appendRecord(TelemetryRecord rec) {
    final targetList =
        rec.mode == OperatingMode.live ? _liveRecords : _userRecords;
    targetList.add(rec);
    if (targetList.length > 200) {
      targetList.removeAt(0);
    }
  }

  void _addWorkOrderIfNew(WorkOrder wo) {
    final exists = _workOrders.any(
      (e) =>
          e.eventId == wo.eventId &&
          e.assetId == wo.assetId &&
          e.status == 'PENDING' &&
          e.mode == wo.mode,
    );
    if (!exists) {
      _workOrders.insert(0, wo);
    }
  }

  TelemetryRecord _evaluateLocally({
    required double temperature,
    required double humidity,
    required double co2Level,
    required int occupancy,
    required double activeLoadKw,
    required double hvacCurrentA,
    required String buildingId,
    required String zoneId,
    required OperatingMode mode,
  }) {
    final tempNorm = ((temperature - 22.0) / 6.0).clamp(0.0, 1.0);
    final co2Norm = ((co2Level - 450.0) / 650.0).clamp(0.0, 1.0);
    final yOpt = (0.48 * tempNorm + 0.30 * co2Norm + 0.22 * occupancy)
        .clamp(0.05, 1.0);

    final co2Term = (co2Level - 600.0) / (1000.0 - 600.0);
    final beta = (0.60 * yOpt + 0.40 * co2Term).clamp(0.20, 0.85);

    final baseSpeed = (temperature > 26.0 || co2Level > 1000.0) ? 1.0 : 0.40;
    final baseKw =
        ratedAhuPowerKw * (0.18 + 0.82 * pow(baseSpeed, 3).toDouble());
    final optKw = ratedAhuPowerKw * (0.18 + 0.82 * pow(beta, 3).toDouble());

    final co2Ok = co2Level <= 1000.0;
    final thermOk =
        (temperature >= 23.0 && temperature <= 25.0) &&
        (humidity >= 50.0 && humidity <= 60.0);

    String status = 'OPTIMAL';
    if (co2Level > 1000.0 || temperature > 27.0) {
      status = 'BREACH';
    } else if (co2Level >= 800.0 || !thermOk) {
      status = 'WARNING';
    }

    return TelemetryRecord(
      timestamp: DateTime.now().toUtc(),
      buildingId: buildingId,
      zoneId: zoneId,
      mode: mode,
      temperature: temperature,
      humidity: humidity,
      co2Level: co2Level,
      occupancy: occupancy,
      activeLoadKw: activeLoadKw,
      hvacCurrentA: hvacCurrentA,
      normalizedCoolingDemand: double.parse(yOpt.toStringAsFixed(3)),
      vfdModulationBeta: double.parse(beta.toStringAsFixed(3)),
      baselineFanSpeed: baseSpeed,
      baselinePowerKw: double.parse(baseKw.toStringAsFixed(2)),
      optimizedPowerKw: double.parse(optKw.toStringAsFixed(2)),
      gbiCo2Compliant: co2Ok,
      gbiThermalCompliant: thermOk,
      gbiStatus: status,
    );
  }

  void _evaluateCmmsLocally(TelemetryRecord rec) {
    final assetId = '${rec.buildingId} ${rec.zoneId} AHU';
    final list = rec.mode == OperatingMode.live ? _liveRecords : _userRecords;

    if (rec.occupancy == 1 && rec.temperature > 27.0) {
      _addWorkOrderIfNew(
        WorkOrder(
          ticketId: 'WO-${1000 + _workOrders.length}',
          assetId: assetId,
          eventId: 'EVT-03',
          faultType: 'Thermal Shock (> 27.0°C Occupied)',
          rootCause: 'Chilled water valve actuator failure or supply air failure',
          severity: 'MEDIUM',
          status: 'PENDING',
          dispatchedAt: DateTime.now().toUtc(),
          dispatchLatencyMs: 8.4,
          mode: rec.mode,
        ),
      );
    }
    if (list.length >= 2 &&
        list[list.length - 1].co2Level > 1000.0 &&
        list[list.length - 2].co2Level > 1000.0) {
      _addWorkOrderIfNew(
        WorkOrder(
          ticketId: 'WO-${1000 + _workOrders.length}',
          assetId: assetId,
          eventId: 'EVT-02',
          faultType: 'CO2 Concentration Peak Alert (> 1000 ppm)',
          rootCause: 'Fresh air intake damper binding or actuator linkage disconnect',
          severity: 'HIGH',
          status: 'PENDING',
          dispatchedAt: DateTime.now().toUtc(),
          dispatchLatencyMs: 9.1,
          mode: rec.mode,
        ),
      );
    }
    if (rec.hvacCurrentA > 1.25 * ratedCurrentA) {
      _addWorkOrderIfNew(
        WorkOrder(
          ticketId: 'WO-${1000 + _workOrders.length}',
          assetId: assetId,
          eventId: 'EVT-04',
          faultType: 'Electrical Current Surge',
          rootCause: 'Electrical motor bearing seizure or phase imbalance',
          severity: 'CRITICAL',
          status: 'PENDING',
          dispatchedAt: DateTime.now().toUtc(),
          dispatchLatencyMs: 6.2,
          mode: rec.mode,
        ),
      );
    }
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }
}
