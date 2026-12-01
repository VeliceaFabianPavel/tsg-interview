import '../domain/calendar_gateway.dart';
import 'ics_download_gateway.dart';

Future<CalendarGateway> createCalendarGateway() async => const IcsDownloadGateway();
