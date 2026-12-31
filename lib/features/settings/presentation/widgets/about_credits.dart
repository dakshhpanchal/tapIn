import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/app_const.dart';
import 'package:opennutritracker/core/utils/url_const.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Who tapIn builds on, and its own source code. Shown in the About box.
class AboutCredits extends StatelessWidget {
  final void Function(Uri url) onOpen;

  const AboutCredits({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget link(String id, IconData icon, String text, String url) =>
        Semantics(
          identifier: id,
          link: true,
          child: InkWell(
            onTap: () => onOpen(Uri.parse(url)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20),
                  const SizedBox(width: 12),
                  Expanded(child: Text(text)),
                ],
              ),
            ),
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        link(
          'about-opennutritracker',
          Icons.restaurant_outlined,
          s.aboutCreditOpenNutriTracker,
          URLConst.openNutriTrackerURL,
        ),
        link(
          'about-loop',
          Icons.check_circle_outline,
          s.aboutCreditLoop,
          URLConst.loopHabitTrackerURL,
        ),
        link(
          'about-source-code',
          Icons.code_outlined,
          s.aboutSourceCode,
          AppConst.sourceCodeUrl,
        ),
      ],
    );
  }
}
