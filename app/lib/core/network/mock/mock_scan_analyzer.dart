/// The offline copy of the backend rules (backend/internal/detect), used when
/// the backend can't be reached, so a check still gives the same answer as
/// online (apart from the optional AI second opinion).
///
/// Keep this in step with detect.go and links.go. test/offline_rules_test.dart
/// compares it with answers the Go code wrote to
/// test/fixtures/offline_rules_golden.json; regenerate that file with
/// `go run ./cmd/offlinegolden` in backend/ after changing the Go rules.
abstract final class MockScanAnalyzer {
  static const _officialDomains = ['gov.bd', 'bkash.com', 'bka.sh', 'nagad.com.bd', 'dutchbanglabank.com', 'banglalink.net', 'mybl.digital', 'robi.com.bd', 'myrobi.go.link', 'grameenphone.com', 'teletalk.com.bd'];

  /// DMP traffic-case SMS come only from these numbers.
  static const _trustedSenders = ['01320042207', '01320042227'];

  static const _shorteners = ['bit.ly', 'tinyurl.com', 't.co', 'goo.gl', 'cutt.ly', 'is.gd', 'rb.gy', 'ow.ly', 'shorturl.at'];

  /// Brands scammers imitate. A domain containing one of these that is not an
  /// official domain is a lookalike.
  static const _brandWords = ['bkash', 'nagad', 'rocket', 'upay', 'dmp', 'btrc', 'gov-bd', 'grameenphone', 'banglalink', 'robi', 'dutchbangla'];

  static const _linkEndings = 'com|net|org|info|bd|xyz|top|click|link|site|online|live|ly|me|co|io|sh|gl|gd|gy|at|cc|tk|ml|ga|cf|gq|pw|ws|app|dev|digital|store|shop|vip|buzz|icu|cyou|win|bid';

  static final _link = RegExp(
    r'''\b(?:https?://|www\.)[^\s<>"']+'''
    r'''|\b(?:[a-z0-9-]+\.)+(?:''' + _linkEndings + r''')\b(?:/[^\s<>"']*)?''',
    caseSensitive: false,
  );

  static final _brand = RegExp(r'bkash|nagad|rocket|bank|dmp|traffic|police|বিকাশ|নগদ|ব্যাংক|পুলিশ', caseSensitive: false);

  /// Phrases that mean the message WARNS about secrets rather than asks for them.
  static final _warn = RegExp(r'do not share|don.t share|never share|শেয়ার করবেন না|কাউকে দেবেন না|dibena|dien na', caseSensitive: false);

  static const _rules = <(String, List<String>)>[
    ('urgency', ['urgent', 'immediately', 'within 24', 'blocked', 'suspend', 'deactivate', 'legal action', 'joruri', 'ajkei', 'block hoye', 'bondho hobe', 'bondho hoye', 'bondho kore deya hobe', 'জরুরি', 'ব্লক', 'আজই', '২৪ ঘণ্টা', 'বন্ধ হয়ে', 'বন্ধ হবে', 'বন্ধ করে দেওয়া হবে']),
    ('asks_secret', ['pin', 'otp', 'password', 'code den', 'code pathan', 'share the code', 'send the code', 'পিন', 'ওটিপি', 'পাসওয়ার্ড']),
    ('too_good', ['won', 'cashback', 'prize', 'lottery', 'bonus', 'gift', 'puroskar', 'ক্যাশব্যাক', 'পুরস্কার', 'লটারি', 'উপহার']),
    ('pay_fast', ['% off', 'discount', 'pay now', 'fine', 'fee', 'refund', 'jorimana', 'ছাড়', 'জরিমানা', 'ফি', 'ফেরত']),
    ('wrong_transfer', ['wrong transaction', 'by mistake', 'vul kore', 'ভুল করে']),
  ];

  static final _ascii = RegExp(r'^[\x00-\x7F]+$');
  static final _ipHost = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
  static final _inWord = RegExp(r'[\p{L}\p{Nd}\p{M}]', unicode: true);

  static Map<String, dynamic> analyze(String message, String? sender) {
    final reasons = <String>[];
    final highlights = <String>[];

    void flag(String code, String text) {
      if (!reasons.contains(code)) reasons.add(code);
      if (text.isNotEmpty && !highlights.contains(text)) highlights.add(text);
    }

    for (final u in _findLinks(message)) {
      for (final code in checkLink(u)) {
        flag(code, u);
      }
    }
    final warns = _warn.hasMatch(message);
    for (final (code, words) in _rules) {
      if (warns && code == 'asks_secret') continue;
      for (final w in words) {
        if (_find(message, w)) flag(code, w);
      }
    }

    final local = normalizeNumber(sender ?? '');
    final trusted = _trustedSenders.contains(local);
    if (!trusted && local.isNotEmpty && _brand.hasMatch(message)) flag('personal_number', '');

    var score = 0.0;
    for (final r in reasons) {
      score += (r == 'asks_secret' || r == 'unofficial_link' || r == 'lookalike_domain' || r == 'apk_download') ? 0.35 : 0.2;
    }
    if (score > 1) score = 1;

    final String risk;
    if (trusted && !reasons.contains('unofficial_link')) {
      risk = 'low'; // never "100% safe"
    } else if (score >= 0.55) {
      risk = 'high';
    } else if (score >= 0.2) {
      risk = 'medium';
    } else {
      risk = 'none';
    }

    return <String, dynamic>{
      'risk': risk,
      'score': score,
      'reasons': reasons,
      'highlights': highlights,
    };
  }

  /// A local 01XXXXXXXXX number, or '' if [s] isn't one.
  static String normalizeNumber(String s) {
    var d = s.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('88')) d = d.substring(2);
    return d.length == 11 && d.startsWith('01') ? d : '';
  }

  /// Why one link looks unsafe. Empty means no red flag was found (not a
  /// guarantee that it is safe).
  static List<String> checkLink(String raw) {
    final h = _hostOf(raw);
    if (h.isEmpty || _isOfficialHost(h)) return const [];
    final out = ['unofficial_link'];
    if (_shorteners.contains(h)) out.add('shortened_link');
    if (_ipHost.hasMatch(h)) out.add('ip_link');
    if (h.contains('xn--')) out.add('punycode_link');
    if (_brandWords.any(h.contains)) out.add('lookalike_domain');
    if (raw.split('?').first.toLowerCase().endsWith('.apk')) out.add('apk_download');
    return out;
  }

  static String _hostOf(String raw) {
    final uri = Uri.tryParse(raw.contains('://') ? raw : 'http://$raw');
    return uri == null ? '' : uri.host.toLowerCase();
  }

  static bool _isOfficialHost(String h) => _officialDomains.any((d) => h == d || h.endsWith('.$d'));

  /// The links in [message], without trailing punctuation and without email
  /// addresses ("karim@gmail.com" is not a link).
  static List<String> _findLinks(String message) {
    final out = <String>[];
    for (final m in _link.allMatches(message)) {
      if (m.start > 0 && message[m.start - 1] == '@') continue;
      var u = m.group(0)!;
      while (u.isNotEmpty && '.,;:!?)\'"।'.contains(u[u.length - 1])) {
        u = u.substring(0, u.length - 1);
      }
      if (u.isNotEmpty) out.add(u);
    }
    return out;
  }

  static bool _find(String text, String word) {
    if (_ascii.hasMatch(word)) {
      return RegExp('(^|[^A-Za-z])${RegExp.escape(word.toLowerCase())}(\$|[^A-Za-z])', caseSensitive: false)
          .hasMatch(text.toLowerCase());
    }
    return _findBangla(text, word);
  }

  /// Finds a Bangla word at the start of a word, so "ফি" (fee) is not found
  /// inside "ফিরব" (will return). Bangla adds endings to words, so the end only
  /// has to be a word boundary for very short words (2 letters or less).
  static bool _findBangla(String text, String word) {
    final short = word.runes.length <= 2;
    for (var from = 0;;) {
      final i = text.indexOf(word, from);
      if (i < 0) return false;
      final end = i + word.length;
      final before = i > 0 && _inWord.hasMatch(String.fromCharCode(text.codeUnitAt(i - 1)));
      final after = end < text.length && _inWord.hasMatch(String.fromCharCode(text.codeUnitAt(end)));
      if (!before && (!short || !after)) return true;
      from = i + 1;
    }
  }
}
