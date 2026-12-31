import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// tapIn's own privacy policy, read from [assetPath].
///
/// The same file is shown by `PrivacyPolicyActivity` when Health Connect asks
/// why tapIn wants health data, so the two cannot differ. A line starting with
/// `# ` is a heading and one starting with `- ` is a bullet.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const assetPath = 'assets/legal/privacy_policy.txt';

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const PrivacyPolicyScreen()));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: PageTitle(S.of(context).privacyPolicyLabel)),
      body: FutureBuilder<String>(
        future: DefaultAssetBundle.of(context).loadString(assetPath),
        builder: (context, snapshot) {
          final text = snapshot.data;
          if (text == null) return const SizedBox();
          return SelectionArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Dimens.spacing20,
                Dimens.spacing8,
                Dimens.spacing20,
                Dimens.spacing32,
              ),
              children: [
                // The screen's title already says what the first line does.
                for (final line in text.trim().split('\n').skip(1))
                  if (line.trim().isNotEmpty) _line(context, line.trim()),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _line(BuildContext context, String line) {
    final theme = Theme.of(context).textTheme;
    if (line.startsWith('# ')) {
      return Padding(
        padding: const EdgeInsets.only(
          top: Dimens.spacing20,
          bottom: Dimens.spacing8,
        ),
        child: Text(
          line.substring(2),
          style: theme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    }
    final bullet = line.startsWith('- ');
    final body = Text(
      bullet ? line.substring(2) : line,
      style: theme.bodyMedium?.copyWith(height: 1.45),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Dimens.spacing8),
      child: bullet
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: Dimens.spacing16,
                  child: Text('•', style: body.style),
                ),
                Expanded(child: body),
              ],
            )
          : body,
    );
  }
}
