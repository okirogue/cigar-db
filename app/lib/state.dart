import 'package:flutter/foundation.dart';

import 'data/badges.dart';
import 'data/cigar_repo.dart';
import 'data/local_db.dart';
import 'data/place_repo.dart';
import 'data/place_reviews.dart';
import 'data/share_stats.dart';
import 'data/sync.dart';
import 'data/recommender.dart';
import 'models/cigar.dart';
import 'models/local.dart';

/// 화면들이 공유하는 사용자 데이터 상태. DB 변경 후 reload() 호출.
class AppState extends ChangeNotifier {
  final repo = CigarRepo.instance;
  final db = LocalDb.instance;

  List<Humidor> humidors = [];
  Map<int, int> qtyByHumidor = {};
  List<StockItem> allStock = [];
  List<WishItem> wishlist = [];
  List<SmokeLog> logs = [];
  bool ready = false;

  Future<void> init() async {
    Sync.instance.attach(this);
    await repo.load();
    await _guard(PlaceRepo.instance.load);
    for (final j in await db.customCigars()) {
      repo.addCustom(Cigar.fromJson(j));
    }
    await reload();
    ready = true;
    notifyListeners();
    // 이하는 부가 작업: 하나가 실패해도 다음으로 (앱은 이미 떠 있음)
    // 뱃지 기준선: 지금 딴 것들을 "본 것"으로 저장 (업데이트로 늘어난 뱃지에 폭죽이 몰아서 안 터지게)
    await _guard(() => Badges.takeNew(this));
    if (LocalDb.scoresRescaled) {
      LocalDb.scoresRescaled = false;
      // 점수 스케일 변경분을 서버 공유본에도 반영 (공유 꺼져 있으면 내부에서 무시)
      await _guard(() => ShareStats.instance.backfill(logs));
    }
    // 집계 기본 ON: 아직 안 올린 기존 기록·전송 실패분을 조용히 올림
    await _guard(() => ShareStats.instance.syncOnStart(logs));
    // 운영자 동기화(켜져 있을 때만): 올리고 받기
    await _guard(() => Sync.instance.syncNow());
    // 시가 DB 원격 갱신 (스토어 업데이트 없이 DB 만 새로): 바뀌면 화면 갱신
    await _guard(() async {
      if (await repo.refreshRemote()) {
        _recompute();
        notifyListeners();
      }
    });
    await _guard(() async {
      if (await PlaceRepo.instance.refreshRemote()) notifyListeners();
    });
    await _guard(PlaceReviews.instance.loadAll);
  }

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      debugPrint('AppState.init step failed: $e');
    }
  }

  Future<void> reload() async {
    humidors = await db.humidors();
    qtyByHumidor = await db.qtyByHumidor();
    allStock = await db.stock();
    wishlist = await db.wishlist();
    logs = await db.logs();
    _recompute();
    notifyListeners();
    Sync.instance.schedule(); // 켜져 있으면 잠시 뒤 변경분 올림 (꺼져 있으면 아무것도 안 함)
  }

  int get totalQty => qtyByHumidor.values.fold(0, (a, b) => a + b);

  /// 재고 가격 합계 (통화별, 저장 단위 그대로). humidorId 가 null 이면 전체.
  Map<String, int> stockValue([int? humidorId]) {
    final out = <String, int>{};
    for (final s in allStock) {
      if (humidorId != null && s.humidorId != humidorId) continue;
      if (s.qty <= 0 || s.pricePerStick == null) continue;
      out[s.currency] = (out[s.currency] ?? 0) + s.pricePerStick! * s.qty;
    }
    return out;
  }
  bool get canAddHumidor => humidors.length < LocalDb.maxHumidors;

  List<StockItem> stockIn(int humidorId) => allStock.where((s) => s.humidorId == humidorId).toList();

  /// 피워본 시가 id 집합 (도감용)
  Set<String> get smokedIds => logs.map((l) => l.cigarId).toSet();
  Set<String> get wishIds => wishlist.map((w) => w.cigarId).toSet();
  bool inWishlist(String cigarId) => wishlist.any((w) => w.cigarId == cigarId);

  /// 위시리스트 토글. 추가됐으면 true.
  Future<bool> toggleWish(Cigar c, {String? vitola, String? memo}) async {
    if (inWishlist(c.id)) {
      await db.deleteWishByCigar(c.id);
      await reload();
      return false;
    }
    await db.addWish(cigarId: c.id, cigarName: c.fullName, vitola: vitola, memo: memo);
    await reload();
    return true;
  }

  /// 체크해 본 노트 태그 집합 (미각용)
  Set<String> get tastedTags => {for (final l in logs) ...l.tags};

  double get avgScore => logs.isEmpty ? 0 : logs.map((l) => l.score).reduce((a, b) => a + b) / logs.length;

  /// 취향 프로필 · 추천 (기록 바뀔 때마다 reload에서 재계산)
  TasteProfile? profile;
  List<Reco> recos = []; // 다음에 사볼 것 (안 피워봤고 휴미더에도 없는 것)
  List<Reco> recosInStock = []; // 지금 휴미더에서 피울 것

  /// 추천 근거가 된 "점수 높게 준" 시가 이름들 (중복 제거, 점수순 최대 3개)
  List<String> get topRatedNames {
    final seen = <String>{};
    final sorted = [...logs]..sort((a, b) => b.score.compareTo(a.score));
    final out = <String>[];
    for (final l in sorted) {
      if (l.score < 8 || !seen.add(l.cigarId)) continue;
      out.add(l.cigarName);
      if (out.length >= 3) break;
    }
    return out;
  }

  String _recoKey = '';

  /// 추천 재계산은 입력(기록·재고·DB 판)이 바뀌었을 때만 — reload 마다 시가 2,600개를 훑지 않게
  void _recompute() {
    final key = StringBuffer(repo.rev)
      ..write('|')
      ..write(logs.length);
    for (final l in logs) {
      key
        ..write(';')
        ..write(l.id)
        ..write(':')
        ..write(l.cigarId)
        ..write(':')
        ..write(l.date)
        ..write(':')
        ..write(l.score)
        ..write(':')
        ..write(l.tags.length);
    }
    key.write('|');
    for (final s in allStock) {
      if (s.qty > 0) {
        key
          ..write(s.cigarId)
          ..write(',');
      }
    }
    final k = key.toString();
    if (k == _recoKey && profile != null) return;
    _recoKey = k;
    profile = TasteProfile.build(logs, repo);
    final stockIds = allStock.where((s) => s.qty > 0).map((s) => s.cigarId).toSet();
    final all = Recommender(repo).forMe(profile!, smokedIds, limit: 40, stockIds: stockIds);
    recosInStock = all.where((r) => r.inStock).take(4).toList();
    recos = all.where((r) => !r.inStock).take(8).toList();
  }
}
