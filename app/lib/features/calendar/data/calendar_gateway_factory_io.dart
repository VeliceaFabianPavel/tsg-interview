import '../domain/calendar_gateway.dart';
import 'device_calendar_gateway.dart';

Future<CalendarGateway> createCalendarGateway() => DeviceCalendarGateway.create();
