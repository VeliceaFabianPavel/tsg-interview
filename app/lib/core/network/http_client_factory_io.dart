import 'package:http/http.dart' as http;

/// Android and iOS: the default client. It honours the platform trust store,
/// so certificates are validated by the operating system.
http.Client createPublicHttpClient() => http.Client();

/// Android and iOS keep the refresh token in the OS keystore and send it in
/// the request body, so no cookie handling is needed.
http.Client createAccountHttpClient() => http.Client();
