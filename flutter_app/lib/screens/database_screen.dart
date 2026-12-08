import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/telemetry_models.dart';
import '../services/greennxt_service.dart';
import '../theme/app_theme.dart';

class DatabaseScreen extends StatefulWidget {
  final GreenNxtService service;
  const DatabaseScreen({super.key, required this.service});

  @override
  State<DatabaseScreen> createState() => _DatabaseScreenState();
}

class _DatabaseScreenState extends State<DatabaseScreen> {
  String _selectedTable = 'telemetry_records';
  String _modeFilter = ''; // '' = All, 'live', 'user_data'

  DatabaseTablePage? _page;
  bool _loadingTable = false;
  String? _tableError;

  bool _showSupabasePanel = false;
  final TextEditingController _uriCtrl = TextEditingController();
  bool _obscureUri = true;
  bool _migrateLocalData = true;
  bool _busyConnect = false;
  String? _connectNotice;
  bool _connectIsError = false;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _uriCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await widget.service.refreshDatabaseHistory();
    await _loadTable();
  }

  Future<void> _loadTable() async {
    if (!mounted) return;
    setState(() {
      _loadingTable = true;
      _tableError = null;
    });
    try {
      final modeParam =
          (_selectedTable == 'import_sessions' || _selectedTable == 'profiles')
              ? null
              : _modeFilter;
      final page = await widget.service.fetchDatabaseTable(
        _selectedTable,
        limit: 100,
        mode: modeParam,
      );
      if (!mounted) return;
      setState(() {
        _page = page;
        _loadingTable = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _tableError = e.toString().replaceFirst('Exception: ', '');
        _loadingTable = false;
      });
    }
  }

  Future<void> _handleTestConnection() async {
    setState(() {
      _busyConnect = true;
      _connectNotice = null;
      _connectIsError = false;
    });
    try {
      final res = await widget.service.testDatabaseConnection(_uriCtrl.text);
      if (!mounted) return;
      setState(() {
        _connectNotice =
            'Connection verified: ${res['engine']} (${res['location']})';
        _connectIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connectNotice = e.toString().replaceFirst('Exception: ', '');
        _connectIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busyConnect = false);
    }
  }

  Future<void> _handleConnectDatabase(String targetUrl) async {
    setState(() {
      _busyConnect = true;
      _connectNotice = null;
      _connectIsError = false;
    });
    try {
      final res = await widget.service.connectDatabase(
        targetUrl,
        migrateLocalData: _migrateLocalData,
      );
      final migrated = res['migrated'] as Map<String, dynamic>? ?? const {};
      final db = res['database'] as Map<String, dynamic>? ?? const {};
      final migParts = <String>[];
      if ((migrated['sessions'] as num? ?? 0) > 0) {
        migParts.add('${migrated['sessions']} datasets');
      }
      if ((migrated['telemetry'] as num? ?? 0) > 0) {
        migParts.add('${migrated['telemetry']} telemetry rows');
      }
      if ((migrated['work_orders'] as num? ?? 0) > 0) {
        migParts.add('${migrated['work_orders']} CMMS tickets');
      }
      final migText = migParts.isNotEmpty
          ? ' • Synced ${migParts.join(', ')}'
          : '';
      if (!mounted) return;
      setState(() {
        _connectNotice =
            'Connected to ${db['engine'] ?? 'Database'} (${db['location'] ?? ''})$migText';
        _connectIsError = false;
        if (targetUrl.isEmpty) {
          _showSupabasePanel = false;
        }
      });
      await _loadTable();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connectNotice = e.toString().replaceFirst('Exception: ', '');
        _connectIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busyConnect = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = widget.service.dbStatus;
    final isCloud = db?.isCloud ?? false;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Database Engine & Supabase Cloud Connection Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.table_view,
                        color: AppColors.primary, size: 22),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Database Explorer & Supabase Sync',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isCloud ? AppColors.optimalBg : AppColors.canvas,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isCloud
                              ? AppColors.primary
                              : AppColors.border,
                        ),
                      ),
                      child: Text(
                        isCloud
                            ? 'PostgreSQL / Supabase (Cloud)'
                            : 'SQLite (Local)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isCloud ? AppColors.primary : AppColors.ink,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh database',
                      icon: const Icon(Icons.refresh, size: 19),
                      onPressed: _loadAll,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  db != null
                      ? 'Active store: ${db.engine} (${db.location}). Browse raw SQL tables below or link a Supabase PostgreSQL project.'
                      : 'Browse live SQLite / Supabase tables and sync telemetry data to the cloud.',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 12),

                // 3 KPI Summary Chips
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _kpiChip(
                      'Telemetry Rows',
                      '${db?.totalRecords ?? 0}',
                      'Live: ${db?.liveRecords ?? 0} • User: ${db?.userDataRecords ?? 0}',
                    ),
                    _kpiChip(
                      'Saved Datasets',
                      '${db?.importSessions ?? 0}',
                      'Excel & Manual batches',
                    ),
                    _kpiChip(
                      'CMMS Tickets',
                      '${db?.workOrdersTotal ?? 0}',
                      'Active: ${db?.activeWorkOrders ?? 0}',
                    ),
                    _kpiChip(
                      'User Profiles',
                      '${db?.profilesCount ?? 0}',
                      'Manager / Tech / Admin',
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _busyConnect
                          ? null
                          : () => setState(
                                () => _showSupabasePanel = !_showSupabasePanel,
                              ),
                      icon: const Icon(Icons.tune_outlined, size: 18),
                      label: Text(
                        _showSupabasePanel
                            ? 'Hide Supabase Setup'
                            : (isCloud
                                ? 'Change Supabase URI'
                                : 'Connect Supabase (Cloud)'),
                      ),
                    ),
                    if (isCloud)
                      OutlinedButton.icon(
                        onPressed: _busyConnect
                            ? null
                            : () => _handleConnectDatabase(''),
                        icon: const Icon(Icons.table_view, size: 18),
                        label: const Text('Switch to Local SQLite'),
                      ),
                  ],
                ),

                if (_connectNotice != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _connectIsError
                          ? AppColors.breachBg
                          : AppColors.optimalBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _connectIsError
                            ? AppColors.breach
                            : AppColors.primary,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _connectIsError
                              ? Icons.error_outline
                              : Icons.check_circle_outline,
                          size: 18,
                          color: _connectIsError
                              ? AppColors.breach
                              : AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _connectNotice!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _connectIsError
                                  ? AppColors.breach
                                  : AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (_showSupabasePanel) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.canvas,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Quick Supabase Setup (3 Steps)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          '1. Open your Supabase project -> click Connect -> copy the Session Pooler or Direct PostgreSQL URI.\n'
                          '2. Paste it below (SSL & all 3 GreenNXT tables are configured automatically).\n'
                          '3. Click Test Connection, then Connect & Sync.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _uriCtrl,
                          obscureText: _obscureUri,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Supabase PostgreSQL URI',
                            hintText:
                                'postgresql://postgres:[YOUR-PASSWORD]@aws-0-...pooler.supabase.com:5432/postgres',
                            filled: true,
                            fillColor: AppColors.card,
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              tooltip:
                                  _obscureUri ? 'Show URI' : 'Hide URI',
                              icon: Icon(
                                _obscureUri
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                              onPressed: () =>
                                  setState(() => _obscureUri = !_obscureUri),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: _migrateLocalData,
                          onChanged: _busyConnect
                              ? null
                              : (v) => setState(
                                    () => _migrateLocalData = v ?? true,
                                  ),
                          title: const Text(
                            'Copy existing local SQLite rows to Supabase',
                            style: TextStyle(fontSize: 12),
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: _busyConnect || _uriCtrl.text.trim().isEmpty
                                  ? null
                                  : _handleTestConnection,
                              child: const Text('Test Connection'),
                            ),
                            FilledButton(
                              onPressed: _busyConnect || _uriCtrl.text.trim().isEmpty
                                  ? null
                                  : () => _handleConnectDatabase(_uriCtrl.text),
                              child: Text(
                                _busyConnect
                                    ? 'Connecting...'
                                    : 'Connect & Sync',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Live Raw Table Viewer Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Raw Table Viewer',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'telemetry_records',
                          icon: Icon(Icons.sensors, size: 16),
                          label: Text('Telemetry'),
                        ),
                        ButtonSegment(
                          value: 'import_sessions',
                          icon: Icon(Icons.dataset, size: 16),
                          label: Text('Saved Datasets'),
                        ),
                        ButtonSegment(
                          value: 'work_orders',
                          icon: Icon(Icons.build_outlined, size: 16),
                          label: Text('CMMS Tickets'),
                        ),
                        ButtonSegment(
                          value: 'profiles',
                          icon: Icon(Icons.verified_outlined, size: 16),
                          label: Text('Profiles'),
                        ),
                      ],
                      selected: {_selectedTable},
                      onSelectionChanged: (sel) {
                        setState(() => _selectedTable = sel.first);
                        _loadTable();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (_selectedTable != 'import_sessions' &&
                        _selectedTable != 'profiles') ...[
                      Wrap(
                        spacing: 6,
                        children: [
                          ChoiceChip(
                            label: const Text('All'),
                            selected: _modeFilter.isEmpty,
                            onSelected: (_) {
                              setState(() => _modeFilter = '');
                              _loadTable();
                            },
                          ),
                          ChoiceChip(
                            label: const Text('Live MCU'),
                            selected: _modeFilter == 'live',
                            onSelected: (_) {
                              setState(() => _modeFilter = 'live');
                              _loadTable();
                            },
                          ),
                          ChoiceChip(
                            label: const Text('User Data'),
                            selected: _modeFilter == 'user_data',
                            onSelected: (_) {
                              setState(() => _modeFilter = 'user_data');
                              _loadTable();
                            },
                          ),
                        ],
                      ),
                      const Spacer(),
                    ] else
                      const Spacer(),
                    if (_page != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          'Showing ${_page!.returnedCount} of ${_page!.totalCount} rows',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: (_page == null || _page!.rows.isEmpty)
                          ? null
                          : () async {
                              await Clipboard.setData(
                                ClipboardData(
                                  text: widget.service.exportTableCsv(_page!),
                                ),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Copied ${_page!.table} CSV to clipboard',
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('Copy CSV'),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Reload table',
                      icon: const Icon(Icons.refresh, size: 18),
                      onPressed: _loadTable,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_loadingTable)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_tableError != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Could not load table "$_selectedTable": $_tableError',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  )
                else if (_page == null || _page!.rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No rows stored in this table yet.',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowHeight: 38,
                      dataRowMinHeight: 36,
                      dataRowMaxHeight: 44,
                      columnSpacing: 18,
                      headingRowColor:
                          const WidgetStatePropertyAll(AppColors.canvas),
                      columns: [
                        for (final col in _page!.columns)
                          DataColumn(
                            label: Text(
                              col,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                      ],
                      rows: [
                        for (final row in _page!.rows)
                          DataRow(
                            cells: [
                              for (final col in _page!.columns)
                                DataCell(_buildCell(col, row[col])),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _kpiChip(String label, String value, String sub) {
    return Container(
      constraints: const BoxConstraints(minWidth: 165),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          Text(
            sub,
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildCell(String col, dynamic raw) {
    if (raw == null) {
      return const Text('—', style: TextStyle(fontSize: 12, color: AppColors.muted));
    }
    var text = raw.toString();
    if ((col == 'timestamp' || col == 'created_at' || col == 'dispatched_at') &&
        text.length >= 19 &&
        text.contains('T')) {
      text = text.substring(0, 19).replaceFirst('T', ' ');
    }

    if (col == 'role') {
      final lower = text.toLowerCase();
      Color fg = AppColors.ink;
      Color bg = AppColors.canvas;
      if (lower == 'manager') {
        fg = AppColors.optimal;
        bg = AppColors.optimalBg;
      } else if (lower == 'system_admin') {
        fg = AppColors.pzemBlue;
        bg = AppColors.canvas;
      } else if (lower == 'technician') {
        fg = AppColors.warning;
        bg = AppColors.warningBg;
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: fg.withAlpha(80)),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      );
    }

    if (col == 'gbi_status' || col == 'severity' || col == 'status') {
      final upper = text.toUpperCase();
      Color fg = AppColors.ink;
      Color bg = AppColors.canvas;
      if (upper == 'OPTIMAL' || upper == 'RESOLVED') {
        fg = AppColors.optimal;
        bg = AppColors.optimalBg;
      } else if (upper == 'WARNING' || upper == 'HIGH' || upper == 'ACTIVE' || upper == 'MEDIUM') {
        fg = AppColors.warning;
        bg = AppColors.warningBg;
      } else if (upper == 'BREACH' || upper == 'CRITICAL' || upper == 'PENDING') {
        fg = AppColors.breach;
        bg = AppColors.breachBg;
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      );
    }

    return Text(
      text,
      style: const TextStyle(fontSize: 12, color: AppColors.ink),
    );
  }
}
