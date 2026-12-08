// The free locations the tests run against. The suite never takes the
// build's defines, so the build's free catalogue holds the teasers alone in
// every test. test/onevpn/flutter_test_config.dart installs these locations
// for every test under test/onevpn. Addresses are RFC 5737 and RFC 3849
// documentation literals, and server names are reserved names.

import 'dart:convert';

import 'package:onexray/onevpn/model/user_data.dart';

/// The fixture as the developer file writes it: three cities, two servers
/// each, in the codes the backend serves for them.
const kTestFreeNodesJson = <String, dynamic>{
  'locations': [
    {
      'city': 'Amsterdam',
      'cityCode': 'ams',
      'country': 'Netherlands',
      'countryCode': 'nl',
      'servers': [
        {'ip': '192.0.2.11', 'realityServerName': 'www.example.com'},
        {
          'ip': '192.0.2.12',
          'ip6': '2001:db8:a::12',
          'realityServerName': 'www.example.org',
        },
      ],
    },
    {
      'city': 'Singapore',
      'cityCode': 'sgp',
      'country': 'Singapore',
      'countryCode': 'sg',
      'servers': [
        {'ip': '198.51.100.21', 'realityServerName': 'www.example.com'},
        {'ip': '198.51.100.22', 'realityServerName': 'www.example.org'},
      ],
    },
    {
      'city': 'Los Angeles',
      'cityCode': 'lax',
      'country': 'United States',
      'countryCode': 'us',
      'servers': [
        {'ip': '203.0.113.31', 'realityServerName': 'www.example.com'},
        {'ip': '203.0.113.32', 'realityServerName': 'www.example.org'},
      ],
    },
  ],
};

/// [json] in the define's form: base64 of its UTF-8 JSON, on one line.
String testFreeNodesValue([Map<String, dynamic> json = kTestFreeNodesJson]) =>
    base64.encode(utf8.encode(jsonEncode(json)));

/// The fixture as the parse yields it. Each server carries an empty host.
const kTestFreeLocations = <OneVpnApiLocation>[
  OneVpnApiLocation(
    city: 'Amsterdam',
    cityCode: 'ams',
    country: 'Netherlands',
    countryCode: 'nl',
    servers: [
      OneVpnApiServer(
        host: '',
        realityServerName: 'www.example.com',
        ip: '192.0.2.11',
      ),
      OneVpnApiServer(
        host: '',
        realityServerName: 'www.example.org',
        ip: '192.0.2.12',
        ip6: '2001:db8:a::12',
      ),
    ],
  ),
  OneVpnApiLocation(
    city: 'Singapore',
    cityCode: 'sgp',
    country: 'Singapore',
    countryCode: 'sg',
    servers: [
      OneVpnApiServer(
        host: '',
        realityServerName: 'www.example.com',
        ip: '198.51.100.21',
      ),
      OneVpnApiServer(
        host: '',
        realityServerName: 'www.example.org',
        ip: '198.51.100.22',
      ),
    ],
  ),
  OneVpnApiLocation(
    city: 'Los Angeles',
    cityCode: 'lax',
    country: 'United States',
    countryCode: 'us',
    servers: [
      OneVpnApiServer(
        host: '',
        realityServerName: 'www.example.com',
        ip: '203.0.113.31',
      ),
      OneVpnApiServer(
        host: '',
        realityServerName: 'www.example.org',
        ip: '203.0.113.32',
      ),
    ],
  ),
];
