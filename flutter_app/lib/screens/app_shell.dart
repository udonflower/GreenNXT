import 'package:flutter/material.dart';
import '../models/telemetry_models.dart';
import '../services/greennxt_service.dart';
import '../theme/app_theme.dart';
import '../widgets/twin3d/twin_scene.dart';
import 'ai_brain_screen.dart';
import 'cmms_screen.dart';
import 'database_screen.dart';
import 'forecast_screen.dart';
import 'gbi_screen.dart';
import 'hardware_screen.dart';
import 'home_twin_screen.dart';
import 'studio_screen.dart';

class AppShell extends StatefulWidget {
  final GreenNxtService service;
  const AppShell({super.key, required this.service});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  int _narrowForecastSubTab = 0;
  TwinNode? _selectedNode;

  void _openStudio(bool wide) {
    setState(() {
      _index = wide ? 4 : 3;
    });
  }

  void _openAiBrain(bool wide) {
    setState(() {
      if (wide) {
        _index = 1;
      } else {
        _index = 2;
        _narrowForecastSubTab = 1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.service,
      builder: (context, _) {
        final s = widget.service;
        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1000;
            final widePages = [
              HomeTwinScreen(
                service: s,
                selectedNode: _selectedNode,
                onNodeSelected: (n) => setState(() => _selectedNode = n),
                onOpenStudio: () => _openStudio(true),
                onOpenAiBrain: () => _openAiBrain(true),
              ),
              AiBrainScreen(service: s),
              GbiScreen(service: s),
              ForecastScreen(service: s),
              StudioScreen(service: s),
              DatabaseScreen(service: s),
              CmmsScreen(service: s),
              HardwareScreen(service: s),
            ];
            final narrowPages = [
              HomeTwinScreen(
                service: s,
                selectedNode: _selectedNode,
                onNodeSelected: (n) => setState(() => _selectedNode = n),
                onOpenStudio: () => _openStudio(false),
                onOpenAiBrain: () => _openAiBrain(false),
              ),
              GbiScreen(service: s),
              ForecastBrainTabs(
                key: ValueKey(_narrowForecastSubTab),
                service: s,
                initialIndex: _narrowForecastSubTab,
              ),
              DataMcuScreen(service: s),
              CmmsScreen(service: s),
            ];

            final activePages = wide ? widePages : narrowPages;
            final clampedIndex = _index.clamp(0, activePages.length - 1);

            return Scaffold(
              appBar: AppBar(
                leadingWidth: 52,
                leading: Padding(
                  padding: const EdgeInsets.only(left: 14, top: 10, bottom: 10),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'GN',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'GreenNXT',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      s.buildingLabel,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                actions: [
                  if (wide) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: _modeSelector(s),
                    ),
                    const SizedBox(width: 4),
                  ],
                  IconButton(
                    tooltip: 'Backend Settings',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: _showSettingsDialog,
                  ),
                ],
                bottom: wide
                    ? const PreferredSize(
                        preferredSize: Size.fromHeight(1),
                        child: Divider(height: 1, color: AppColors.border),
                      )
                    : PreferredSize(
                        preferredSize: const Size.fromHeight(52),
                        child: Container(
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: AppColors.border),
                            ),
                          ),
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                          width: double.infinity,
                          child: _modeSelector(s),
                        ),
                      ),
              ),
              body: wide
                  ? Row(
                      children: [
                        _SideRail(
                          selectedIndex: clampedIndex,
                          pendingCount: s.pendingWorkOrderCount,
                          onSelect: (i) => setState(() => _index = i),
                        ),
                        Expanded(child: activePages[clampedIndex]),
                      ],
                    )
                  : activePages[clampedIndex],
              bottomNavigationBar: wide
                  ? null
                  : NavigationBar(
                      backgroundColor: AppColors.card,
                      selectedIndex: clampedIndex,
                      onDestinationSelected: (i) => setState(() {
                        _index = i;
                        if (i == 2) _narrowForecastSubTab = 0;
                      }),
                      destinations: [
                        const NavigationDestination(
                          icon: Icon(Icons.view_in_ar_outlined),
                          selectedIcon: Icon(Icons.view_in_ar),
                          label: '3D Twin',
                        ),
                        const NavigationDestination(
                          icon: Icon(Icons.verified_outlined),
                          selectedIcon: Icon(Icons.verified),
                          label: 'GBI',
                        ),
                        const NavigationDestination(
                          icon: Icon(Icons.bolt_outlined),
                          selectedIcon: Icon(Icons.bolt),
                          label: 'Forecast',
                        ),
                        const NavigationDestination(
                          icon: Icon(Icons.tune_outlined),
                          selectedIcon: Icon(Icons.tune),
                          label: 'Data/MCU',
                        ),
                        NavigationDestination(
                          icon: Badge(
                            isLabelVisible: s.pendingWorkOrderCount > 0,
                            label: Text('${s.pendingWorkOrderCount}'),
                            child: const Icon(Icons.build_outlined),
                          ),
                          selectedIcon: const Icon(Icons.build),
                          label: 'CMMS',
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );
  }

  Widget _modeSelector(GreenNxtService s) {
    return SegmentedButton<OperatingMode>(
      segments: const [
        ButtonSegment(
          value: OperatingMode.live,
          icon: Icon(Icons.sensors, size: 16),
          label: Text('Live MCU'),
        ),
        ButtonSegment(
          value: OperatingMode.userData,
          icon: Icon(Icons.edit_note, size: 16),
          label: Text('User Data'),
        ),
      ],
      selected: {s.mode},
      onSelectionChanged: (val) => s.setMode(val.first),
    );
  }

  void _showSettingsDialog() {
    final ctrl = TextEditingController(text: widget.service.backendUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Python Backend URL'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'http://127.0.0.1:8000',
            labelText: 'FastAPI Endpoint',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              widget.service.setBackendUrl(ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _SideRail extends StatelessWidget {
  final int selectedIndex;
  final int pendingCount;
  final ValueChanged<int> onSelect;

  const _SideRail({
    required this.selectedIndex,
    required this.pendingCount,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.view_in_ar, '3D Digital Twin'),
      (Icons.psychology_outlined, 'AI Brain (RF)'),
      (Icons.verified_outlined, 'GBI Scoreboard'),
      (Icons.bolt_outlined, 'AI Energy Forecast'),
      (Icons.edit_note, 'User Data Studio'),
      (Icons.table_view, 'Database Viewer'),
      (Icons.build_outlined, 'CMMS Work Orders'),
      (Icons.memory_outlined, 'Hardware & JSON'),
    ];

    return Container(
      width: 220,
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              'NAVIGATION',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: AppColors.muted,
              ),
            ),
          ),
          for (int i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onSelect(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: selectedIndex == i
                        ? AppColors.optimalBg
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        items[i].$1,
                        size: 18,
                        color: selectedIndex == i
                            ? AppColors.primary
                            : AppColors.muted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          items[i].$2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selectedIndex == i
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selectedIndex == i
                                ? AppColors.primary
                                : AppColors.ink,
                          ),
                        ),
                      ),
                      if (i == 6 && pendingCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.breachBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$pendingCount',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.breach,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ForecastBrainTabs extends StatelessWidget {
  final GreenNxtService service;
  final int initialIndex;

  const ForecastBrainTabs({
    super.key,
    required this.service,
    this.initialIndex = 0,
  });

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialIndex.clamp(0, 1),
      child: Column(
        children: [
          const Material(
            color: AppColors.card,
            child: TabBar(
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.muted,
              indicatorColor: AppColors.primary,
              tabs: [
                Tab(text: 'Energy Chart'),
                Tab(text: 'AI Brain (RF)'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                ForecastScreen(service: service),
                AiBrainScreen(service: service),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DataMcuScreen extends StatelessWidget {
  final GreenNxtService service;
  const DataMcuScreen({super.key, required this.service});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const Material(
            color: AppColors.card,
            child: TabBar(
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.muted,
              indicatorColor: AppColors.primary,
              tabs: [
                Tab(text: 'Studio'),
                Tab(text: 'Database'),
                Tab(text: 'Hardware'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                StudioScreen(service: service),
                DatabaseScreen(service: service),
                HardwareScreen(service: service),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
