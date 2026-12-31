import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/privacy_policy_screen.dart';
import 'package:opennutritracker/core/presentation/sources_screen.dart';
import 'package:opennutritracker/core/presentation/widgets/app_banner_version.dart';
import 'package:opennutritracker/core/utils/app_const.dart';
import 'package:opennutritracker/core/utils/demo/demo_seeder.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_switch_coordinator.dart';
import 'package:opennutritracker/generated/l10n.dart';

class OnboardingIntroPageBody extends StatefulWidget {
  const OnboardingIntroPageBody({
    super.key,
    required this.setPageContent,
    this.initialAcceptedPolicy = false,
    this.initialAcceptedDataCollection = false,
  });

  final Function(bool active, bool acceptedDataCollection) setPageContent;
  final bool initialAcceptedPolicy;
  final bool initialAcceptedDataCollection;

  @override
  State<OnboardingIntroPageBody> createState() =>
      _OnboardingIntroPageBodyState();
}

class _OnboardingIntroPageBodyState extends State<OnboardingIntroPageBody> {
  // The policy is there to read, not to accept, so there is no checkbox and
  // Start is always available.
  late final bool _acceptedPolicy = true;
  late bool _acceptedDataCollection = widget.initialAcceptedDataCollection;
  bool _seedingDemo = false;

  @override
  void initState() {
    super.initState();
    // Let the footer's Start button know it is active from the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.setPageContent(true, _acceptedDataCollection);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: AppConst.getVersionNumber(),
      builder: (BuildContext context, AsyncSnapshot<dynamic> snapshot) {
        if (snapshot.hasData) {
          // Scroll so the demo CTA + checkboxes still fit on shorter
          // viewports (e.g. the 800×600 surface used by widget tests).
          return SingleChildScrollView(
            child: Column(
              children: [
                AppBannerVersion(versionNumber: snapshot.requireData),
                const SizedBox(height: 32.0),
                Text(
                  S.of(context).appDescription,
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32.0),
                Text(
                  S.of(context).onboardingIntroDescription,
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16.0),
                if (AppConst.crashReportsAvailable) ListTile(
                  onTap: () => _toggleDataCollection(),
                  title: Text(
                    S.of(context).dataCollectionLabel,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  leading: Semantics(
                    identifier: 'onboarding-checkbox-data',
                    child: Checkbox(
                      value: _acceptedDataCollection,
                      onChanged: (value) => _toggleDataCollection(),
                    ),
                  ),
                ),
                const SizedBox(height: 16.0),
                Semantics(
                  identifier: 'onboarding-try-demo',
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      // Stays tappable without the policy so the tap can
                      // explain itself; only the in-flight seed truly
                      // disables it.
                      onPressed: _seedingDemo
                          ? null
                          : _tryDemo,
                      style: _acceptedPolicy
                          ? null
                          : OutlinedButton.styleFrom(
                              foregroundColor: Theme.of(
                                context,
                              ).colorScheme.onSurface.withValues(alpha: 0.38),
                            ),
                      icon: _seedingDemo
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.visibility_outlined),
                      label: Text(S.of(context).onboardingTryDemoLabel),
                    ),
                  ),
                ),
                const SizedBox(height: 4.0),
                Text(
                  S.of(context).onboardingTryDemoSubtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4.0),
                Text(
                  S.of(context).onboardingTryDemoDisclaimer,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8.0),
                TextButton.icon(
                  onPressed: () => _openSources(context),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: Text(
                    S.of(context).onboardingIntroSourcesLinkLabel,
                    textAlign: TextAlign.center,
                  ),
                ),
                Semantics(
                  identifier: 'onboarding-privacy-policy',
                  child: TextButton.icon(
                    onPressed: () => PrivacyPolicyScreen.open(context),
                    icon: const Icon(Icons.policy_outlined),
                    label: Text(S.of(context).privacyPolicyLabel),
                  ),
                ),
              ],
            ),
          );
        } else {
          return const SizedBox();
        }
      },
    );
  }

  void _toggleDataCollection() {
    setState(() {
      _acceptedDataCollection = !_acceptedDataCollection;
      widget.setPageContent(_acceptedPolicy, _acceptedDataCollection);
    });
  }

  void _openSources(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SourcesScreen()));
  }

  /// Says why the demo is unavailable instead of letting the tap fall on the
  /// floor. The subtitle under the button already states the requirement;
  /// this is for the user who tapped anyway.

  /// Seeds the active profile with sample data and jumps straight to Home.
  /// Requires the privacy-policy checkbox (same bar as Start) so demo entry
  /// still records legal acceptance; anonymous crash reporting stays off
  /// unless the user opts in later from Settings (and is locked while demo
  /// data is active). Data-collection checkbox is intentionally independent.
  Future<void> _tryDemo() async {
    if (!_acceptedPolicy) return;
    setState(() => _seedingDemo = true);
    try {
      await seedDemoData(DemoSeedOptions.onboarding);
      if (!mounted) return;
      // The screen-persistent tab BLoCs were created before the demo profile
      // existed (or hold another profile's data). Refresh them against the
      // freshly seeded active profile before landing on the main screen —
      // same as the normal onboarding start path (onboarding_screen.dart).
      ProfileSwitchCoordinator.reloadTabBlocs();
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(NavigationOptions.mainRoute, (route) => false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _seedingDemo = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).onboardingTryDemoError)),
      );
    }
  }
}
