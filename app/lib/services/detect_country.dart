import 'iana_timezone_io.dart' if (dart.library.html) 'iana_timezone_web.dart';

const _supported = {
  'US',
  'CA',
  'GB',
  'AU',
  'DE',
  'FR',
  'IN',
  'JP',
  'AE',
  'BR',
  'MX',
};

const _canadaZones = {
  'America/Toronto',
  'America/Montreal',
  'America/Nipigon',
  'America/Thunder_Bay',
  'America/Iqaluit',
  'America/Pangnirtung',
  'America/Atikokan',
  'America/Winnipeg',
  'America/Rainy_River',
  'America/Resolute',
  'America/Rankin_Inlet',
  'America/Regina',
  'America/Swift_Current',
  'America/Edmonton',
  'America/Cambridge_Bay',
  'America/Yellowknife',
  'America/Inuvik',
  'America/Creston',
  'America/Dawson_Creek',
  'America/Fort_Nelson',
  'America/Vancouver',
  'America/Whitehorse',
  'America/Dawson',
  'America/Halifax',
  'America/Glace_Bay',
  'America/Moncton',
  'America/Goose_Bay',
  'America/Blanc-Sablon',
  'America/St_Johns',
  'Canada/Eastern',
  'Canada/Atlantic',
  'Canada/Central',
  'Canada/Mountain',
  'Canada/Pacific',
  'Canada/Newfoundland',
  'Canada/Saskatchewan',
  'Canada/Yukon',
};

const _mexicoZones = {
  'America/Mexico_City',
  'America/Cancun',
  'America/Merida',
  'America/Monterrey',
  'America/Matamoros',
  'America/Chihuahua',
  'America/Ciudad_Juarez',
  'America/Ojinaga',
  'America/Hermosillo',
  'America/Mazatlan',
  'America/Bahia_Banderas',
  'America/Tijuana',
};

const _brazilZones = {
  'America/Sao_Paulo',
  'America/Fortaleza',
  'America/Recife',
  'America/Bahia',
  'America/Belem',
  'America/Manaus',
  'America/Cuiaba',
  'America/Porto_Velho',
  'America/Boa_Vista',
  'America/Rio_Branco',
  'America/Noronha',
};

/// Maps an IANA time zone (or a Windows zone name) to a Lookup country code.
String? countryFromTimeZone(String? raw) {
  final zone = (raw ?? '').trim();
  if (zone.isEmpty) return null;
  if (_canadaZones.contains(zone)) return 'CA';
  if (_mexicoZones.contains(zone)) return 'MX';
  if (_brazilZones.contains(zone)) return 'BR';
  if (zone == 'Europe/London' || zone == 'Europe/Belfast' || zone == 'GB') return 'GB';
  if (zone.startsWith('Australia/')) return 'AU';
  if (zone == 'Europe/Berlin') return 'DE';
  if (zone == 'Europe/Paris') return 'FR';
  if (zone == 'Asia/Kolkata' || zone == 'Asia/Calcutta') return 'IN';
  if (zone == 'Asia/Tokyo') return 'JP';
  if (zone == 'Asia/Dubai') return 'AE';
  if (zone.startsWith('America/')) return 'US';
  if (zone == 'Newfoundland Standard Time' ||
      zone == 'Newfoundland Daylight Time' ||
      zone == 'Canada Central Standard Time' ||
      zone == 'Atlantic Standard Time' ||
      zone == 'Atlantic Daylight Time') {
    return 'CA';
  }
  return null;
}

/// Shopper country from time zone first, then the OS/browser locale.
String detectShopperCountry({String? localeCountry, String? timeZone}) {
  final fromZone = countryFromTimeZone(timeZone ?? ianaTimeZone());
  if (fromZone != null) return fromZone;
  final locale = (localeCountry ?? '').trim().toUpperCase();
  if (_supported.contains(locale)) return locale;
  return 'US';
}
