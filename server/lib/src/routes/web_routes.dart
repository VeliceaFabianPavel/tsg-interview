import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_static/shelf_static.dart';

import '../config.dart';
import '../http/json.dart';

/// Files under `/.well-known/` that tie the native apps to this domain, so
/// Android and iOS let them use the site's passkeys.
///
/// * `assetlinks.json` (Android Digital Asset Links): the app's package and
///   signing certificate may use the site's credentials.
/// * `apple-app-site-association` (iOS associated domains): the app's
///   `webcredentials` entitlement.
///
/// Each is served only when its settings are present.
Handler wellKnownHandler(ServerConfig config) {
  return (request) {
    switch (request.url.path) {
      case '.well-known/assetlinks.json':
        final package = config.androidPackage;
        if (package == null || config.androidCertFingerprints.isEmpty) {
          return Response.notFound('Not found');
        }
        return _publicJson([
          {
            'relation': [
              'delegate_permission/common.handle_all_urls',
              'delegate_permission/common.get_login_creds',
            ],
            'target': {
              'namespace': 'android_app',
              'package_name': package,
              'sha256_cert_fingerprints': config.androidCertFingerprints,
            },
          },
        ]);
      case '.well-known/apple-app-site-association':
        final app = config.appleAppId;
        if (app == null) return Response.notFound('Not found');
        return _publicJson({
          'webcredentials': {
            'apps': [app],
          },
        });
    }
    return Response.notFound('Not found');
  };
}

Response _publicJson(Object body) => Response.ok(
  jsonEncode(body),
  headers: {'content-type': 'application/json', 'cache-control': 'public, max-age=3600'},
);

/// Serves the Flutter web build from [root].
///
/// * Only files inside [root] are served (`shelf_static` refuses `..` and
///   does not follow links out of the folder); no directory listings.
/// * Unknown paths that look like app routes (no file extension) get
///   `index.html`, so a reload on a deep link works.
/// * Everything is revalidated on each visit (`no-cache` plus ETag-like
///   last-modified checks), so a new build is picked up at once.
Handler webAppHandler(String root) {
  final files = createStaticHandler(
    root,
    defaultDocument: 'index.html',
    serveFilesOutsidePath: false,
  );
  final index = File('$root/index.html');

  return (request) async {
    if (request.method != 'GET' && request.method != 'HEAD') {
      return Response(405, body: 'Method not allowed', headers: {'allow': 'GET, HEAD'});
    }
    var response = await files(request);
    final path = request.url.path;
    final lastSegment = path.split('/').last;
    if (response.statusCode == 404 && !lastSegment.contains('.') && !path.startsWith('api/')) {
      response = Response.ok(
        index.openRead(),
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    }
    return response.change(headers: {'cache-control': 'no-cache'});
  };
}

/// When no web build is configured, `/` explains how to get one instead of
/// returning a bare 404.
Response noWebBuild(Request request) => jsonResponse({
  'error': {
    'code': 'no_web_build',
    'message': 'This server hosts only the API. Set DISPATCH_WEB_ROOT to a Flutter web build to serve the app.',
  },
}, status: 404);
