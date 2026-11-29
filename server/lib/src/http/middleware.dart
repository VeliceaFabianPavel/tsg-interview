import 'dart:io';

import 'package:shelf/shelf.dart';

import 'api_error.dart';
import 'json.dart';

/// Turns [ApiError]s into JSON responses, and every other exception into a
/// generic 500 that reveals nothing. The details of unexpected errors go to
/// the server log only.
Middleware handleErrors({void Function(Object error, StackTrace stack)? onUnexpected}) {
  return (inner) => (request) async {
    try {
      return await inner(request);
    } on ApiError catch (e) {
      return errorResponse(e);
    } on HijackException {
      rethrow;
    } catch (error, stack) {
      (onUnexpected ?? _logUnexpected)(error, stack);
      return errorResponse(
        const ApiError(500, 'internal', 'Something went wrong on our side. Please try again.'),
      );
    }
  };
}

Response errorResponse(ApiError e) => jsonResponse(
  e.toJson(),
  status: e.status,
  headers: {
    if (e.retryAfter != null) 'retry-after': '${(e.retryAfter!.inMilliseconds / 1000).ceil()}',
  },
);

void _logUnexpected(Object error, StackTrace stack) {
  stderr.writeln('Unexpected error: ${error.runtimeType}: $error\n$stack');
}

/// Headers that harden every response.
///
/// The Content-Security-Policy is added to HTML documents only (it governs
/// what a page may load); API responses get `default-src 'none'`, so even a
/// JSON response opened directly in a tab can run nothing.
Middleware securityHeaders({required String contentSecurityPolicy}) {
  const common = {
    'x-content-type-options': 'nosniff',
    'referrer-policy': 'no-referrer',
    'x-frame-options': 'DENY',
    // The legacy XSS auditor is gone from browsers and could be abused
    // where it remains; OWASP recommends switching it off explicitly.
    'x-xss-protection': '0',
    'cross-origin-opener-policy': 'same-origin',
    'cross-origin-resource-policy': 'same-origin',
    // HTTPS only from the first visit on (ignored by browsers over HTTP,
    // so harmless in local development).
    'strict-transport-security': 'max-age=63072000; includeSubDomains',
    // Only this site may use passkeys; nothing else is needed.
    'permissions-policy':
        'publickey-credentials-create=(self), publickey-credentials-get=(self), camera=(), microphone=(), '
        'geolocation=(), payment=(), usb=()',
  };
  return (inner) => (request) async {
    final response = await inner(request);
    final isHtml = response.headers['content-type']?.startsWith('text/html') ?? false;
    return response.change(
      headers: {
        ...common,
        'content-security-policy': isHtml
            ? contentSecurityPolicy
            : "default-src 'none'; frame-ancestors 'none'",
      },
    );
  };
}

/// The Content-Security-Policy of the web app.
///
/// Scripts come only from this server; `wasm-unsafe-eval` lets the browser
/// compile Flutter's WebAssembly renderer, nothing more. The only other
/// host the page may talk to is the public news API.
String webContentSecurityPolicy({required String newsApiOrigin}) => [
  "default-src 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  // Flutter sets inline styles on its own elements.
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob:",
  "font-src 'self' data:",
  "connect-src 'self' $newsApiOrigin",
  "worker-src 'self' blob:",
  "manifest-src 'self'",
  "frame-ancestors 'none'",
  "base-uri 'self'",
  "form-action 'none'",
  "object-src 'none'",
].join('; ');

/// Cross-origin rules for `/api/`.
///
/// * A request with an `Origin` that is not on the allow-list is refused
///   outright (403), preflight or not.
/// * Allowed origins get credentialed CORS (the refresh cookie) and the
///   three headers the app sends.
/// * Requests without `Origin` (native apps, curl) pass: they carry no
///   ambient credentials a CSRF could abuse.
Middleware cors({required Set<String> allowedOrigins}) {
  return (inner) => (request) async {
    if (!request.url.path.startsWith('api/')) return inner(request);
    final origin = request.headers['origin'];
    if (origin == null) return inner(request);
    if (!allowedOrigins.contains(origin)) {
      return errorResponse(const ApiError.forbidden('This origin may not use the API.'));
    }
    final headers = {
      'access-control-allow-origin': origin,
      'access-control-allow-credentials': 'true',
      'vary': 'Origin',
    };
    if (request.method == 'OPTIONS') {
      return Response(
        204,
        headers: {
          ...headers,
          'access-control-allow-methods': 'GET, POST, DELETE',
          'access-control-allow-headers': 'Content-Type, Authorization, X-Dispatch-Client',
          'access-control-max-age': '600',
        },
      );
    }
    final response = await inner(request);
    return response.change(headers: headers);
  };
}

/// Every API call, except the health check, must say which kind of client
/// it is. Browsers cannot add this header to a cross-site request without a
/// CORS preflight, which [cors] refuses for unknown origins: together they
/// stop cross-site request forgery even if a cookie were sent.
Middleware requireClientHeader() {
  return (inner) => (request) {
    final path = request.url.path;
    if (path.startsWith('api/') && path != 'api/v1/health') {
      final client = request.headers['x-dispatch-client'];
      if (client != 'web' && client != 'native') {
        return errorResponse(
          const ApiError(
            400,
            'client_header_missing',
            'The X-Dispatch-Client header must be "web" or "native".',
          ),
        );
      }
    }
    return inner(request);
  };
}

/// One line per request: method, path, status, duration. No query string,
/// no headers, no bodies, no IP addresses: nothing personal reaches the log.
Middleware accessLog({void Function(String line)? write}) {
  final out = write ?? (String line) => stdout.writeln(line);
  return (inner) => (request) async {
    final watch = Stopwatch()..start();
    final response = await inner(request);
    out(
      '${request.method} /${request.url.path} ${response.statusCode} ${watch.elapsedMilliseconds}ms',
    );
    return response;
  };
}
