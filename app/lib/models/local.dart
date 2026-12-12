// 로컬(sqflite)에 저장되는 사용자 데이터 모델.

class Humidor {
  final int id;
  final String name;
  final int sortOrder;
  final String sid; // 기기 간 동기화용 전역 id (로컬 id 는 기기마다 다름)
  final int updated; // 마지막 수정 시각 (ms)
  Humidor({required this.id, required this.name, required this.sortOrder, this.sid = '', this.updated = 0});

  factory Humidor.fromMap(Map<String, Object?> m) => Humidor(
        id: m['id'] as int,
        name: m['name'] as String,
        sortOrder: (m['sort_order'] as int?) ?? 0,
        sid: (m['sid'] as String?) ?? '',
        updated: (m['updated'] as int?) ?? 0,
      );
}

/// 휴미더 안의 재고 한 줄 (같은 시가·비톨라·입고일이면 한 줄)
class StockItem {
  final int id;
  final int humidorId;
  final String cigarId; // 중앙 DB id, 직접 입력이면 "custom:..." 형태
  final String cigarName; // 표시용 (DB 바뀌어도 유지)
  final String? vitola;
  final int qty;
  final int? pricePerStick; // 개비당 가격. KRW 는 원 단위, 그 외 통화는 센트(×100) 단위. 미입력이면 null
  final String currency; // 'KRW' | 'USD' ...
  final String addedDate; // yyyy-MM-dd
  final String? memo;
  final String? photo; // 기기 로컬 사진 파일 이름 (photos/ 아래), 동기화·백업 제외
  final String sid;
  final int updated;

  StockItem({
    required this.id,
    required this.humidorId,
    required this.cigarId,
    required this.cigarName,
    required this.vitola,
    required this.qty,
    required this.pricePerStick,
    this.currency = 'KRW',
    required this.addedDate,
    this.memo,
    this.photo,
    this.sid = '',
    this.updated = 0,
  });

  factory StockItem.fromMap(Map<String, Object?> m) => StockItem(
        id: m['id'] as int,
        humidorId: m['humidor_id'] as int,
        cigarId: m['cigar_id'] as String,
        cigarName: m['cigar_name'] as String,
        vitola: m['vitola'] as String?,
        qty: (m['qty'] as num).toInt(),
        pricePerStick: (m['price_per_stick'] as num?)?.round(),
        currency: (m['currency'] as String?) ?? 'KRW',
        addedDate: m['added_date'] as String,
        memo: m['memo'] as String?,
        photo: m['photo'] as String?,
        sid: (m['sid'] as String?) ?? '',
        updated: (m['updated'] as int?) ?? 0,
      );

  /// 입고일로부터 며칠 숙성됐는지
  int get agingDays {
    final d = DateTime.tryParse(addedDate);
    if (d == null) return 0;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  }
}

/// 흡연 기록 한 건
class SmokeLog {
  final int id;
  final String cigarId;
  final String cigarName;
  final String? vitola;
  final String date; // yyyy-MM-dd
  final double score; // 0~10, 0.5 단위 (v5 이전엔 0~100 정수였음)
  final List<String> tags; // 체크한 노트 태그 id
  final String? noteStart;
  final String? noteMid;
  final String? noteEnd;
  final String? summary; // 총평 (한 줄 소감)
  final String? place;
  final String? pairing;
  final List<String> photos; // photos/ 폴더의 파일 이름들
  final int? stockItemId; // 재고 차감했으면 어디서
  // 기록 당시 재고 스냅샷 (재고에서 바로 기록한 경우만). 가격 단위는 StockItem.pricePerStick 과 동일
  final int? stockPrice;
  final String? stockCurrency;
  final String? stockAdded; // 입고일 yyyy-MM-dd
  final String sid;
  final int updated;

  SmokeLog({
    required this.id,
    required this.cigarId,
    required this.cigarName,
    required this.vitola,
    required this.date,
    required this.score,
    required this.tags,
    this.noteStart,
    this.noteMid,
    this.noteEnd,
    this.summary,
    this.place,
    this.pairing,
    this.photos = const [],
    this.stockItemId,
    this.stockPrice,
    this.stockCurrency,
    this.stockAdded,
    this.sid = '',
    this.updated = 0,
  });

  /// 입고일 → 피운 날까지 숙성 일수. 재고 정보 없으면 null
  int? get agingDaysAtSmoke {
    final a = DateTime.tryParse(stockAdded ?? '');
    final s = DateTime.tryParse(date);
    if (a == null || s == null) return null;
    final n = DateTime(s.year, s.month, s.day).difference(DateTime(a.year, a.month, a.day)).inDays;
    return n < 0 ? 0 : n;
  }

  bool get hasStockInfo => stockPrice != null || stockAdded != null;

  factory SmokeLog.fromMap(Map<String, Object?> m) => SmokeLog(
        id: m['id'] as int,
        cigarId: m['cigar_id'] as String,
        cigarName: m['cigar_name'] as String,
        vitola: m['vitola'] as String?,
        date: m['date'] as String,
        score: (m['score'] as num).toDouble(),
        tags: ((m['tags'] as String?) ?? '').split(',').where((e) => e.isNotEmpty).toList(),
        noteStart: m['note_start'] as String?,
        noteMid: m['note_mid'] as String?,
        noteEnd: m['note_end'] as String?,
        summary: m['summary'] as String?,
        place: m['place'] as String?,
        pairing: m['pairing'] as String?,
        photos: ((m['photos'] as String?) ?? '').split(',').where((e) => e.isNotEmpty).toList(),
        stockItemId: m['stock_item_id'] as int?,
        stockPrice: m['stock_price'] as int?,
        stockCurrency: m['stock_currency'] as String?,
        stockAdded: m['stock_added'] as String?,
        sid: (m['sid'] as String?) ?? '',
        updated: (m['updated'] as int?) ?? 0,
      );
}


/// 위시리스트 항목 (다음에 살 것)
class WishItem {
  final int id;
  final String cigarId; // 중앙 DB id 또는 "custom:..."
  final String cigarName;
  final String? vitola;
  final String? memo;
  final int priority; // 0 낮음 · 1 보통 · 2 꼭
  final String created; // yyyy-MM-dd
  final String sid;
  final int updated;

  WishItem({
    required this.id,
    required this.cigarId,
    required this.cigarName,
    this.vitola,
    this.memo,
    this.priority = 1,
    required this.created,
    this.sid = '',
    this.updated = 0,
  });

  factory WishItem.fromMap(Map<String, Object?> m) => WishItem(
        id: m['id'] as int,
        cigarId: m['cigar_id'] as String,
        cigarName: m['cigar_name'] as String,
        vitola: m['vitola'] as String?,
        memo: m['memo'] as String?,
        priority: (m['priority'] as int?) ?? 1,
        created: m['created'] as String,
        sid: (m['sid'] as String?) ?? '',
        updated: (m['updated'] as int?) ?? 0,
      );
}
