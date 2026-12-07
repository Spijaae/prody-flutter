import 'package:flutter_test/flutter_test.dart';
import 'package:prody/sync/pair_link.dart';

void main() {
  test('the link puts the home Wi-Fi address first and carries the code', () {
    final link = PairLink.build(['100.70.1.2', '10.0.0.5', '192.168.1.20'], 47322, '123456')!;
    expect(link, 'http://192.168.1.20:47322/?pair=123456&also=10.0.0.5%2C100.70.1.2');
    final p = PairLink.parse(link)!;
    expect(p.host, '192.168.1.20');
    expect(p.port, 47322);
    expect(p.code, '123456');
    expect(p.hosts, ['192.168.1.20', '10.0.0.5', '100.70.1.2']);
    expect(p.webAddress, 'http://192.168.1.20:47322');
  });

  test('no address, no link', () => expect(PairLink.build([], 47322, '123456'), isNull));

  test('typed by hand: address with or without port, code with or without a space', () {
    final a = PairLink.parse('192.168.1.20 123 456')!;
    expect((a.host, a.port, a.code), ('192.168.1.20', 47322, '123456'));
    final b = PairLink.parse('  192.168.1.20:5000   654321 ')!;
    expect((b.host, b.port, b.code), ('192.168.1.20', 5000, '654321'));
  });

  test('other QR codes and half-typed text are not links', () {
    expect(PairLink.parse('https://example.com/menu'), isNull);
    expect(PairLink.parse('http://192.168.1.20:47322/?pair=12'), isNull);
    expect(PairLink.parse('192.168.1.20'), isNull);
    expect(PairLink.parse('hello'), isNull);
  });
}
