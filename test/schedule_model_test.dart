import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/data/models/schedule_model.dart';
import 'package:todo_app/data/models/workspace_models.dart';

void main() {
  group('ScheduleModel — per-day time ranges & weekly repeat toggle', () {
    test('occursOnDate respects isRecurring=false for multi-day schedule (current week only)', () {
      // Anchor: Thứ 4 ngày 02/12/2026 (tuần 30/11 -> 06/12/2026)
      final schedule = ScheduleModel(
        id: 's1',
        userId: 'u1',
        title: 'Lập trình di động',
        dayOfWeek: 3,
        scheduleDate: '2026-12-02',
        isRecurring: false,
        repeatDays: const [1, 2, 3, 4], // T2, T3, T4, T5
        startTime: '07:00',
        endTime: '11:00',
        dayTimeRanges: const {
          1: DayTimeRange(startTime: '07:00', endTime: '11:00'),
          2: DayTimeRange(startTime: '13:00', endTime: '17:00'),
          3: DayTimeRange(startTime: '07:00', endTime: '11:00'),
          4: DayTimeRange(startTime: '13:00', endTime: '17:00'),
        },
        updatedAt: 1,
      );

      // Trong tuần 30/11 - 06/12/2026: T2..T5 hiện, T6 không hiện
      expect(schedule.occursOnDate(DateTime(2026, 11, 30)), isTrue); // T2
      expect(schedule.occursOnDate(DateTime(2026, 12, 1)), isTrue); // T3
      expect(schedule.occursOnDate(DateTime(2026, 12, 2)), isTrue); // T4
      expect(schedule.occursOnDate(DateTime(2026, 12, 3)), isTrue); // T5
      expect(schedule.occursOnDate(DateTime(2026, 12, 4)), isFalse); // T6

      // Sang tuần sau (07/12 - 13/12/2026): KHÔNG hiện vì isRecurring = false
      expect(schedule.occursOnDate(DateTime(2026, 12, 7)), isFalse); // T2 tuần sau
      expect(schedule.occursOnDate(DateTime(2026, 12, 8)), isFalse); // T3 tuần sau

      // Khung giờ riêng từng thứ hoạt động chính xác
      expect(schedule.timeRangeForWeekday(1)?.formatted, '07:00 - 11:00');
      expect(schedule.timeRangeForWeekday(2)?.formatted, '13:00 - 17:00');
      expect(schedule.timeRangeForWeekday(3)?.formatted, '07:00 - 11:00');
      expect(schedule.timeRangeForWeekday(4)?.formatted, '13:00 - 17:00');
    });

    test('occursOnDate repeats weekly when isRecurring=true', () {
      final schedule = ScheduleModel(
        id: 's2',
        userId: 'u1',
        title: 'Họp nhóm',
        dayOfWeek: 1,
        scheduleDate: '2026-12-01',
        isRecurring: true,
        repeatDays: const [1, 3],
        updatedAt: 1,
      );

      expect(schedule.occursOnDate(DateTime(2026, 11, 30)), isTrue); // T2 tuần này
      expect(schedule.occursOnDate(DateTime(2026, 12, 7)), isTrue); // T2 tuần sau
      expect(schedule.occursOnDate(DateTime(2026, 12, 9)), isTrue); // T4 tuần sau
      expect(schedule.occursOnDate(DateTime(2026, 12, 8)), isFalse); // T3 tuần sau
    });

    test('WorkspaceSchedule round-trips dayTimeRanges and isRecurring=false from JSON', () {
      final ws = WorkspaceSchedule.fromJson({
        'id': 'ws1',
        'workspaceId': 'w1',
        'title': 'Di động',
        'dayOfWeek': 1,
        'scheduleDate': '2026-12-01',
        'isRecurring': false,
        'repeatDays': [1, 2, 3, 4],
        'startTime': '07:00',
        'endTime': '11:00',
        'dayTimeRanges': {
          '1': {'startTime': '07:00', 'endTime': '11:00'},
          '2': {'startTime': '13:00', 'endTime': '17:00'},
        },
        'updatedAt': 100,
      });

      expect(ws.isRecurring, isFalse);
      expect(ws.timeRangeForWeekday(1)?.formatted, '07:00 - 11:00');
      expect(ws.timeRangeForWeekday(2)?.formatted, '13:00 - 17:00');
      expect(ws.timeRangeForWeekday(3)?.formatted, '07:00 - 11:00'); // fallback
      expect(ws.occursOnDate(DateTime(2026, 12, 1)), isTrue);
      expect(ws.occursOnDate(DateTime(2026, 12, 8)), isFalse);
    });
  });
}
