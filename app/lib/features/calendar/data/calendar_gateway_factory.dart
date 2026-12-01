import '../domain/calendar_gateway.dart';
import 'calendar_gateway_factory_io.dart'
    if (dart.library.js_interop) 'calendar_gateway_factory_web.dart'
    as platform;

/// Creates the [CalendarGateway] of the running platform.
///
/// The conditional import keeps `device_calendar` (which uses `dart:io`)
/// out of the web build, and the browser download code out of the mobile
/// builds.
Future<CalendarGateway> createCalendarGateway() => platform.createCalendarGateway();
