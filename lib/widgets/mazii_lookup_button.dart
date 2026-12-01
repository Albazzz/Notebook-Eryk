import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'common.dart';

class MaziiLookupButton extends StatelessWidget {
  const MaziiLookupButton({super.key, required this.query});

  final String query;

  Future<void> _open(BuildContext context, String term) async {
    final uri = Uri(
      scheme: 'https',
      host: 'mazii.net',
      pathSegments: ['vi-VN', 'search', 'word', 'javi', term],
    );
    FocusScope.of(context).unfocus();
    for (final mode in const [
      LaunchMode.inAppBrowserView,
      LaunchMode.externalApplication,
    ]) {
      try {
        if (await launchUrl(uri, mode: mode)) return;
      } on PlatformException {
        // Try the next launch mode if the device could not open this one.
      } on MissingPluginException {
        break;
      }
    }
    if (context.mounted) showAppSnack(context, 'Không thể mở Mazii.');
  }

  @override
  Widget build(BuildContext context) {
    final term = query.trim();
    return Tooltip(
      message: 'Tra từ này trên Mazii',
      child: TextButton.icon(
        onPressed: term.isEmpty ? null : () => _open(context, term),
        icon: const Icon(Icons.open_in_new_rounded, size: 16),
        label: const Text('Mazii'),
      ),
    );
  }
}
