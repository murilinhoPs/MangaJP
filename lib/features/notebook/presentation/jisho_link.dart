import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/utils/graphemes.dart';
import '../../../core/theme/app_theme.dart';

Uri jishoUri(String term, {bool kanji = false}) => Uri(
  scheme: 'https',
  host: 'jisho.org',
  pathSegments: [
    'search',
    '${stripVariationSelectors(term)}${kanji ? '#kanji' : ''}',
  ],
);

typedef JishoOpener = Future<bool> Function(Uri uri);

final jishoOpenerProvider = Provider<JishoOpener>(
  (ref) => (uri) {
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return launchUrl(
      uri,
      mode: mobile
          ? LaunchMode.inAppBrowserView
          : LaunchMode.externalApplication,
    );
  },
);

class JishoLink extends ConsumerWidget {
  const JishoLink({super.key, required this.term, this.kanji = false});
  final String term;
  final bool kanji;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: context.tokens.text2,
      padding: EdgeInsets.zero,
      minimumSize: const Size(0, 48),
    ),
    onPressed: () async {
      var opened = false;
      try {
        opened = await ref.read(jishoOpenerProvider)(
          jishoUri(term, kanji: kanji),
        );
      } catch (_) {
        // The system may be unable to launch a browser.
      }
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível abrir o Jisho.')),
        );
      }
    },
    child: const Text('Ver no Jisho'),
  );
}
