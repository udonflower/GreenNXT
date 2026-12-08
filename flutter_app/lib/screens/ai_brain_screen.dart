import 'package:flutter/material.dart';
import '../models/telemetry_models.dart';
import '../services/greennxt_service.dart';
import '../theme/app_theme.dart';
import '../widgets/rf_tree_painter.dart';

class AiBrainScreen extends StatefulWidget {
  final GreenNxtService service;
  const AiBrainScreen({super.key, required this.service});

  @override
  State<AiBrainScreen> createState() => _AiBrainScreenState();
}

class _AiBrainScreenState extends State<AiBrainScreen> {
  bool _sandboxMode = false;
  String _activePreset = 'live';
  int _selectedTree = 0;

  double _sbTemp = 24.0;
  double _sbHum = 55.0;
  double _sbCo2 = 520.0;
  int _sbOcc = 0;
  double _sbLoad = 5.0;

  RfExplanation? _explanation;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    widget.service.addListener(_onServiceUpdate);
    _syncFromLatestAndExplain();
  }

  @override
  void dispose() {
    widget.service.removeListener(_onServiceUpdate);
    super.dispose();
  }

  void _onServiceUpdate() {
    if (!_sandboxMode && mounted) {
      _syncFromLatestAndExplain();
    }
  }

  void _syncFromLatestAndExplain() {
    final rec = widget.service.latestRecord;
    if (rec != null && !_sandboxMode) {
      _sbTemp = rec.temperature;
      _sbHum = rec.humidity;
      _sbCo2 = rec.co2Level;
      _sbOcc = rec.occupancy;
      _sbLoad = rec.activeLoadKw;
    }
    _refreshExplanation();
  }

  void _applyScenario({
    required String presetId,
    required double temp,
    required double hum,
    required double co2,
    required int occ,
    required double load,
  }) {
    setState(() {
      _sandboxMode = true;
      _activePreset = presetId;
      _sbTemp = temp;
      _sbHum = hum;
      _sbCo2 = co2;
      _sbOcc = occ;
      _sbLoad = load;
    });
    _refreshExplanation();
  }

  Future<void> _refreshExplanation() async {
    if (_loading) return;
    setState(() => _loading = true);
    final exp = await widget.service.explainTelemetry(
      temperature: _sbTemp,
      humidity: _sbHum,
      co2Level: _sbCo2,
      occupancy: _sbOcc,
      activeLoadKw: _sbLoad,
      treeIndex: _selectedTree,
    );
    if (!mounted) return;
    setState(() {
      _explanation = exp;
      _loading = false;
    });
  }

  String _plainSummary(RfExplanation exp) {
    final fanPct = (exp.clampedBeta * 100).round();
    final savedKw = (exp.baselinePowerKw - exp.optimizedPowerKw);
    final tempDesc = _sbTemp <= 25.0
        ? 'cool (${_sbTemp.toStringAsFixed(1)} °C)'
        : (_sbTemp <= 26.5
            ? 'warm (${_sbTemp.toStringAsFixed(1)} °C)'
            : 'hot (${_sbTemp.toStringAsFixed(1)} °C)');
    final co2Desc = _sbCo2 <= 750
        ? 'fresh (${_sbCo2.toStringAsFixed(0)} ppm CO₂)'
        : (_sbCo2 <= 1000
            ? 'getting stuffy (${_sbCo2.toStringAsFixed(0)} ppm CO₂)'
            : 'over the limit (${_sbCo2.toStringAsFixed(0)} ppm CO₂)');
    final occDesc = _sbOcc == 1 ? 'occupied' : 'empty';

    final effortWord = fanPct <= 35
        ? 'gentle'
        : (fanPct <= 65 ? 'balanced' : 'high-power');

    final savingsSentence = savedKw > 0.05
        ? 'This saves ${savedKw.toStringAsFixed(2)} kW right now compared to the old building controller!'
        : 'It prioritizes fresh air & cooling first so tenants stay comfortable and safe.';

    return 'Because the room is $tempDesc, the air is $co2Desc, and the zone is $occDesc, '
        'our 100 AI mini-experts voted for a $effortWord $fanPct% fan speed. $savingsSentence';
  }

  Color _treeDotColor(double vote) {
    if (vote < 0.35) return AppColors.optimal;
    if (vote < 0.65) return AppColors.teal;
    return AppColors.warning;
  }

  @override
  Widget build(BuildContext context) {
    final exp = _explanation;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Friendly Title + Scenario Switcher
        const Text(
          'Random Forest AI — How It Thinks',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Instead of one rigid ON/OFF rule, GreenNXT asks 100 "AI mini-experts" (Decision Trees) and blends their answers.',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
        const SizedBox(height: 12),

        // One-Click Scenario Buttons (Super intuitive!)
        _buildScenarioPicker(),
        const SizedBox(height: 12),

        if (_sandboxMode) ...[
          _buildSimpleSlidersCard(),
          const SizedBox(height: 12),
        ],

        if (exp == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          // Plain-English AI Thought Bubble
          _buildThoughtBubbleCard(exp),
          const SizedBox(height: 14),

          // Full-Width Neural-Style AI Signal Flow Visualizer
          _buildNeuralFlowCard(exp),
          const SizedBox(height: 14),

          LayoutBuilder(
            builder: (context, constraints) {
              final twoCol = constraints.maxWidth >= 880;
              if (twoCol) {
                return Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: _buildStep1CluesCard(exp)),
                        const SizedBox(width: 14),
                        Expanded(flex: 6, child: _buildStep2VotingCard(exp)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _buildStep3DecisionCard(exp),
                  ],
                );
              }
              return Column(
                children: [
                  _buildStep1CluesCard(exp),
                  const SizedBox(height: 12),
                  _buildStep2VotingCard(exp),
                  const SizedBox(height: 12),
                  _buildStep3DecisionCard(exp),
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // Tucked-away Academic Math Drawer for FYP Report / Lecturers
          _buildTechnicalMathDrawer(exp),
        ],
      ],
    );
  }

  Widget _buildScenarioPicker() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text(
          'Test a Situation:',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        ChoiceChip(
          avatar: const Icon(Icons.sensors, size: 16),
          label: const Text('Live Building Data'),
          selected: !_sandboxMode,
          onSelected: (_) {
            setState(() {
              _sandboxMode = false;
              _activePreset = 'live';
            });
            _syncFromLatestAndExplain();
          },
        ),
        ChoiceChip(
          avatar: const Icon(Icons.ac_unit, size: 16),
          label: const Text('Quiet Cool Room'),
          selected: _sandboxMode && _activePreset == 'cool',
          onSelected: (_) => _applyScenario(
            presetId: 'cool',
            temp: 23.6,
            hum: 54.0,
            co2: 490.0,
            occ: 0,
            load: 3.2,
          ),
        ),
        ChoiceChip(
          avatar: const Icon(Icons.groups, size: 16),
          label: const Text('Crowded Meeting'),
          selected: _sandboxMode && _activePreset == 'crowded',
          onSelected: (_) => _applyScenario(
            presetId: 'crowded',
            temp: 25.4,
            hum: 59.0,
            co2: 960.0,
            occ: 1,
            load: 7.8,
          ),
        ),
        ChoiceChip(
          avatar: const Icon(Icons.wb_sunny_outlined, size: 16),
          label: const Text('Hot Afternoon Peak'),
          selected: _sandboxMode && _activePreset == 'hot',
          onSelected: (_) => _applyScenario(
            presetId: 'hot',
            temp: 27.6,
            hum: 62.0,
            co2: 1080.0,
            occ: 1,
            load: 10.5,
          ),
        ),
      ],
    );
  }

  Widget _buildSimpleSlidersCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Adjust Room Conditions Yourself:',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            _sliderRow(
              label: 'Temperature',
              valueText: '${_sbTemp.toStringAsFixed(1)} °C',
              value: _sbTemp,
              min: 20.0,
              max: 30.0,
              onChanged: (v) {
                setState(() {
                  _activePreset = 'custom';
                  _sbTemp = v;
                });
                _refreshExplanation();
              },
            ),
            _sliderRow(
              label: 'Air CO₂',
              valueText: '${_sbCo2.toStringAsFixed(0)} ppm',
              value: _sbCo2,
              min: 400.0,
              max: 1300.0,
              onChanged: (v) {
                setState(() {
                  _activePreset = 'custom';
                  _sbCo2 = v;
                });
                _refreshExplanation();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 72,
          child: Text(
            valueText,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildThoughtBubbleCard(RfExplanation exp) {
    final fanPct = (exp.clampedBeta * 100).round();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.optimalBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withAlpha(110), width: 1.4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.psychology, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Why did GreenNXT choose $fanPct% Fan Speed?',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _plainSummary(exp),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep1CluesCard(RfExplanation exp) {
    final sorted = List<RfFeatureImportance>.from(exp.featureImportances)
      ..sort((a, b) => b.importance.compareTo(a.importance));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _stepHeader('STEP 1', 'What the AI Looks At (5 Clues)'),
            const SizedBox(height: 4),
            const Text(
              'The AI reads 5 sensors from Level 4. Longer bars show which clues it relies on most.',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            for (final f in sorted) _buildFriendlyClueRow(f),
          ],
        ),
      ),
    );
  }

  Widget _buildFriendlyClueRow(RfFeatureImportance f) {
    IconData icon = Icons.sensors;
    String label = f.name;
    String valueLabel = '${f.value}';

    switch (f.key) {
      case 'co2_level':
        icon = Icons.air;
        label = 'Air Freshness (CO₂)';
        valueLabel = '${f.value.toStringAsFixed(0)} ppm';
        break;
      case 'active_load_kw':
        icon = Icons.bolt;
        label = 'Current Power Draw';
        valueLabel = '${f.value.toStringAsFixed(1)} kW';
        break;
      case 'temperature':
        icon = Icons.thermostat;
        label = 'Room Temperature';
        valueLabel = '${f.value.toStringAsFixed(1)} °C';
        break;
      case 'occupancy':
        icon = Icons.person_outline;
        label = 'People in Room';
        valueLabel = f.value >= 0.5 ? 'Occupied' : 'Empty';
        break;
      case 'humidity':
        icon = Icons.water_drop_outlined;
        label = 'Air Humidity';
        valueLabel = '${f.value.toStringAsFixed(0)} %';
        break;
    }

    final pct = (f.importance * 100).round();
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.teal),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$label • $valueLabel',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$pct% influence',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: f.importance.clamp(0.02, 1.0),
              minHeight: 8,
              backgroundColor: AppColors.canvas,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2VotingCard(RfExplanation exp) {
    final lowCount = exp.treePredictions.where((v) => v < 0.35).length;
    final medCount =
        exp.treePredictions.where((v) => v >= 0.35 && v < 0.65).length;
    final highCount = exp.treePredictions.where((v) => v >= 0.65).length;
    final avgPct = (exp.yOpt * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _stepHeader('STEP 2', 'How 100 AI Mini-Experts Voted'),
            const SizedBox(height: 4),
            const Text(
              'Each dot below is 1 Decision Tree voting on cooling effort. Tap any dot to see the questions it asked!',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
            const SizedBox(height: 12),

            // 3 Simple Vote Tally Pills
            Row(
              children: [
                Expanded(
                  child: _voteBucket(
                    'Low Cooling',
                    '$lowCount trees',
                    AppColors.optimal,
                    AppColors.optimalBg,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _voteBucket(
                    'Medium',
                    '$medCount trees',
                    AppColors.teal,
                    const Color(0xFFF0FDFA),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _voteBucket(
                    'High Cooling',
                    '$highCount trees',
                    AppColors.warning,
                    AppColors.warningBg,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Clean, friendly 20x5 mini-forest of dots (no cluttered numbers!)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (int i = 0; i < exp.treePredictions.length; i++)
                  Tooltip(
                    message:
                        'Expert #${i + 1} voted ${(exp.treePredictions[i] * 100).round()}% cooling',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        setState(() => _selectedTree = i);
                        _refreshExplanation();
                      },
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: _treeDotColor(exp.treePredictions[i]),
                          shape: BoxShape.circle,
                          border: i == exp.selectedTreeIndex
                              ? Border.all(color: AppColors.ink, width: 2.5)
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Average Vote of All 100 Experts:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '$avgPct% Cooling Effort',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _voteBucket(String label, String count, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withAlpha(120)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              count,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNeuralFlowCard(RfExplanation exp) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _stepHeader(
              'NEURAL VIEW',
              'Live AI Signal Network (Sensors → 100-Tree Forest → Blend → VFD Verdict)',
            ),
            const SizedBox(height: 4),
            const Text(
              'Watch glowing sensor signals travel left-to-right across the Random Forest ensemble layers and light up the final fan speed verdict:',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            NeuralFlowBoard(explanation: exp),
          ],
        ),
      ),
    );
  }

  Widget _buildStep3DecisionCard(RfExplanation exp) {
    final basePct = (exp.baselineSpeed * 100).round();
    final aiPct = (exp.clampedBeta * 100).round();
    final savedKw = exp.baselinePowerKw - exp.optimizedPowerKw;
    final savedPct = exp.baselinePowerKw > 0
        ? ((savedKw / exp.baselinePowerKw) * 100).round()
        : 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _stepHeader('STEP 3', 'Final Action — Old System vs. GreenNXT AI'),
            const SizedBox(height: 4),
            const Text(
              'GreenNXT blends the 100-tree cooling vote with air-freshness safety limits (20% min – 85% max).',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
            const SizedBox(height: 14),

            // Old System Bar
            _comparisonBar(
              title: 'Old Building System (Fixed ON/OFF Rule)',
              speedLabel: '$basePct% Fan • ${exp.baselinePowerKw.toStringAsFixed(2)} kW',
              fraction: exp.baselineSpeed,
              color: AppColors.warning,
            ),
            const SizedBox(height: 14),

            // GreenNXT AI Bar
            _comparisonBar(
              title: 'GreenNXT Random Forest AI (Smart Smooth Control)',
              speedLabel: '$aiPct% Fan • ${exp.optimizedPowerKw.toStringAsFixed(2)} kW',
              fraction: exp.clampedBeta,
              color: AppColors.primary,
            ),
            const SizedBox(height: 14),

            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: savedKw >= 0 ? AppColors.optimalBg : AppColors.warningBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    savedKw >= 0 ? Icons.eco : Icons.shield_outlined,
                    color: savedKw >= 0 ? AppColors.optimal : AppColors.warning,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      savedKw > 0.05
                          ? 'Result: Saves $savedPct% electricity (${savedKw.toStringAsFixed(2)} kW less) while keeping air comfortable!'
                          : 'Result: Boosts fresh air smoothly to protect occupant health & GBI compliance.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _comparisonBar({
    required String title,
    required String speedLabel,
    required double fraction,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              speedLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: fraction.clamp(0.0, 1.0),
            minHeight: 12,
            backgroundColor: AppColors.canvas,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildTechnicalMathDrawer(RfExplanation exp) {
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.functions, color: AppColors.muted),
        title: const Text(
          'Show Exact FYP 2 Formula & Model Metrics (For Lecturers / Report)',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Model Accuracy : R² = ${exp.modelR2}  |  RMSE = ${exp.modelRmse}  |  Trees B = ${exp.nEstimators}\n'
              'Ensemble Mean  : ŷ_opt = ${exp.yOpt.toStringAsFixed(4)} (Min ${exp.treeMin.toStringAsFixed(3)}, Max ${exp.treeMax.toStringAsFixed(3)}, σ ±${exp.treeStd.toStringAsFixed(3)})\n'
              'Equation (3.2) : β = clamp(0.60 × ŷ_opt + 0.40 × ((CO₂ - 600)/400), 0.20, 0.85)\n'
              'Live Calc      : β = clamp(${exp.thermalTerm.toStringAsFixed(3)} + (${exp.co2Term.toStringAsFixed(3)}), 0.20, 0.85) = ${(exp.clampedBeta * 100).toStringAsFixed(1)}%',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                height: 1.5,
                color: Color(0xFF34D399),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepHeader(String pill, String title) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.optimalBg,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            pill,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}
