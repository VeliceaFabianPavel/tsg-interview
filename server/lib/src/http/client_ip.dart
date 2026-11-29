import 'dart:io';

import 'package:shelf/shelf.dart';

/// The IP address of the client, for rate limiting and the audit log.
///
/// With [trustProxy] (the server runs behind a reverse proxy that appends
/// the caller's address to `X-Forwarded-For`), the last entry of that header
/// is used: it is the one the trusted proxy wrote. Earlier entries come from
/// the client and could say anything. Without [trustProxy] the header is
/// ignored, since any client could send it.
String clientIp(Request request, {required bool trustProxy}) {
  if (trustProxy) {
    final forwarded = request.headers['x-forwarded-for'];
    if (forwarded != null) {
      final last = forwarded.split(',').last.trim();
      if (InternetAddress.tryParse(last) != null) return last;
    }
  }
  final info = request.context['shelf.io.connection_info'];
  if (info is HttpConnectionInfo) return info.remoteAddress.address;
  return 'unknown';
}
