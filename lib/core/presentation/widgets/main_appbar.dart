import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/core/domain/usecase/get_profiles_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_photo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/profile/profile_page.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The bar over every tab: You, then, set apart from it, the tab's own icon
/// and title.
class MainAppbar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final Widget icon;
  final List<Widget>? actions;

  const MainAppbar({
    super.key,
    required this.title,
    required this.icon,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 12,
      title: Row(
        children: [
          const YouButton(),
          const SizedBox(width: 18),
          icon,
          const SizedBox(width: 8),
          Expanded(
            child: AutoSizeText(title, maxLines: 1, minFontSize: 10),
          ),
        ],
      ),
      actions: actions,
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

/// Opens You. Shows the profile's photo, or an account icon.
class YouButton extends StatefulWidget {
  const YouButton({super.key});

  @override
  State<YouButton> createState() => _YouButtonState();
}

class _YouButtonState extends State<YouButton> {
  static const _size = 40.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = S.of(context).youLabel;
    final profile = locator.isRegistered<GetProfilesUsecase>()
        ? locator<GetProfilesUsecase>().getActiveProfile()
        : null;
    final fallback = Container(
      width: _size,
      height: _size,
      color: scheme.primary.withValues(alpha: 0.14),
      child: Icon(Icons.person_rounded, size: 26, color: scheme.primary),
    );
    return Semantics(
      identifier: 'nav-you',
      container: true,
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkResponse(
          radius: 26,
          onTap: () async {
            await Navigator.of(
              context,
            ).pushNamed(NavigationOptions.profileRoute);
            // The photo or the profile itself may have been changed there.
            if (mounted) setState(() {});
          },
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: ClipOval(
                child: MealPhoto(
                  localImagePath: profile?.imagePath,
                  width: _size,
                  height: _size,
                  fallback: fallback,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// You as its own screen, opened from the bar of any tab.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: PageTitle(S.of(context).youLabel),
      actions: [
        Semantics(
          identifier: 'you-settings',
          child: IconButton(
            tooltip: S.of(context).settingsLabel,
            icon: const Icon(Icons.settings_rounded),
            onPressed: () => Navigator.of(
              context,
            ).pushNamed(NavigationOptions.settingsRoute),
          ),
        ),
      ],
    ),
    body: const ProfilePage(),
  );
}
