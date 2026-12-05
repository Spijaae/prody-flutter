import '../core/widgets/p_icon.dart';

/// Distraction categories shown in onboarding (A3) and block lists (D6).
/// Each maps to known apps per platform. Android also matches the system app category.
class BlockCategory {
  const BlockCategory({
    required this.key,
    required this.label,
    required this.icon,
    required this.shieldTitle,
    this.androidPackages = const [],
    this.androidSystemCategories = const [],
    this.windowsExes = const [],
  });

  final String key;
  final String label;
  final PIcons icon;

  /// D4 shield title, e.g. "Short videos can wait".
  final String shieldTitle;
  final List<String> androidPackages;

  /// android.content.pm.ApplicationInfo.CATEGORY_* values.
  final List<int> androidSystemCategories;

  /// Lower-case exe names.
  final List<String> windowsExes;
}

const blockCategories = <BlockCategory>[
  BlockCategory(
    key: 'social',
    label: 'Social media',
    icon: PIcons.people,
    shieldTitle: 'Social media can wait',
    androidPackages: [
      'com.instagram.android', 'com.facebook.katana', 'com.facebook.lite', 'com.twitter.android',
      'com.snapchat.android', 'com.linkedin.android', 'com.reddit.frontpage', 'com.pinterest',
      'com.instagram.barcelona', 'com.tumblr', 'com.bereal.ft', 'org.joinmastodon.android', 'xyz.blueskyweb.app',
    ],
    androidSystemCategories: [4], // CATEGORY_SOCIAL
    windowsExes: ['instagram.exe', 'facebook.exe', 'x.exe', 'twitter.exe', 'reddit.exe'],
  ),
  BlockCategory(
    key: 'shortVideo',
    label: 'Short videos',
    icon: PIcons.video,
    shieldTitle: 'Short videos can wait',
    androidPackages: [
      'com.zhiliaoapp.musically', 'com.ss.android.ugc.trill', 'com.google.android.youtube',
      'com.instagram.android', 'in.mohalla.video', 'com.eterno.shortvideos', 'app.mitron', 'com.moj.app',
    ],
    androidSystemCategories: [2], // CATEGORY_VIDEO
    windowsExes: ['tiktok.exe', 'youtube.exe', 'netflix.exe', 'primevideo.exe'],
  ),
  BlockCategory(
    key: 'games',
    label: 'Games',
    icon: PIcons.game,
    shieldTitle: 'Games can wait',
    androidSystemCategories: [0], // CATEGORY_GAME
    windowsExes: [
      'steam.exe', 'epicgameslauncher.exe', 'battle.net.exe', 'riotclientservices.exe', 'leagueclient.exe',
      'minecraft.exe', 'minecraftlauncher.exe', 'robloxplayerbeta.exe', 'valorant.exe', 'xboxapp.exe',
    ],
  ),
  BlockCategory(
    key: 'chats',
    label: 'Chats',
    icon: PIcons.chat,
    shieldTitle: 'Chats can wait',
    androidPackages: [
      'com.whatsapp', 'com.whatsapp.w4b', 'org.telegram.messenger', 'com.facebook.orca', 'com.discord',
      'org.thoughtcrime.securesms', 'com.Slack', 'jp.naver.line.android', 'com.viber.voip',
    ],
    windowsExes: ['whatsapp.exe', 'telegram.exe', 'discord.exe', 'signal.exe', 'messenger.exe', 'slack.exe'],
  ),
  BlockCategory(
    key: 'news',
    label: 'News',
    icon: PIcons.news,
    shieldTitle: 'The news can wait',
    androidPackages: ['com.google.android.apps.magazines', 'flipboard.app', 'com.microsoft.amp.apps.bingnews', 'com.inshorts.android'],
    androidSystemCategories: [5], // CATEGORY_NEWS
    windowsExes: ['msn.exe', 'news.exe'],
  ),
  BlockCategory(
    key: 'shopping',
    label: 'Shopping',
    icon: PIcons.bag,
    shieldTitle: 'Shopping can wait',
    androidPackages: [
      'com.amazon.mShop.android.shopping', 'in.amazon.mShop.android.shopping', 'com.flipkart.android',
      'com.myntra.android', 'com.ebay.mobile', 'com.einnovation.temu', 'com.zzkko', 'com.alibaba.aliexpresshd', 'com.meesho.supply',
    ],
    windowsExes: [],
  ),
];

BlockCategory? categoryByKey(String key) => blockCategories.where((c) => c.key == key).firstOrNull;

/// Picks the shield category for a blocked app (first category whose list contains it).
BlockCategory? categoryForApp({String? androidPackage, String? windowsExe}) {
  for (final c in blockCategories) {
    if (androidPackage != null && c.androidPackages.contains(androidPackage)) return c;
    if (windowsExe != null && c.windowsExes.contains(windowsExe.toLowerCase())) return c;
  }
  return null;
}
