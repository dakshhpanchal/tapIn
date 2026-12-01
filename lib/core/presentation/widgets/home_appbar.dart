import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/dynamic_tapin_logo.dart';
import 'package:opennutritracker/core/presentation/widgets/main_appbar.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/generated/l10n.dart';

class HomeAppbar extends StatelessWidget implements PreferredSizeWidget {
  const HomeAppbar({super.key});

  @override
  Widget build(BuildContext context) {
    return MainAppbar(
      icon: const SizedBox(width: 26, height: 30, child: DynamicTapInLogo()),
      title: S.of(context).appTitle,
      actions: [
        Semantics(
          identifier: 'home-my-foods',
          child: IconButton(
            tooltip: S.of(context).myFoodsLabel,
            icon: const Icon(Icons.menu_book_rounded),
            onPressed: () =>
                Navigator.of(context).pushNamed(NavigationOptions.recipesRoute),
          ),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}
