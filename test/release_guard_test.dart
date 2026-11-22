import 'package:flutter_test/flutter_test.dart';

import '../tool/check_release.dart';

void main() {
  test('the release signing guard is in place (tool/check_release.dart)', () {
    expect(checkRelease(), isEmpty);
  });
}
