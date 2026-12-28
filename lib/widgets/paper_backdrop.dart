import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/visual_theme.dart';

/// Each page on its own sheet of the chosen paper (for pages whose scaffolds
/// are see-through, as SpaceBackdropTransitionsBuilder does in the dark looks).
const paperPageTransitions = PageTransitionsTheme(builders: {
  TargetPlatform.android: _PaperTransitions(ZoomPageTransitionsBuilder()),
  TargetPlatform.iOS: _PaperTransitions(CupertinoPageTransitionsBuilder()),
});

class _PaperTransitions extends PageTransitionsBuilder {
  final PageTransitionsBuilder inner;
  const _PaperTransitions(this.inner);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      inner.buildTransitions(
          route,
          context,
          animation,
          secondaryAnimation,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: AppTheme.getBackgroundGradient(AppVisualTheme.pencil),
              image: AppTheme.paperTextureFor(context),
            ),
            child: child,
          ));
}
