import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// Web: a browser client without credentials. Hacker News answers with
/// `Access-Control-Allow-Origin: *`, which browsers refuse for credentialed
/// requests anyway.
http.Client createPublicHttpClient() => BrowserClient();

/// Web: a browser client that sends cookies, for the HttpOnly refresh
/// cookie of the account API. Same-origin deployments send it regardless;
/// this also covers a development setup on two ports.
http.Client createAccountHttpClient() => BrowserClient()..withCredentials = true;
