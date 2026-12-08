import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/telemetry_models.dart';
import '../services/greennxt_service.dart';
import '../theme/app_theme.dart';
import '../utils/web_file_helper.dart';

class StudioScreen extends StatefulWidget {
  final GreenNxtService service;
  const StudioScreen({super.key, required this.service});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final _tempCtrl = TextEditingController(text: '24.5');
  final _humCtrl = TextEditingController(text: '55.0');
  final _co2Ctrl = TextEditingController(text: '620');
  final _loadCtrl = TextEditingController(text: '5.4');
  int _userOccupancy = 1;
  bool _importing = false;

  @override
  void dispose() {
    _tempCtrl.dispose();
    _humCtrl.dispose();
    _co2Ctrl.dispose();
    _loadCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleFileUpload() async {
    setState(() => _importing = true);
    try {
      final picked = await pickUserDataFile();
      if (picked == null) {
        if (mounted) setState(() => _importing = false);
        return;
      }
      final msg = await widget.service.importUserDataFile(
        picked.name,
        picked.bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.breach,
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.service.userRecords;
    final importSummary = widget.service.lastImportSummary;
    final dbStatus = widget.service.dbStatus;
    final savedSessions = widget.service.savedSessions;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Excel / CSV Template Download & Upload Card
        Card(
          color: AppColors.optimalBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: AppColors.primary.withAlpha(110), width: 1.2),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.table_view, color: AppColors.primary, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Import User Data File (.xlsx / .csv)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  '1. Download the GreenNXT Excel template, fill in your collected readings, then 2. Upload it here to feed all rows directly into the Random Forest AI.',
                  style: TextStyle(fontSize: 12, color: AppColors.ink),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        downloadTemplateUrl(
                          widget.service.templateDownloadUrl,
                          'GreenNXT User Data.xlsx',
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Downloading GreenNXT User Data.xlsx template...'),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.card,
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                      ),
                      icon: const Icon(Icons.download, size: 18),
                      label: const Text('Download Template (.xlsx)'),
                    ),
                    FilledButton.icon(
                      onPressed: _importing ? null : _handleFileUpload,
                      icon: _importing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.upload_file, size: 18),
                      label: Text(
                        _importing
                            ? 'Analyzing File...'
                            : 'Upload Filled File (.xlsx / .csv)',
                      ),
                    ),
                  ],
                ),
                if (importSummary != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.primary),
                    ),
                    child: Text(
                      importSummary,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Database Storage & Saved Datasets Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.dataset,
                        color: AppColors.primary, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Database History & Saved Datasets',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (dbStatus != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.optimalBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.primary.withAlpha(90),
                          ),
                        ),
                        child: Text(
                          '${dbStatus.engine} • ${dbStatus.totalRecords} rows',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Refresh database history',
                      icon: const Icon(Icons.refresh, size: 18),
                      onPressed: widget.service.refreshDatabaseHistory,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  dbStatus != null
                      ? 'Persisted in ${dbStatus.engine} (${dbStatus.location}) • ${dbStatus.importSessions} saved datasets • ${dbStatus.workOrdersTotal} CMMS tickets. Reload any past upload below.'
                      : 'Every uploaded Excel/CSV file and telemetry reading is saved automatically to the GreenNXT database.',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 10),
                if (savedSessions.isEmpty)
                  const Text(
                    'No saved datasets yet. Upload an Excel/CSV file above to persist it to the database.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  )
                else
                  ...savedSessions.take(6).map((s) {
                    final dt = s.createdAt.toLocal();
                    final dateStr =
                        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
                        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            s.source == 'excel_upload'
                                ? Icons.description_outlined
                                : Icons.edit_note,
                            color: AppColors.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.filename,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${s.rowsCount} rows • Saved ${s.energySavingsPct.toStringAsFixed(1)}% energy • GBI CO₂ ${s.gbiCo2UptimePct.toStringAsFixed(0)}% • $dateStr',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () async {
                              try {
                                final msg = await widget.service
                                    .loadSavedSession(s.id);
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(msg)),
                                );
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: AppColors.breach,
                                    content: Text(e.toString()),
                                  ),
                                );
                              }
                            },
                            child: const Text('Load'),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Delete saved dataset',
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: AppColors.muted,
                            ),
                            onPressed: () =>
                                widget.service.deleteSavedSession(s.id),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3. Manual Single-Row Entry Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Manual Collected Data Entry',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Or key in individual field readings to run Random Forest VFD modulation, GBI check, and CMMS rules.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _numField(_tempCtrl, 'Temp (°C)')),
                    const SizedBox(width: 10),
                    Expanded(child: _numField(_humCtrl, 'Humidity (%)')),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _numField(_co2Ctrl, 'CO₂ (ppm)')),
                    const SizedBox(width: 10),
                    Expanded(child: _numField(_loadCtrl, 'Load (kW)')),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Occupancy:',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    ChoiceChip(
                      label: const Text('Occupied (1)'),
                      selected: _userOccupancy == 1,
                      onSelected: (_) => setState(() => _userOccupancy = 1),
                    ),
                    ChoiceChip(
                      label: const Text('Vacant (0)'),
                      selected: _userOccupancy == 0,
                      onSelected: (_) => setState(() => _userOccupancy = 0),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () async {
                        final t = double.tryParse(_tempCtrl.text) ?? 24.5;
                        final h = double.tryParse(_humCtrl.text) ?? 55.0;
                        final c = double.tryParse(_co2Ctrl.text) ?? 620.0;
                        final l = double.tryParse(_loadCtrl.text) ?? 5.4;
                        widget.service.setMode(OperatingMode.userData);
                        await widget.service.submitTelemetry(
                          temperature: t,
                          humidity: h,
                          co2Level: c,
                          occupancy: _userOccupancy,
                          activeLoadKw: l,
                          targetMode: OperatingMode.userData,
                        );
                      },
                      icon: const Icon(Icons.add_chart),
                      label: const Text('Analyze Entry'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        widget.service.setMode(OperatingMode.userData);
                        await widget.service.loadSampleUserDataset();
                      },
                      icon: const Icon(Icons.dataset),
                      label: const Text('Load Sample Dataset'),
                    ),
                    OutlinedButton.icon(
                      onPressed: rows.isEmpty
                          ? null
                          : () async {
                              await Clipboard.setData(
                                ClipboardData(
                                  text: widget.service.exportUserCsv(),
                                ),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Copied User Data CSV to clipboard'),
                                ),
                              );
                            },
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy CSV'),
                    ),
                    if (rows.isNotEmpty)
                      TextButton(
                        onPressed: widget.service.clearUserRecords,
                        child: const Text('Clear'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3. Evaluated Results Table
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: rows.isEmpty
                ? const Text(
                    'No User Data rows yet. Upload your filled GreenNXT User Data.xlsx above, key in a reading, or tap "Load Sample Dataset".',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('#')),
                        DataColumn(label: Text('Temp')),
                        DataColumn(label: Text('RH')),
                        DataColumn(label: Text('CO₂')),
                        DataColumn(label: Text('Occ')),
                        DataColumn(label: Text('AI β')),
                        DataColumn(label: Text('Base kW')),
                        DataColumn(label: Text('AI kW')),
                        DataColumn(label: Text('GBI')),
                      ],
                      rows: [
                        for (int i = 0; i < rows.length; i++)
                          DataRow(
                            cells: [
                              DataCell(Text('${i + 1}')),
                              DataCell(
                                Text('${rows[i].temperature.toStringAsFixed(1)}°C'),
                              ),
                              DataCell(
                                Text('${rows[i].humidity.toStringAsFixed(1)}%'),
                              ),
                              DataCell(
                                Text('${rows[i].co2Level.toStringAsFixed(0)} ppm'),
                              ),
                              DataCell(Text('${rows[i].occupancy}')),
                              DataCell(
                                Text(
                                  '${(rows[i].vfdModulationBeta * 100).toStringAsFixed(0)}%',
                                ),
                              ),
                              DataCell(
                                Text(rows[i].baselinePowerKw.toStringAsFixed(2)),
                              ),
                              DataCell(
                                Text(rows[i].optimizedPowerKw.toStringAsFixed(2)),
                              ),
                              DataCell(
                                Text(
                                  rows[i].gbiStatus,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.statusColor(rows[i].gbiStatus),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _numField(TextEditingController ctrl, String label) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    );
  }
}
