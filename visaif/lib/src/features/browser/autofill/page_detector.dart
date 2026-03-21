enum SupportedSite {
  tm30,
  tdac,
  evus,
  genericVisa,
  unknown,
}

class PageDetector {
  static SupportedSite detect(Uri uri) {
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();

    if (host.contains('evus.gov')) return SupportedSite.evus;
    if (host.contains('tm30.immigration.go.th') && path.contains('/tm30/')) {
      return SupportedSite.tm30;
    }
    if (host.contains('tdac')) return SupportedSite.tdac;
    if (host.contains('visa')) return SupportedSite.genericVisa;
    return SupportedSite.unknown;
  }
}
