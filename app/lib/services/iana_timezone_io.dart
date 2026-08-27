String? ianaTimeZone() {
  final name = DateTime.now().timeZoneName;
  if (name.contains('/')) return name;
  return name;
}
