class BookmarkSite {
  const BookmarkSite(this.name, this.url);
  final String name;
  final String url;
}

class CountryBookmarks {
  static const Map<String, List<BookmarkSite>> data = {
    'Thailand': [
      BookmarkSite('TDAC (Arrival Card)', 'https://tdac.immigration.go.th/'),
      BookmarkSite('TM30 (Residence Notification)',
          'https://tm30.immigration.go.th/tm30/'),
      BookmarkSite('DTV e-Visa', 'https://www.thaievisa.go.th/'),
      BookmarkSite('Thailand Privilege (Elite Visa)',
          'https://www.thailandprivilege.co.th/'),
      BookmarkSite('Thailand Immigration', 'https://www.immigration.go.th/'),
    ],
    'Singapore': [
      BookmarkSite('ICA e-Services', 'https://www.ica.gov.sg/'),
      BookmarkSite(
          'SG Arrival Card', 'https://eservices.ica.gov.sg/sgarrivalcard/'),
    ],
    'Malaysia': [
      BookmarkSite('Malaysia Digital Arrival Card',
          'https://imigresen-online.imi.gov.my/mdac/main'),
      BookmarkSite('eVISA Malaysia', 'https://malaysiavisa.imi.gov.my/'),
    ],
    'United States': [
      BookmarkSite('EVUS (Electronic Visa Update System)',
          'https://www.evus.gov/evus/#/enrollment/create/individual'),
      BookmarkSite('ESTA (Visa Waiver Program)',
          'https://esta.cbp.dhs.gov/esta'),
    ],
  };
}
