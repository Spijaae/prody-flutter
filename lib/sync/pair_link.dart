/// What a pairing QR holds: `http://192.168.1.20:47322/?pair=123456[&also=10.0.0.5]`.
///
/// One link serves everyone: Prody's own scanner reads the address and code from it,
/// and any phone's camera app opens it in the browser, where the device's web app
/// pairs with the code on its own.
library;

class PairLink {
  const PairLink({required this.host, required this.port, required this.code, this.also = const []});

  final String host;
  final int port;

  /// The 6-digit pairing code.
  final String code;

  /// Other addresses of the same device, tried when [host] can't be reached.
  final List<String> also;

  List<String> get hosts => [host, ...also.where((a) => a != host)];

  /// The address a browser opens, without the code.
  String get webAddress => 'http://$host:$port';

  static const defaultPort = 47322;

  /// Builds the link from this device's addresses (best guess first) and the code.
  static String? build(List<String> addresses, int port, String code) {
    final ranked = rank(addresses);
    if (ranked.isEmpty) return null;
    final also = ranked.skip(1).take(2).toList();
    return Uri(
      scheme: 'http',
      host: ranked.first,
      port: port,
      path: '/',
      queryParameters: {'pair': code, if (also.isNotEmpty) 'also': also.join(',')},
    ).toString();
  }

  /// Home Wi-Fi addresses first (192.168, then 10, then 172.16–31), everything else after.
  static List<String> rank(List<String> addresses) {
    int score(String a) {
      final p = a.split('.').map(int.tryParse).toList();
      if (p.length != 4 || p.contains(null)) return 9;
      if (p[0] == 192 && p[1] == 168) return 0;
      if (p[0] == 10) return 1;
      if (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31) return 2;
      return 5;
    }

    final out = {...addresses}.toList();
    out.sort((a, b) => score(a).compareTo(score(b)));
    return out;
  }

  static final _code = RegExp(r'(?<!\d)(\d{3})\s?(\d{3})(?!\d)');
  static final _ipPort = RegExp(r'(\d{1,3}(?:\.\d{1,3}){3})(?::(\d{2,5}))?');

  /// Reads a scanned or pasted link, or "192.168.1.20 123 456" typed by hand. Null if it isn't one.
  static PairLink? parse(String text) {
    final t = text.trim();
    final uri = Uri.tryParse(t);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty) {
      final code = uri.queryParameters['pair']?.replaceAll(' ', '');
      if (code == null || !RegExp(r'^\d{6}$').hasMatch(code)) return null;
      return PairLink(
        host: uri.host,
        port: uri.hasPort ? uri.port : defaultPort,
        code: code,
        also: [for (final a in (uri.queryParameters['also'] ?? '').split(',')) if (a.trim().isNotEmpty) a.trim()],
      );
    }
    final ip = _ipPort.firstMatch(t);
    if (ip == null) return null;
    final rest = '${t.substring(0, ip.start)} ${t.substring(ip.end)}';
    final c = _code.firstMatch(rest);
    if (c == null) return null;
    return PairLink(
      host: ip.group(1)!,
      port: ip.group(2) == null ? defaultPort : int.parse(ip.group(2)!),
      code: '${c.group(1)}${c.group(2)}',
    );
  }
}
