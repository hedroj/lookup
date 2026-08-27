import 'package:lookup_app/services/detect_country.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Toronto time zone is Canada, not United States', () {
    expect(countryFromTimeZone('America/Toronto'), 'CA');
    expect(countryFromTimeZone('America/Vancouver'), 'CA');
    expect(countryFromTimeZone('America/St_Johns'), 'CA');
    expect(detectShopperCountry(localeCountry: 'US', timeZone: 'America/Toronto'), 'CA');
  });

  test('New York time zone is United States', () {
    expect(countryFromTimeZone('America/New_York'), 'US');
    expect(detectShopperCountry(localeCountry: 'CA', timeZone: 'America/New_York'), 'US');
  });

  test('locale is used when the time zone is unknown', () {
    expect(detectShopperCountry(localeCountry: 'GB', timeZone: ''), 'GB');
  });
}
