import 'package:flutter_test/flutter_test.dart';

import 'package:frenooze/app.dart';
import 'package:frenooze/core/platform/device_time_provider.dart';
import 'package:frenooze/core/theme/theme_mode_controller.dart';
import 'package:frenooze/features/data_management/domain/repositories/data_management_repository.dart';
import 'package:frenooze/features/data_management/domain/usecases/apply_sleep_data_import.dart';
import 'package:frenooze/features/data_management/domain/usecases/export_sleep_data.dart';
import 'package:frenooze/features/data_management/domain/usecases/preview_sleep_data_import.dart';
import 'package:frenooze/features/data_management/presentation/bloc/data_management_bloc.dart';
import 'package:frenooze/features/sleep_history/presentation/bloc/history_bloc.dart';
import 'package:frenooze/features/sleep_session/domain/entities/sleep_session.dart';
import 'package:frenooze/features/sleep_session/domain/repositories/sleep_session_repository.dart';
import 'package:frenooze/features/sleep_session/domain/usecases/delete_sleep_session.dart';
import 'package:frenooze/features/sleep_session/domain/usecases/end_sleep_session.dart';
import 'package:frenooze/features/sleep_session/domain/usecases/get_active_sleep_session.dart';
import 'package:frenooze/features/sleep_session/domain/usecases/get_sleep_session_by_id.dart';
import 'package:frenooze/features/sleep_session/domain/usecases/get_sleep_sessions.dart';
import 'package:frenooze/features/sleep_session/domain/usecases/recover_active_session.dart';
import 'package:frenooze/features/sleep_session/domain/usecases/start_sleep_session.dart';
import 'package:frenooze/features/sleep_session/domain/usecases/update_sleep_session.dart';
import 'package:frenooze/features/sleep_session/presentation/bloc/sleep_session_bloc.dart';
import 'package:frenooze/features/statistics/domain/usecases/get_sleep_statistics.dart';
import 'package:frenooze/features/statistics/presentation/bloc/statistics_bloc.dart';
import 'package:frenooze/features/wake_up/domain/entities/wake_up_status.dart';
import 'package:frenooze/features/wake_up/domain/repositories/wake_up_repository.dart';
import 'package:frenooze/features/wake_up/domain/services/wake_up_hardware.dart';
import 'package:frenooze/features/wake_up/domain/usecases/activate_wake_up_mode.dart';
import 'package:frenooze/features/wake_up/domain/usecases/close_wake_up_mode.dart';
import 'package:frenooze/features/wake_up/domain/usecases/restore_wake_up_state.dart';
import 'package:frenooze/features/wake_up/presentation/bloc/wake_up_bloc.dart';

class _FakeSleepSessionRepository implements SleepSessionRepository {
  @override
  Future<SleepSession?> getActiveSession() async => null;

  @override
  Future<SleepSession?> getById(String id) async => null;

  @override
  Future<List<SleepSession>> getAll() async => <SleepSession>[];

  @override
  Future<void> insert(SleepSession session) async {}

  @override
  Future<void> update(SleepSession session) async {}

  @override
  Future<void> delete(String id) async {}
}

class _FakeDeviceTimeProvider implements DeviceTimeProvider {
  @override
  Future<DeviceTimeSnapshot> capture() async => throw UnimplementedError();
}

class _FakeWakeUpRepository implements WakeUpRepository {
  @override
  Future<WakeUpStatus> getActive() async => WakeUpStatus.inactive();

  @override
  Future<WakeUpStatus> markActive(String relatedSessionId) async =>
      WakeUpStatus(
        isActive: true,
        activatedAtUtc: DateTime.utc(2026),
        relatedSessionId: relatedSessionId,
        updatedAtUtc: DateTime.utc(2026),
      );

  @override
  Future<WakeUpStatus> markInactive() async => WakeUpStatus.inactive();
}

class _FakeWakeUpHardware implements WakeUpHardware {
  @override
  Future<void> startVibration() async {}

  @override
  Future<void> stopVibration() async {}

  @override
  Future<void> keepScreenOn() async {}

  @override
  Future<void> releaseScreenOn() async {}
}

class _FakeDataManagementRepository implements DataManagementRepository {
  @override
  Future<List<SleepSession>> getAllSessions() async => <SleepSession>[];

  @override
  Future<String?> getActiveSessionId() async => null;

  @override
  Future<Set<String>> getExistingIds() async => <String>{};

  @override
  Future<void> replaceAll(List<SleepSession> sessions) async {}

  @override
  Future<int> insertMissing(List<SleepSession> sessions) async => 0;
}

/// Repository for the wake-up estimate tests: a seeded history plus a
/// mutable active session driven through the real start/end use cases.
class _EstimateRepository implements SleepSessionRepository {
  _EstimateRepository({this.seed = const <SleepSession>[]});

  final List<SleepSession> seed;
  SleepSession? _active;

  @override
  Future<SleepSession?> getActiveSession() async => _active;

  @override
  Future<SleepSession?> getById(String id) async {
    if (_active?.id == id) {
      return _active;
    }
    for (final SleepSession session in seed) {
      if (session.id == id) {
        return session;
      }
    }
    return null;
  }

  @override
  Future<List<SleepSession>> getAll() async => <SleepSession>[
        ?_active,
        ...seed,
      ];

  @override
  Future<void> insert(SleepSession session) async {
    _active = session;
  }

  @override
  Future<void> update(SleepSession session) async {
    if (_active?.id == session.id && session.endedAtUtc != null) {
      _active = null;
    }
  }

  @override
  Future<void> delete(String id) async {}
}

/// Deterministic clock: first capture 2026-11-30 22:00 UTC (session start),
/// the next one nine hours later (wake-up) so wall and monotonic deltas
/// agree. `elapsedRealtimeMs` mirrors the wall clock on purpose — the fake
/// has no real monotonic source.
class _EstimateTimeProvider implements DeviceTimeProvider {
  int _captures = 0;

  @override
  Future<DeviceTimeSnapshot> capture() async {
    final DateTime utcNow = DateTime.utc(2026, 11, 30, 22).add(
      Duration(hours: 9 * _captures),
    );
    _captures += 1;
    return DeviceTimeSnapshot(
      utcNow: utcNow,
      timezoneIanaId: 'Asia/Jakarta',
      offsetMinutes: 420,
      elapsedRealtimeMs: utcNow.millisecondsSinceEpoch,
      bootCount: 1,
    );
  }
}

/// Completed session 8 hours long, started ~20 h ago so it always falls
/// inside the trailing 7-day window whenever the suite runs.
SleepSession _eightHourSeed() {
  final DateTime now = DateTime.now().toUtc();
  return SleepSession(
    id: 'seed',
    startedAtUtc: now.subtract(const Duration(hours: 20)),
    endedAtUtc: now.subtract(const Duration(hours: 12)),
    startTimezone: 'Asia/Jakarta',
    endTimezone: 'Asia/Jakarta',
    startOffsetMinutes: 420,
    endOffsetMinutes: 420,
    startElapsedMs: 0,
    startBootCount: 1,
    createdAtUtc: now.subtract(const Duration(hours: 20)),
    updatedAtUtc: now.subtract(const Duration(hours: 12)),
  );
}

/// Pumps frames without `pumpAndSettle`: the active card starts a 1 s
/// ticker that would keep the scheduler busy forever.
Future<void> _pumpFrames(WidgetTester tester, {int frames = 8}) async {
  for (int i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// Boots the full app around a sleeping-capable bloc so tests can drive
/// start/end events directly (the fake clock fixes the estimate at 13:00).
Future<SleepSessionBloc> _pumpEstimateApp(
  WidgetTester tester,
  _EstimateRepository repository,
) async {
  final _EstimateTimeProvider timeProvider = _EstimateTimeProvider();
  final SleepSessionBloc sleepBloc = SleepSessionBloc(
    startSleepSession: StartSleepSession(
      repository: repository,
      timeProvider: timeProvider,
    ),
    endSleepSession: EndSleepSession(
      repository: repository,
      timeProvider: timeProvider,
    ),
    getActiveSleepSession: GetActiveSleepSession(repository: repository),
    updateSleepSession: UpdateSleepSession(repository: repository),
    deleteSleepSession: DeleteSleepSession(repository: repository),
    recoverActiveSession: RecoverActiveSession(repository: repository),
  );
  addTearDown(sleepBloc.close);

  final WakeUpBloc wakeBloc = WakeUpBloc(
    activateWakeUpMode: ActivateWakeUpMode(
      repository: _FakeWakeUpRepository(),
      hardware: _FakeWakeUpHardware(),
    ),
    closeWakeUpMode: CloseWakeUpMode(
      repository: _FakeWakeUpRepository(),
      hardware: _FakeWakeUpHardware(),
    ),
    restoreWakeUpState: RestoreWakeUpState(
      repository: _FakeWakeUpRepository(),
    ),
  );
  addTearDown(wakeBloc.close);

  final HistoryBloc historyBloc = HistoryBloc(
    getSleepSessions: GetSleepSessions(repository: repository),
    getSleepSessionById: GetSleepSessionById(repository: repository),
    updateSleepSession: UpdateSleepSession(repository: repository),
    deleteSleepSession: DeleteSleepSession(repository: repository),
  );
  addTearDown(historyBloc.close);

  final StatisticsBloc statisticsBloc = StatisticsBloc(
    getSleepStatistics: GetSleepStatistics(repository: repository),
  );
  addTearDown(statisticsBloc.close);

  final DataManagementBloc dataManagementBloc = DataManagementBloc(
    exportSleepData: ExportSleepData(repository: repository),
    previewSleepDataImport: PreviewSleepDataImport(
      repository: _FakeDataManagementRepository(),
    ),
    applySleepDataImport: ApplySleepDataImport(
      repository: _FakeDataManagementRepository(),
    ),
  );
  addTearDown(dataManagementBloc.close);

  await tester.pumpWidget(
    FrenoozeApp(
      themeModeController: ThemeModeController(),
      sleepSessionBloc: sleepBloc,
      wakeUpBloc: wakeBloc,
      historyBloc: historyBloc,
      statisticsBloc: statisticsBloc,
      dataManagementBloc: dataManagementBloc,
      getSleepStatistics: GetSleepStatistics(repository: repository),
    ),
  );
  await tester.pumpAndSettle();
  return sleepBloc;
}

void main() {
  testWidgets('Dashboard renders sleep action card', (
    WidgetTester tester,
  ) async {
    final SleepSessionBloc sleepBloc = SleepSessionBloc(
      startSleepSession: StartSleepSession(
        repository: _FakeSleepSessionRepository(),
        timeProvider: _FakeDeviceTimeProvider(),
      ),
      endSleepSession: EndSleepSession(
        repository: _FakeSleepSessionRepository(),
        timeProvider: _FakeDeviceTimeProvider(),
      ),
      getActiveSleepSession: GetActiveSleepSession(
        repository: _FakeSleepSessionRepository(),
      ),
      updateSleepSession: UpdateSleepSession(
        repository: _FakeSleepSessionRepository(),
      ),
      deleteSleepSession: DeleteSleepSession(
        repository: _FakeSleepSessionRepository(),
      ),
      recoverActiveSession: RecoverActiveSession(
        repository: _FakeSleepSessionRepository(),
      ),
    );
    addTearDown(sleepBloc.close);

    final _FakeWakeUpRepository wakeRepo = _FakeWakeUpRepository();
    final WakeUpBloc wakeBloc = WakeUpBloc(
      activateWakeUpMode: ActivateWakeUpMode(
        repository: wakeRepo,
        hardware: _FakeWakeUpHardware(),
      ),
      closeWakeUpMode: CloseWakeUpMode(
        repository: wakeRepo,
        hardware: _FakeWakeUpHardware(),
      ),
      restoreWakeUpState: RestoreWakeUpState(repository: wakeRepo),
    );
    addTearDown(wakeBloc.close);

    final _FakeSleepSessionRepository historyRepo = _FakeSleepSessionRepository();
    final HistoryBloc historyBloc = HistoryBloc(
      getSleepSessions: GetSleepSessions(repository: historyRepo),
      getSleepSessionById: GetSleepSessionById(repository: historyRepo),
      updateSleepSession: UpdateSleepSession(repository: historyRepo),
      deleteSleepSession: DeleteSleepSession(repository: historyRepo),
    );
    addTearDown(historyBloc.close);

    final StatisticsBloc statisticsBloc = StatisticsBloc(
      getSleepStatistics: GetSleepStatistics(repository: historyRepo),
    );
    addTearDown(statisticsBloc.close);

    // Minimal DataManagementBloc for shell wiring; export/import paths are
    // exercised separately from this dashboard smoke test.
    final DataManagementBloc dataManagementBloc = DataManagementBloc(
      exportSleepData: ExportSleepData(repository: historyRepo),
      previewSleepDataImport: PreviewSleepDataImport(
        repository: _FakeDataManagementRepository(),
      ),
      applySleepDataImport: ApplySleepDataImport(
        repository: _FakeDataManagementRepository(),
      ),
    );
    addTearDown(dataManagementBloc.close);

    await tester.pumpWidget(
      FrenoozeApp(
        themeModeController: ThemeModeController(),
        sleepSessionBloc: sleepBloc,
        wakeUpBloc: wakeBloc,
        historyBloc: historyBloc,
        statisticsBloc: statisticsBloc,
        dataManagementBloc: dataManagementBloc,
        getSleepStatistics: GetSleepStatistics(repository: historyRepo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Saya mau tidur'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Estimasi Bangun'), findsNothing);
  });

  testWidgets('Wake-up estimate shows while sleeping and hides after wake', (
    WidgetTester tester,
  ) async {
    final _EstimateRepository repository = _EstimateRepository(
      seed: <SleepSession>[_eightHourSeed()],
    );
    final SleepSessionBloc sleepBloc =
        await _pumpEstimateApp(tester, repository);

    // Idle: no estimate card.
    expect(find.text('Estimasi Bangun'), findsNothing);

    sleepBloc.add(const StartSleepRequested());
    await _pumpFrames(tester);

    // Start 22:00 UTC + 8 h average = 06:00 UTC = 13:00 (WIB, offset 420).
    expect(find.text('Sedang tidur'), findsOneWidget);
    expect(find.text('Estimasi Bangun'), findsOneWidget);
    expect(find.text('13:00'), findsOneWidget);
    expect(find.text('Rata-rata 7 hari · 8j 0m'), findsOneWidget);

    sleepBloc.add(const EndSleepRequested());
    await _pumpFrames(tester);

    // Wake-up drops the display-only estimate with the active card.
    expect(find.text('Estimasi Bangun'), findsNothing);
    expect(find.text('Sedang tidur'), findsNothing);
  });

  testWidgets('Wake-up estimate stays hidden without 7-day data', (
    WidgetTester tester,
  ) async {
    final _EstimateRepository repository = _EstimateRepository();
    final SleepSessionBloc sleepBloc =
        await _pumpEstimateApp(tester, repository);

    sleepBloc.add(const StartSleepRequested());
    await _pumpFrames(tester);

    expect(find.text('Sedang tidur'), findsOneWidget);
    expect(find.text('Estimasi Bangun'), findsNothing);
  });
}
