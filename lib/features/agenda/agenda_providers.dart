import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/notifications/alarm_service.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/notifications/reminder_scheduler.dart';
import '../../core/providers.dart';
import 'data/agenda_repository.dart';

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

final alarmServiceProvider = Provider<AlarmService>((ref) {
  final service = AlarmService();
  ref.onDispose(service.dispose);
  return service;
});

final reminderSchedulerProvider = Provider<ReminderScheduler>((ref) {
  return PluginReminderScheduler(
    ref.watch(notificationServiceProvider),
    ref.watch(alarmServiceProvider),
  );
});

final agendaRepositoryProvider = Provider<AgendaRepository>((ref) {
  return AgendaRepository(
    ref.watch(databaseProvider),
    ref.watch(reminderSchedulerProvider),
  );
});

final allEventsProvider = StreamProvider<List<Event>>((ref) {
  return ref.watch(agendaRepositoryProvider).watchEvents();
});

class AgendaUiState {
  const AgendaUiState({
    required this.selectedDay,
    this.view = AgendaViewMode.week,
  });

  final DateTime selectedDay;
  final AgendaViewMode view;

  AgendaUiState copyWith({DateTime? selectedDay, AgendaViewMode? view}) {
    return AgendaUiState(
      selectedDay: selectedDay ?? this.selectedDay,
      view: view ?? this.view,
    );
  }
}

enum AgendaViewMode { day, week, month }

class AgendaUiNotifier extends Notifier<AgendaUiState> {
  @override
  AgendaUiState build() {
    final now = DateTime.now();
    return AgendaUiState(
      selectedDay: DateTime(now.year, now.month, now.day),
    );
  }

  void selectDay(DateTime day) {
    state = state.copyWith(
      selectedDay: DateTime(day.year, day.month, day.day),
    );
  }

  void setView(AgendaViewMode view) {
    state = state.copyWith(view: view);
  }

  void shift(int days) {
    state = state.copyWith(
      selectedDay: state.selectedDay.add(Duration(days: days)),
    );
  }

  void shiftMonth(int months) {
    final d = state.selectedDay;
    state = state.copyWith(selectedDay: DateTime(d.year, d.month + months, 1));
  }
}

final agendaUiProvider =
    NotifierProvider<AgendaUiNotifier, AgendaUiState>(AgendaUiNotifier.new);
