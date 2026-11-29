import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/widgets/app_feedback.dart';
import 'app_version.dart';

/// Official support address, used everywhere the app offers help.
abstract final class Support {
  static const email = 'WhereIsMyStuff.support@gmail.com';
  static const subject = 'WhereIsMyStuff – Support Request';

  /// mailto: link with the recipient and subject filled in. [topic] is added
  /// to the subject (for example "Premium payment").
  static Uri mailto({String? topic, String? body}) => Uri(
        scheme: 'mailto',
        path: email,
        query: _encode({
          'subject': topic == null ? subject : '$subject: $topic',
          'body': body ?? '\n\n—\nApp version: ${AppVersion.label}',
        }),
      );

  // Uri(queryParameters:) encodes spaces as '+', which some mail apps show
  // literally. Encode with %20 instead.
  static String _encode(Map<String, String> p) =>
      p.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');

  /// Opens the user's email app. If none is installed, copies the address.
  static Future<void> contact(BuildContext context, {String? topic, String? body}) async {
    var ok = false;
    try {
      ok = await launchUrl(mailto(topic: topic, body: body), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && context.mounted) {
      await Clipboard.setData(const ClipboardData(text: email));
      if (context.mounted) AppFeedback.info(context, 'No email app found. $email was copied — paste it into any email app.');
    }
  }
}

/// Tappable support email row (About, Help, Settings, Premium).
class SupportEmailTile extends StatelessWidget {
  const SupportEmailTile({super.key, this.topic, this.dense = false});
  final String? topic;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: dense,
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.mail_rounded, color: scheme.primary),
      title: const Text('Contact support'),
      subtitle: Text(
        Support.email,
        style: TextStyle(color: scheme.primary, decoration: TextDecoration.underline, decorationColor: scheme.primary),
      ),
      trailing: const Icon(Icons.open_in_new_rounded, size: 18),
      onTap: () => Support.contact(context, topic: topic),
    );
  }
}
