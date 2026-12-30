import 'package:flutter_test/flutter_test.dart';
import 'package:yt_jam/core/router/auth_redirect.dart';

void main() {
  String? redirect(
    String location, {
    bool guarded = true,
    bool signedIn = false,
    bool debug = false,
  }) => authRedirect(
    Uri.parse(location),
    guarded: guarded,
    signedIn: signedIn,
    debug: debug,
  );

  test('sin sesión lleva al login y conserva la ruta pendiente', () {
    expect(redirect('/'), '/login');
    expect(redirect('/j/ABC123'), '/login?from=%2Fj%2FABC123');
    expect(redirect('/login'), isNull);
    final login = redirect('https://musicjam.example/jam/1/search?q=a%26b')!;
    expect(redirect(login, signedIn: true), '/jam/1/search?q=a%26b');
  });

  test('con sesión sale del login hacia el inicio o la ruta pendiente', () {
    expect(redirect('/login', signedIn: true), '/');
    expect(redirect('/login?from=%2Fj%2FABC123', signedIn: true), '/j/ABC123');
    expect(redirect('/j/ABC123', signedIn: true), isNull);
  });

  for (final external in [
    'https://malo.example/j/1',
    '//malo.example/j/1',
    r'/\malo.example',
    'javascript:alert(1)',
    'j/ABC123',
    '/login',
    '/login?from=%2Flogin',
    '',
  ]) {
    test('rechaza "$external" como ruta pendiente', () {
      final login = Uri(path: '/login', queryParameters: {'from': external});
      expect(redirect('$login', signedIn: true), '/');
    });
  }

  test('las pruebas solo se abren sin sesión en debug', () {
    for (final path in ['/dev', '/dev/spotify', '/dev/player']) {
      expect(redirect(path, debug: true), isNull);
      expect(redirect(path), startsWith('/login'));
    }
    expect(redirect('/developer', debug: true), startsWith('/login'));
  });

  test('sin guard no redirige', () {
    expect(redirect('/', guarded: false), isNull);
    expect(redirect('/login', guarded: false), isNull);
  });
}
