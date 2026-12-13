import 'package:flutter_test/flutter_test.dart';
import 'package:rawatin/core/utils/formatters.dart';

void main() {
  group('parseKilometerInput', () {
    test('accepts plain and Indonesian thousands-separated kilometers', () {
      expect(parseKilometerInput('35820'), 35820);
      expect(parseKilometerInput('35.820'), 35820);
      expect(parseKilometerInput('35,820'), 35820);
      expect(parseKilometerInput('35 820'), 35820);
    });

    test('rejects malformed or ambiguous values', () {
      expect(parseKilometerInput('35.82'), isNull);
      expect(parseKilometerInput('35,82'), isNull);
      expect(parseKilometerInput('35..820'), isNull);
      expect(parseKilometerInput('-35820'), isNull);
    });
  });
}
