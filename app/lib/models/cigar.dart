import '../l10n.dart';
// 중앙 DB(assets/cigars.json)의 시가 한 라인.
class Cigar {
  final String id;
  final String brand;
  final String name;
  final bool cuban;
  final List<String> vitolas;
  final List<String> official; // 공식 노트 태그 id
  final List<String> review; // 리뷰 노트 태그 id
  final Map<String, int> votes; // 2곳 이상 합의된 태그 → 출처 수
  final Map<String, String> specs;
  final int? dojoScore;
  final List<String> aliases;
  final List<String> legacyIds; // 병합돼 사라진 옛 id (사용자 기록 호환)
  final bool tubos;

  Cigar({
    required this.id,
    required this.brand,
    required this.name,
    required this.cuban,
    required this.vitolas,
    required this.official,
    required this.review,
    required this.votes,
    required this.specs,
    required this.dojoScore,
    required this.aliases,
    this.legacyIds = const [],
    required this.tubos,
  });

  factory Cigar.fromJson(Map<String, dynamic> j) {
    final specs = <String, String>{};
    (j['specs'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      specs[k] = v.toString();
    });
    final votes = <String, int>{};
    (j['votes'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      votes[k] = (v as num).toInt();
    });
    return Cigar(
      id: j['id'] as String,
      brand: j['brand'] as String,
      name: j['name'] as String,
      cuban: j['cuban'] == true,
      vitolas: List<String>.from(j['vitolas'] ?? const []),
      official: List<String>.from(j['official'] ?? const []),
      review: List<String>.from(j['review'] ?? const []),
      votes: votes,
      specs: specs,
      dojoScore: (j['rating'] as Map<String, dynamic>?)?['dojo'] as int?,
      aliases: List<String>.from(j['aliases'] ?? const []),
      legacyIds: List<String>.from(j['legacy'] ?? const []),
      tubos: j['tubos'] == true,
    );
  }

  /// 표시용 이름: "Romeo y Julieta Romeo No.1". 라인명이 브랜드명으로 시작하면(My Father, Punch Punch) 중복 안 붙임
  String get fullName => name.toLowerCase().startsWith(brand.toLowerCase()) ? name : '$brand $name';

  /// 모든 노트 태그 (공식 우선, 중복 제거)
  List<String> get allTags {
    final seen = <String>{};
    final out = <String>[];
    for (final t in [...official, ...review]) {
      if (seen.add(t)) out.add(t);
    }
    return out;
  }

  bool get hasNotes => official.isNotEmpty || review.isNotEmpty;

  /// 사용자가 직접 추가한 시가 (중앙 DB에 없음)
  bool get isCustom => id.startsWith('custom:');

  Map<String, dynamic> toJson() => {
        'id': id,
        'brand': brand,
        'name': name,
        'cuban': cuban,
        'vitolas': vitolas,
        'official': official,
        'review': review,
        'votes': votes,
        'specs': specs,
        if (dojoScore != null) 'rating': {'dojo': dojoScore},
        'aliases': aliases,
        'tubos': tubos,
      };

  String get country => cuban ? '쿠바' : '';

  /// 검색용 소문자 문자열 (악센트 제거: Bolívar → bolivar, Hoyo Épicure → epicure)
  late final String searchText = foldAccents([
    brand,
    name,
    ...aliases,
    if (cuban) 'cuba cuban 쿠바 쿠반',
  ].join(' ').toLowerCase());
}

const _accentMap = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ñ': 'n', 'ç': 'c', 'ý': 'y', 'ÿ': 'y', 'ß': 'ss', 'æ': 'ae', 'œ': 'oe',
};

/// 라틴 악센트 문자를 기본 알파벳으로 (소문자 입력 가정). 검색어·검색 대상 양쪽에 적용.
String foldAccents(String s) {
  final sb = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    sb.write(_accentMap[ch] ?? ch);
  }
  return sb.toString();
}

/// 검색어 → 단어 목록 (소문자·악센트 제거·공백 분리). 탐색·휴미더·다이어리·피커 검색이 같은 규칙을 쓴다.
List<String> searchWords(String query) => foldAccents(query.trim().toLowerCase()).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

/// 검색 대상 문자열을 검색어와 같은 규칙으로 정리
String searchFold(String text) => foldAccents(text.toLowerCase());

/// 노트 태그 사전 (assets/tags.json)
class TagDef {
  final String id;
  final String ko;
  final String en;
  final String hint;
  final String hintEn;
  final String groupId;
  final String groupKo;
  final String groupEn;
  TagDef(this.id, this.ko, this.hint, this.groupId, this.groupKo, {String? en, String? hintEn, String? groupEn})
      : en = en ?? ko,
        hintEn = hintEn ?? hint,
        groupEn = groupEn ?? groupKo;

  /// 현재 언어 이름/힌트
  String get name => L10n.isKo ? ko : en;
  String get hintText => L10n.isKo ? hint : hintEn;
  String get groupName => L10n.isKo ? groupKo : groupEn;
}

class TagGroup {
  final String id;
  final String ko;
  final String en;
  final List<TagDef> tags;
  TagGroup(this.id, this.ko, this.tags, {String? en}) : en = en ?? ko;
  String get name => L10n.isKo ? ko : en;
}
