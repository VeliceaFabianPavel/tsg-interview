import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/security/safe_url.dart';

/// Opens a link in the external browser, as the brief requires for stories.
///
/// The address is checked again with [SafeUrl.parse] right before it is
/// handed to the operating system (defence in depth: the models already
/// reject unsafe links). `LaunchMode.externalApplication` keeps web content
/// out of the app's own process: the browser, with its sandbox and its own
/// cookies, handles it.
Future<void> openExternal(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final safe = SafeUrl.parse(uri.toString());
  var opened = false;
  if (safe != null) {
    try {
      opened = await launchUrl(safe, mode: LaunchMode.externalApplication);
    } on Exception {
      opened = false;
    }
  }
  if (!opened) {
    messenger?.showSnackBar(const SnackBar(content: Text('The link could not be opened.')));
  }
}
