import 'dart:convert';
import 'dart:io';

import 'package:cartboat/core/utils/json.dart';

/// Real API responses captured from a local backend (see test/fixtures/merchant).
Json fixture(String name) => jsonDecode(File('test/fixtures/merchant/$name.json').readAsStringSync()) as Json;

/// `data` of a fixture envelope.
Object? fixtureData(String name) => fixture(name)['data'];
