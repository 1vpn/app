// The format of the build-time failover domain list. The parse trims
// whitespace and lower-cases each entry. Any other deviation rejects the whole
// value, and each rejection names the entry by position only. Fixtures use
// reserved names.

import 'package:flutter_test/flutter_test.dart';
import 'package:onexray/onevpn/net/failover_domain_list.dart';

void main() {
  test('a clean list keeps its order', () {
    final list = OneVpnFailoverDomainList.parse(
      'example.com,backup.example.net,mirror-2.example.org,last.test,'
      'xn--bcher-kva.example',
    );

    expect(list.domains, [
      'example.com',
      'backup.example.net',
      'mirror-2.example.org',
      'last.test',
      'xn--bcher-kva.example',
    ]);
    expect(list.rejected, isEmpty);
  });

  test('whitespace and letter case around each entry do not matter', () {
    final list = OneVpnFailoverDomainList.parse(
      '  Example.COM ,\tbackup.example.net\n,\r\nMirror.Example.org\n',
    );

    expect(list.domains, [
      'example.com',
      'backup.example.net',
      'mirror.example.org',
    ]);
    expect(list.rejected, isEmpty);
  });

  test('an empty value yields no domain and no rejection', () {
    for (final raw in const ['', ' ', '\n', ' \t\r\n ']) {
      final list = OneVpnFailoverDomainList.parse(raw);
      expect(list.domains, isEmpty, reason: raw);
      expect(list.rejected, isEmpty, reason: raw);
    }
  });

  test('a label of 63 characters passes', () {
    final label = 'a' * 63;
    expect(OneVpnFailoverDomainList.parse('$label.example.com').domains, [
      '$label.example.com',
    ]);
  });

  group('one bad entry rejects the whole value', () {
    final cases = <String, (String, String)>{
      'two commas in a row': ('example.com,,example.net', 'entry 2 is empty'),
      'a trailing comma': ('example.com,example.net,', 'entry 3 is empty'),
      'a leading comma': (',example.com', 'entry 1 is empty'),
      'a blank entry': ('example.com, ,example.net', 'entry 2 is empty'),
      'a duplicate': (
        'example.com,example.net,example.com',
        'entry 3 repeats entry 1',
      ),
      'a duplicate in another case': (
        'example.com,EXAMPLE.com',
        'entry 2 repeats entry 1',
      ),
      'a scheme': (
        'example.com,https://example.net',
        'entry 2 is not a bare hostname',
      ),
      'a path': (
        'example.com,example.net/ping/',
        'entry 2 is not a bare hostname',
      ),
      'a port': (
        'example.com,example.net:443',
        'entry 2 is not a bare hostname',
      ),
      'a wildcard': (
        'example.com,*.example.net',
        'entry 2 is not a bare hostname',
      ),
      'an IPv4 literal': (
        'example.com,192.0.2.1',
        'entry 2 is not a bare hostname',
      ),
      'an IPv6 literal': (
        'example.com,2001:db8::1',
        'entry 2 is not a bare hostname',
      ),
      'a bracketed IPv6 literal': (
        'example.com,[2001:db8::1]',
        'entry 2 is not a bare hostname',
      ),
      'an underscore': (
        'example.com,ex_ample.net',
        'entry 2 is not a bare hostname',
      ),
      'an inner space': (
        'example.com,exam ple.test',
        'entry 2 is not a bare hostname',
      ),
      'a semicolon separator': (
        'example.com;example.net',
        'entry 1 is not a bare hostname',
      ),
      'a non-ASCII letter': (
        'example.com,bücher.example',
        'entry 2 is not a bare hostname',
      ),
      'a leading hyphen': (
        'example.com,-example.net',
        'entry 2 is not a bare hostname',
      ),
      'a trailing hyphen': (
        'example.com,bad-.test',
        'entry 2 is not a bare hostname',
      ),
      'an empty label': (
        'example.com,example..net',
        'entry 2 is not a bare hostname',
      ),
      'a trailing dot': (
        'example.com,example.net.',
        'entry 2 is not a bare hostname',
      ),
      'a single label': (
        'example.com,localhost',
        'entry 2 is not a bare hostname',
      ),
      'a numeric top label': (
        'example.com,example.123',
        'entry 2 is not a bare hostname',
      ),
      'a label over 63 characters': (
        'example.com,${'a' * 64}.example.net',
        'entry 2 is not a bare hostname',
      ),
      'a name over 253 characters': (
        'example.com,${List.filled(5, 'a' * 60).join('.')}.example.net',
        'entry 2 is not a bare hostname',
      ),
    };
    for (final MapEntry(key: name, value: (raw, reason)) in cases.entries) {
      test(name, () {
        final list = OneVpnFailoverDomainList.parse(raw);

        expect(list.domains, isEmpty);
        expect(list.rejected, contains(reason));
      });
    }
  });

  test('a rejection names the position, never the entry', () {
    final list = OneVpnFailoverDomainList.parse(
      'secret-one.example.com,https://secret-two.example.net,'
      'secret-one.example.com',
    );

    expect(list.rejected, [
      'entry 2 is not a bare hostname',
      'entry 3 repeats entry 1',
    ]);
    expect(list.rejected.join(), isNot(contains('secret')));
  });

  test('the lists are unmodifiable', () {
    final list = OneVpnFailoverDomainList.parse('example.com');
    expect(() => list.domains.add('example.net'), throwsUnsupportedError);
    expect(() => list.rejected.add('x'), throwsUnsupportedError);
  });
}
