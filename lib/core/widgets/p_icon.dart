import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/tokens.dart';

/// App icons. Iconly (free set, Light + Bold) where Iconly has the glyph; the
/// handful it lacks (sun, moon, pause, coffee, flag) fall back to the Figma SVGs.
/// Fonts are bundled in assets/fonts/iconly (MIT, from flutter_iconly).
enum PIcons {
  home(0xe933), // Iconly "Home"
  sun(null),
  tasks(0xe928), // Document
  timer(0xe956), // Time Circle
  chart(0xe921), // Chart
  me(0xe949), // Profile
  plus(0xe948), // Plus
  search(0xe94b), // Search
  chevR(0xe90d), // Arrow Right 2
  chevL(0xe908), // Arrow Left 2
  chevD(0xe903), // Arrow Down 2
  more(0xe93d), // More Circle
  clock(0xe957), // Time Square
  check(0xe953), // Tick Square
  close(0xe923), // Close Square
  shield(0xe94e), // Shield Done
  bell(0xe93f), // Notification
  calendar(0xe91a), // Calendar
  pause(null),
  edit(0xe92a), // Edit
  apps(0xe920), // Category
  coffee(null),
  flag(null),
  chat(0xe922), // Chat
  video(0xe95c), // Video
  game(0xe92f), // Game
  news(0xe940), // Paper
  bag(0xe916), // Bag
  people(0xe95a), // User (two people)
  steps(0xe900), // Activity
  lock(0xe939), // Lock
  user(0xe949), // Profile
  moon(null);

  const PIcons(this.codePoint);

  /// Iconly glyph, or null when the SVG fallback is used.
  final int? codePoint;

  String get asset {
    final snake = name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');
    return 'assets/icons/$snake.svg';
  }
}

class PIcon extends StatelessWidget {
  const PIcon(this.icon, {super.key, this.size = 24, this.color = PColors.ink, this.semanticLabel, this.bold = false});

  final PIcons icon;
  final double size;
  final Color color;
  final String? semanticLabel;

  /// Iconly Bold (filled) instead of Light, e.g. the selected nav tab.
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final cp = icon.codePoint;
    if (cp == null) {
      return SvgPicture.asset(
        icon.asset,
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        semanticsLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
      );
    }
    return Icon(
      bold ? _bold[cp] : _light[cp],
      size: size,
      color: color,
      semanticLabel: semanticLabel,
      // Text scaling must not blow up icons inside fixed-size buttons.
      applyTextScaling: false,
    );
  }

  // Const IconData tables keep icon-font tree shaking working in release builds.
  static const _light = <int, IconData>{
    0xe933: IconData(0xe933, fontFamily: 'IconlyLight'),
    0xe928: IconData(0xe928, fontFamily: 'IconlyLight'),
    0xe956: IconData(0xe956, fontFamily: 'IconlyLight'),
    0xe921: IconData(0xe921, fontFamily: 'IconlyLight'),
    0xe949: IconData(0xe949, fontFamily: 'IconlyLight'),
    0xe948: IconData(0xe948, fontFamily: 'IconlyLight'),
    0xe94b: IconData(0xe94b, fontFamily: 'IconlyLight'),
    0xe90d: IconData(0xe90d, fontFamily: 'IconlyLight', matchTextDirection: true),
    0xe908: IconData(0xe908, fontFamily: 'IconlyLight', matchTextDirection: true),
    0xe903: IconData(0xe903, fontFamily: 'IconlyLight'),
    0xe93d: IconData(0xe93d, fontFamily: 'IconlyLight'),
    0xe957: IconData(0xe957, fontFamily: 'IconlyLight'),
    0xe953: IconData(0xe953, fontFamily: 'IconlyLight'),
    0xe923: IconData(0xe923, fontFamily: 'IconlyLight'),
    0xe94e: IconData(0xe94e, fontFamily: 'IconlyLight'),
    0xe93f: IconData(0xe93f, fontFamily: 'IconlyLight'),
    0xe91a: IconData(0xe91a, fontFamily: 'IconlyLight'),
    0xe92a: IconData(0xe92a, fontFamily: 'IconlyLight'),
    0xe920: IconData(0xe920, fontFamily: 'IconlyLight'),
    0xe922: IconData(0xe922, fontFamily: 'IconlyLight'),
    0xe95c: IconData(0xe95c, fontFamily: 'IconlyLight'),
    0xe92f: IconData(0xe92f, fontFamily: 'IconlyLight'),
    0xe940: IconData(0xe940, fontFamily: 'IconlyLight'),
    0xe916: IconData(0xe916, fontFamily: 'IconlyLight'),
    0xe95a: IconData(0xe95a, fontFamily: 'IconlyLight'),
    0xe900: IconData(0xe900, fontFamily: 'IconlyLight'),
    0xe939: IconData(0xe939, fontFamily: 'IconlyLight'),
  };

  static const _bold = <int, IconData>{
    0xe933: IconData(0xe933, fontFamily: 'IconlyBold'),
    0xe928: IconData(0xe928, fontFamily: 'IconlyBold'),
    0xe956: IconData(0xe956, fontFamily: 'IconlyBold'),
    0xe921: IconData(0xe921, fontFamily: 'IconlyBold'),
    0xe949: IconData(0xe949, fontFamily: 'IconlyBold'),
    0xe948: IconData(0xe948, fontFamily: 'IconlyBold'),
    0xe94b: IconData(0xe94b, fontFamily: 'IconlyBold'),
    0xe90d: IconData(0xe90d, fontFamily: 'IconlyBold', matchTextDirection: true),
    0xe908: IconData(0xe908, fontFamily: 'IconlyBold', matchTextDirection: true),
    0xe903: IconData(0xe903, fontFamily: 'IconlyBold'),
    0xe93d: IconData(0xe93d, fontFamily: 'IconlyBold'),
    0xe957: IconData(0xe957, fontFamily: 'IconlyBold'),
    0xe953: IconData(0xe953, fontFamily: 'IconlyBold'),
    0xe923: IconData(0xe923, fontFamily: 'IconlyBold'),
    0xe94e: IconData(0xe94e, fontFamily: 'IconlyBold'),
    0xe93f: IconData(0xe93f, fontFamily: 'IconlyBold'),
    0xe91a: IconData(0xe91a, fontFamily: 'IconlyBold'),
    0xe92a: IconData(0xe92a, fontFamily: 'IconlyBold'),
    0xe920: IconData(0xe920, fontFamily: 'IconlyBold'),
    0xe922: IconData(0xe922, fontFamily: 'IconlyBold'),
    0xe95c: IconData(0xe95c, fontFamily: 'IconlyBold'),
    0xe92f: IconData(0xe92f, fontFamily: 'IconlyBold'),
    0xe940: IconData(0xe940, fontFamily: 'IconlyBold'),
    0xe916: IconData(0xe916, fontFamily: 'IconlyBold'),
    0xe95a: IconData(0xe95a, fontFamily: 'IconlyBold'),
    0xe900: IconData(0xe900, fontFamily: 'IconlyBold'),
    0xe939: IconData(0xe939, fontFamily: 'IconlyBold'),
  };
}
