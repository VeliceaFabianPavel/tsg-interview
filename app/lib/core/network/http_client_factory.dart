import 'package:http/http.dart' as http;

import 'http_client_factory_io.dart'
    if (dart.library.js_interop) 'http_client_factory_web.dart'
    as platform;

/// Creates the `http.Client` used for public APIs (Hacker News).
/// No cookies or credentials are ever attached to these requests.
http.Client createPublicHttpClient() => platform.createPublicHttpClient();

/// Creates the `http.Client` used for the Dispatch account API.
///
/// On the web it is allowed to carry the HttpOnly refresh cookie set by the
/// server, which is how the web build keeps a session without ever exposing
/// the refresh token to JavaScript.
http.Client createAccountHttpClient() => platform.createAccountHttpClient();
