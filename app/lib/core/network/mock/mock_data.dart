/// Demo content. Every brand is made up. Scam Simulator lessons live in
/// content/lessons.json (bundled as assets/data/lessons.json), not here.
abstract final class MockData {
  // Verify every number on the provider's official website before launch.
  static const helplines = <Map<String, dynamic>>[
    {'id': 'bkash', 'nameEn': 'bKash', 'nameBn': 'বিকাশ', 'number': '16247'},
    {'id': 'nagad', 'nameEn': 'Nagad', 'nameBn': 'নগদ', 'number': '16167'},
    {'id': 'rocket', 'nameEn': 'Rocket (Dutch-Bangla Bank)', 'nameBn': 'রকেট (ডাচ্-বাংলা ব্যাংক)', 'number': '16216'},
    {'id': 'emergency', 'nameEn': 'National emergency service', 'nameBn': 'জাতীয় জরুরি সেবা', 'number': '999'},
  ];

  static Map<String, dynamic> guardian() => <String, dynamic>{
        'paired': true,
        'name': 'Ammu',
        'lastAlertAt': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
      };
}
