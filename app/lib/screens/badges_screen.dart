import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/cigar_repo.dart';
import '../data/recommender.dart';
import '../l10n.dart';
import '../models/local.dart';
import '../state.dart';
import '../theme.dart';
import 'detail_screen.dart';
import 'diary_screen.dart' show openLogSheet;
import 'feedback_sheet.dart';
import 'record_screen.dart';
import 'wishlist_sheet.dart';

/// 홈 대시보드: 헤더 · (ko) 카페 배너 · 연말 결산 카드 · 요약 타일 · 오늘 뭐 피울까 · 최근 기록 · 내 미각(노트→추천) · 나와 잘 맞을 시가
class BadgesScreen extends StatefulWidget {
  /// 하단 탭 이동 (0 홈 · 1 휴미더 · 2 다이어리 · 3 탐색)
  final void Function(int tab)? onGoTab;
  const BadgesScreen({super.key, this.onGoTab});
  @override
  State<BadgesScreen> createState() => _BadgesScreenState();
}

/// 연말 시즌 (12/1 ~ 다음해 1/15): 헤더 로고·히어로 카드·포인트 색
bool get isSeason {
  final n = DateTime.now();
  return n.month == 12 || (n.month == 1 && n.day <= 15);
}

/// 시즌 포인트 색 (딥그린) — 시즌 아니면 기존 accent
Color get seasonAccent => isSeason ? const Color(0xFF1C3128) : C.accent;

class _BadgesScreenState extends State<BadgesScreen> {
  final Set<String> _pick = {}; // 미각 카드에서 고른 노트 → 추천

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final repo = st.repo;
    final smoked = st.smokedIds.where((id) => repo.byId(id) != null).toSet();
    final tasted = st.tastedTags.where((t) => repo.tag(t) != null).toSet();

    // 이번 주(월~일) 기록
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final weekLogs = st.logs.where((l) {
      final d = DateTime.tryParse(l.date);
      return d != null && !d.isBefore(weekStart);
    }).length;
    final stock = st.allStock.where((x) => x.qty > 0).toList();
    final aged = stock.where((x) => x.agingDays >= 30).fold(0, (a, x) => a + x.qty);

    // 오늘 뭐 피울까: 재고 중 (1) 내 평점 높은 것 (2) 숙성 오래된 것 (3) 아직 안 피운 것 — 시가별 1개
    final picks = _todayPicks(st, stock);
    final recent = [...st.logs]..sort((a, b) => b.date.compareTo(a.date) != 0 ? b.date.compareTo(a.date) : b.id.compareTo(a.id));

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            // 브랜드 헤더
            Padding(
              padding: const EdgeInsets.only(bottom: 14, top: 4),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(isSeason ? 'assets/brand/play_icon_season_512.png' : 'assets/brand/play_icon_512.png', width: 44, height: 44),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('MyHumidor', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: C.text, fontFamily: 'serif')),
                    SubText(
                      st.logs.isEmpty
                          ? tr('내 휴미더 · 시가 노트', 'My humidor · cigar notes')
                          : tr('${st.logs.length}회 · 평균 ${fmtScore(st.avgScore)}점', '${st.logs.length} smoked · avg ${fmtScore(st.avgScore)}'),
                      size: 12,
                    ),
                  ]),
                ),
                const SizedBox(width: 8),
                const FeedbackButton(), // 제작자에게 제안
                const SizedBox(width: 6),
                const _LangToggle(),
              ]),
            ),
            if (L10n.isKo) ...[const _CafeBanner(), const SizedBox(height: 14)],
            if (isSeason && st.logs.isNotEmpty) ...[_YearCard(st: st), const SizedBox(height: 14)],

            // 요약 타일
            Row(children: [
              _Tile(n: '$weekLogs', unit: tr('건', ''), label: tr('이번 주 기록', 'Logged this week'), onTap: () => widget.onGoTab?.call(2)),
              const SizedBox(width: 8),
              _Tile(n: '${st.totalQty}', unit: tr('개비', ''), label: tr('휴미더 재고', 'In humidor'), onTap: () => widget.onGoTab?.call(1)),
              const SizedBox(width: 8),
              _Tile(n: '$aged', unit: tr('개비', ''), label: tr('30일+ 숙성', 'Aged 30d+'), onTap: () => widget.onGoTab?.call(1)),
            ]),
            const SizedBox(height: 14),

            // 오늘 뭐 피울까
            if (picks.isNotEmpty) ...[
              _Section(
                title: tr('오늘 뭐 피울까', 'What to smoke today'),
                action: tr('휴미더 보기', 'Humidor'),
                onAction: () => widget.onGoTab?.call(1),
                children: [
                  for (final p in picks)
                    _Row(
                      title: p.item.cigarName,
                      sub: p.reason,
                      onTap: () {
                        final c = repo.byId(p.item.cigarId);
                        if (c != null) Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(cigar: c)));
                      },
                      trailing: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: seasonAccent, padding: const EdgeInsets.symmetric(horizontal: 14), minimumSize: const Size(0, 32), tapTargetSize: MaterialTapTargetSize.shrinkWrap, textStyle: const TextStyle(fontSize: 12)),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RecordScreen(cigarId: p.item.cigarId, cigarName: p.item.cigarName, vitola: p.item.vitola, deductStockId: p.item.id))),
                        child: Text(tr('기록', 'Log')),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ],

            // 최근 기록
            if (recent.isNotEmpty) ...[
              _Section(
                title: tr('최근 기록', 'Recent'),
                action: tr('다이어리', 'Diary'),
                onAction: () => widget.onGoTab?.call(2),
                children: [
                  for (final l in recent.take(3))
                    _Row(
                      title: [l.cigarName, if (l.vitola != null && l.vitola!.isNotEmpty) l.vitola!].join(' '),
                      sub: [fmtShort(l.date), if (l.place != null && l.place!.isNotEmpty) l.place!, if (l.tags.isNotEmpty) l.tags.take(4).map(repo.tagName).join('·')].join(' · '),
                      onTap: () => openLogSheet(context, l),
                      trailing: Text(fmtScore(l.score), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.accent)),
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ] else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(children: [
                    const Icon(Icons.edit_note, color: C.accent, size: 22),
                    const SizedBox(width: 12),
                    Expanded(child: SubText(tr('첫 기록을 남기면 여기에 최근 기록과 취향이 쌓여요', 'Log your first cigar — your recent smokes and palate will show up here'), size: 13)),
                    TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecordScreen())), child: Text(tr('기록', 'Log'))),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
            ],

            // 내 미각 — 노트를 누르면 그 노트가 나는 시가 추천
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(tr('내 미각', 'My palate'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    const Spacer(),
                    SubText(tr('${repo.tagCount}개 노트 중 ${tasted.length}개 구분', '${tasted.length} of ${repo.tagCount} notes identified')),
                  ]),
                  const SizedBox(height: 10),
                  for (final g in repo.tagGroups) ...[
                    SubText(g.name, size: 11),
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final t in g.tags)
                        NoteChip(
                          label: t.name,
                          small: true,
                          selected: tasted.contains(t.id),
                          dashed: !tasted.contains(t.id),
                          picked: _pick.contains(t.id),
                          onTap: () => setState(() => _pick.contains(t.id) ? _pick.remove(t.id) : _pick.add(t.id)),
                        ),
                    ]),
                    const SizedBox(height: 8),
                  ],
                  if (_pick.isEmpty)
                    Row(children: [
                      const Icon(Icons.touch_app_outlined, size: 14, color: C.hint),
                      const SizedBox(width: 6),
                      Expanded(child: SubText(tr('노트를 누르면 그 노트가 나는 시가를 찾아줘요', 'Tap notes to find cigars with those notes'), size: 12)),
                      if (st.profile != null && st.profile!.ready)
                        TextButton(
                          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                          onPressed: () => setState(() => _pick.addAll(st.profile!.topTags(4))),
                          child: Text(tr('내 취향으로', 'My top notes'), style: const TextStyle(fontSize: 12)),
                        ),
                    ])
                  else ...[
                    const Divider(height: 20),
                    Row(children: [
                      const Icon(Icons.search, size: 14, color: C.accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(tr('${_pick.map(repo.tagName).join('·')} 나는 시가', 'Cigars with ${_pick.map(repo.tagName).join(' · ')}'),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.accent), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        onPressed: () => setState(() => _pick.clear()),
                        child: Text(tr('지우기', 'Clear'), style: const TextStyle(fontSize: 12)),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Builder(builder: (_) {
                      final stockIds = st.allStock.where((x) => x.qty > 0).map((x) => x.cigarId).toSet();
                      final found = Recommender(repo).byTags(_pick, smoked, limit: 10, stockIds: stockIds);
                      if (found.isEmpty) return SubText(tr('이 조합이 다 나는 시가는 아직 없어요 — 노트를 줄여보세요', 'No cigar has all of these yet — try fewer notes'), size: 12);
                      return Column(children: [for (final r in found) _RecoRow(r: r, repo: repo)]);
                    }),
                  ],
                ]),
              ),
            ),
            const SizedBox(height: 14),

            // 추천 (맨 아래)
            if (st.profile != null && st.profile!.ready && (st.recos.isNotEmpty || st.recosInStock.isNotEmpty)) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('나와 잘 맞을 시가', 'Cigars you may like'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    const SizedBox(height: 4),
                    SubText(
                      st.topRatedNames.isEmpty
                          ? tr('내가 자주 체크한 노트(${st.profile!.topTags(3).map(repo.tagName).join('·')})와 비슷한 시가예요',
                              'Similar to the notes you pick most (${st.profile!.topTags(3).map(repo.tagName).join(' · ')})')
                          : tr('점수 높게 준 ${st.topRatedNames.join(', ')} 와 비슷해요', 'Similar to your top-rated ${st.topRatedNames.join(', ')}'),
                      size: 12,
                    ),
                    if (st.recosInStock.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Row(children: [
                        const Icon(Icons.inventory_2_outlined, size: 14, color: C.accent),
                        const SizedBox(width: 6),
                        Text(tr('지금 휴미더에서', 'In your humidor now'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.accent)),
                      ]),
                      const SizedBox(height: 8),
                      for (final r in st.recosInStock) _RecoRow(r: r, repo: repo),
                    ],
                    if (st.recos.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Row(children: [
                        const Icon(Icons.shopping_bag_outlined, size: 14, color: C.sub),
                        const SizedBox(width: 6),
                        Text(tr('다음에 사볼 것', 'Worth buying next'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.sub)),
                      ]),
                      const SizedBox(height: 8),
                      for (final r in st.recos) _RecoRow(r: r, repo: repo),
                    ],
                  ]),
                ),
              ),
              const SizedBox(height: 14),
            ] else if (st.logs.isNotEmpty && st.logs.length < 5) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(children: [
                    const Icon(Icons.auto_awesome_outlined, color: C.accent, size: 20),
                    const SizedBox(width: 12),
                    Expanded(child: SubText(tr('기록 ${5 - st.logs.length}개만 더 남기면 취향 기반 추천이 열려요', 'Log ${5 - st.logs.length} more to unlock recommendations'), size: 13)),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }

  /// 재고에서 오늘 피울 후보 3개: 내 평점 높은 것 → 숙성 오래된 것 → 아직 안 피운 것. 같은 시가는 한 번만.
  List<_Pick> _todayPicks(AppState st, List<StockItem> stock) {
    if (stock.isEmpty) return const [];
    final best = <String, double>{};
    final cnt = <String, int>{};
    for (final l in st.logs) {
      cnt[l.cigarId] = (cnt[l.cigarId] ?? 0) + 1;
      if (l.score > (best[l.cigarId] ?? -1)) best[l.cigarId] = l.score;
    }
    final hname = {for (final h in st.humidors) h.id: h.name};
    String base(StockItem x) => tr('${hname[x.humidorId] ?? ''} · ${x.agingDays}일 숙성', '${hname[x.humidorId] ?? ''} · aged ${x.agingDays}d');
    final out = <_Pick>[];
    final used = <String>{};
    // 1) 내 평점 8 이상인 것 중 최고
    final rated = stock.where((x) => (best[x.cigarId] ?? 0) >= 8).toList()..sort((a, b) => best[b.cigarId]!.compareTo(best[a.cigarId]!));
    if (rated.isNotEmpty) {
      final x = rated.first;
      out.add(_Pick(x, tr('${base(x)} · 내 평점 ${fmtScore(best[x.cigarId]!)}', '${base(x)} · my best ${fmtScore(best[x.cigarId]!)}')));
      used.add(x.cigarId);
    }
    // 2) 숙성 가장 오래된 것
    final aged = stock.where((x) => !used.contains(x.cigarId)).toList()..sort((a, b) => b.agingDays.compareTo(a.agingDays));
    if (aged.isNotEmpty && aged.first.agingDays >= 14) {
      final x = aged.first;
      out.add(_Pick(x, tr('${base(x)} · 충분히 쉬었어요', '${base(x)} · well rested')));
      used.add(x.cigarId);
    }
    // 3) 아직 안 피운 것 (최근 입고순)
    final fresh = stock.where((x) => !used.contains(x.cigarId) && (cnt[x.cigarId] ?? 0) == 0).toList()..sort((a, b) => b.addedDate.compareTo(a.addedDate));
    if (fresh.isNotEmpty) {
      final x = fresh.first;
      out.add(_Pick(x, tr('${base(x)} · 아직 안 피움', '${base(x)} · not tried yet')));
      used.add(x.cigarId);
    }
    // 부족하면 숙성순으로 채움
    for (final x in stock.where((x) => !used.contains(x.cigarId)).toList()..sort((a, b) => b.agingDays.compareTo(a.agingDays))) {
      if (out.length >= 3) break;
      out.add(_Pick(x, base(x)));
      used.add(x.cigarId);
    }
    return out.take(3).toList();
  }
}

class _Pick {
  final StockItem item;
  final String reason;
  const _Pick(this.item, this.reason);
}

/// 연말 결산 카드 — 올해 기록 요약 (12/1 ~ 1/15 노출, 1월엔 지난해 기준)
class _YearCard extends StatelessWidget {
  final AppState st;
  const _YearCard({required this.st});
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final year = now.month == 1 ? now.year - 1 : now.year;
    final logs = st.logs.where((l) => l.date.startsWith('$year-')).toList();
    if (logs.isEmpty) return const SizedBox.shrink();
    final repo = st.repo;
    final avg = logs.map((l) => l.score).reduce((a, b) => a + b) / logs.length;
    final brands = <String, int>{};
    for (final l in logs) {
      final b = repo.byId(l.cigarId)?.brand ?? l.cigarName.split(' ').first;
      brands[b] = (brands[b] ?? 0) + 1;
    }
    final topBrand = (brands.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).firstOrNull?.key;
    final best = logs.map((l) => l.score).reduce((a, b) => a > b ? a : b);
    final bestCount = logs.where((l) => l.score == best).length;
    final places = logs.map((l) => (l.place ?? '').trim()).where((p) => p.isNotEmpty).toSet().length;
    // 올해의 시가: 점수순 상위 3 (같은 시가 1회)
    final seen = <String>{};
    final top = <SmokeLog>[];
    for (final l in [...logs]..sort((a, b) => b.score.compareTo(a.score))) {
      if (seen.add(l.cigarId)) top.add(l);
      if (top.length == 3) break;
    }
    const gold = Color(0xFFD9A06B);
    const cream = Color(0xFFF6F1EA);
    const muted = Color(0xFFCBBFA8);
    Widget stat(String n, String l) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(n, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: cream)),
          Text(l, style: const TextStyle(fontSize: 11, color: muted)),
        ]);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const RadialGradient(center: Alignment(1, -1), radius: 1.6, colors: [Color(0xFF2E4A3C), Color(0xFF1C3128), Color(0xFF15261F)], stops: [0, 0.45, 1]),
        boxShadow: [BoxShadow(color: const Color(0xFF15261F).withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(tr('$year · 나의 시가', '$year · MY YEAR IN CIGARS'), style: const TextStyle(fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w700, color: gold)),
          const Spacer(),
          const Text('✦ ✦ ✦', style: TextStyle(fontSize: 12, letterSpacing: 4, color: Color(0x8CD9A06B))),
        ]),
        const SizedBox(height: 4),
        Text(tr('${logs.length}개비, 좋은 한 해', '${logs.length} cigars, a good year'), style: const TextStyle(fontFamily: 'serif', fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: cream)),
        const SizedBox(height: 2),
        Text(
          [tr('평균 ${fmtScore(avg)}점', 'avg ${fmtScore(avg)}'), if (topBrand != null) tr('가장 많이 핀 $topBrand', 'most smoked $topBrand')].join(' · '),
          style: const TextStyle(fontSize: 12, color: muted),
        ),
        const SizedBox(height: 12),
        Row(children: [
          stat(fmtScore(best), tr('최고점 $bestCount회', 'best ×$bestCount')),
          const SizedBox(width: 18),
          stat('${brands.length}', tr('브랜드', 'brands')),
          if (places > 0) ...[const SizedBox(width: 18), stat('$places', tr('장소', 'places'))],
        ]),
        if (top.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(height: 1, color: const Color(0x40D9A06B)),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(style: const TextStyle(fontSize: 12, color: Color(0xFFE9DFC9)), children: [
              TextSpan(text: tr('올해의 시가  ', 'Top of the year  '), style: const TextStyle(color: gold, fontWeight: FontWeight.w700)),
              TextSpan(text: top.map((l) => '${l.cigarName} ${fmtScore(l.score)}').join(' · ')),
            ]),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  final String n, unit, label;
  final VoidCallback? onTap;
  const _Tile({required this.n, required this.unit, required this.label, this.onTap});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          margin: EdgeInsets.zero,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: n, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: C.text)),
                  if (unit.isNotEmpty) TextSpan(text: ' $unit', style: const TextStyle(fontSize: 12, color: C.sub)),
                ])),
                const SizedBox(height: 2),
                Text(label, style: const TextStyle(fontSize: 11, color: C.sub), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ),
        ),
      );
}

class _Section extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final List<Widget> children;
  const _Section({required this.title, this.action, this.onAction, required this.children});
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const Spacer(),
              if (action != null)
                InkWell(
                  onTap: onAction,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(action!, style: const TextStyle(fontSize: 12, color: C.accent, fontWeight: FontWeight.w600)),
                      const Icon(Icons.chevron_right, size: 16, color: C.accent),
                    ]),
                  ),
                ),
            ]),
            const SizedBox(height: 4),
            ...children,
          ]),
        ),
      );
}

class _Row extends StatelessWidget {
  final String title, sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  const _Row({required this.title, required this.sub, this.trailing, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            const CigarThumb(size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(fontSize: 11.5, color: C.sub), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
          ]),
        ),
      );
}

class _RecoRow extends StatelessWidget {
  final Reco r;
  final CigarRepo repo;
  const _RecoRow({required this.r, required this.repo});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(cigar: r.cigar))),
        child: Row(children: [
          const CigarThumb(size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.cigar.fullName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(r.reason(repo), style: const TextStyle(fontSize: 11, color: C.sub), maxLines: 2, overflow: TextOverflow.ellipsis),
            ]),
          ),
          if (!r.inStock) WishButton(cigar: r.cigar, size: 20),
          const Icon(Icons.chevron_right, size: 18, color: C.hint),
        ]),
      ),
    );
  }
}

/// 홈 우상단 언어 토글 (KO / EN)
class _LangToggle extends StatelessWidget {
  const _LangToggle();
  @override
  Widget build(BuildContext context) {
    final ko = L10n.isKo;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: L10n.toggle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(border: Border.all(color: C.line), borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('KO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ko ? C.accent : C.hint)),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('·', style: TextStyle(fontSize: 11, color: C.hint))),
          Text('EN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ko ? C.hint : C.accent)),
        ]),
      ),
    );
  }
}

/// 한국어 사용자용 카페 배너 — 네이버 카페 Cigar Aficionados (정보 공유 커뮤니티 링크, 판매·구매 문구 없음)
class _CafeBanner extends StatelessWidget {
  const _CafeBanner();
  static const _url = 'https://m.cafe.naver.com/cigaraficionado';
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => launchUrl(Uri.parse(_url), mode: LaunchMode.externalApplication),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFBF7F0), Color(0xFFF1E7D8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            border: Border.all(color: const Color(0xFFE3D3B8)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.chat_bubble_outline, color: C.gold, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RichText(
                  text: const TextSpan(style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.text), children: [
                    TextSpan(text: '시가 정보는 '),
                    TextSpan(text: 'Cigar Aficionados', style: TextStyle(color: Color(0xFF8A6A3A))),
                  ]),
                ),
                const SizedBox(height: 2),
                const Text('네이버 카페 · 시연기 · 보관 팁 · 정모 소식', style: TextStyle(fontSize: 11.5, color: Color(0xFF8C7E70))),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFFB8A58A)),
          ]),
        ),
      ),
    );
  }
}
