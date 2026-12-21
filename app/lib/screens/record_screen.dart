import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../models/local.dart';
import '../data/photos.dart';
import 'crop_screen.dart';
import '../data/analytics.dart';
import '../data/badges.dart';
import '../data/share_stats.dart';
import '../state.dart';
import '../theme.dart';
import 'celebrate.dart';
import 'picker_screen.dart';
import 'add_stock_screen.dart' show stripVitolaBrand;

/// 기록 추가: 시가 → 느낀 노트 체크 → 초반/중반/후반 메모 → 점수 → 저장(재고 차감)
class RecordScreen extends StatefulWidget {
  final String? cigarId;
  final String? cigarName;
  final String? vitola;
  final int? deductStockId;
  final SmokeLog? edit; // 수정 모드
  const RecordScreen({super.key, this.cigarId, this.cigarName, this.vitola, this.deductStockId, this.edit});

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  String? _cigarId;
  String? _cigarName;
  String? _vitola;
  int? _deductStockId;
  List<StockItem> _stockCandidates = [];
  bool _deduct = true;
  final _vitolaCtl = TextEditingController(); // 비톨라 직접 입력
  bool _vitolaOther = false;

  final Set<String> _tags = {};
  final _start = TextEditingController();
  final _mid = TextEditingController();
  final _end = TextEditingController();
  final _summary = TextEditingController();
  final _place = TextEditingController();
  final _pairing = TextEditingController();
  final List<String> _photos = [];
  List<String> _origPhotos = const [];
  double _score = 8;
  DateTime _date = DateTime.now();
  bool _showAllTags = false;
  // 재고 없이 바로 기록할 때(바·라운지에서 산 시가) 구매가 — 재고엔 안 넣고 기록 카드에만 표시
  final _price = TextEditingController();
  String _priceCur = L10n.isKo ? 'KRW' : 'USD';
  static const _currencies = ['KRW', 'USD', 'HKD', 'EUR', 'JPY'];

  @override
  void initState() {
    super.initState();
    _cigarId = widget.cigarId;
    _cigarName = widget.cigarName;
    _vitola = widget.vitola;
    _deductStockId = widget.deductStockId;
    final e = widget.edit;
    if (e != null) {
      _cigarId = e.cigarId;
      _cigarName = e.cigarName;
      _vitola = e.vitola;
      _tags.addAll(e.tags);
      _start.text = e.noteStart ?? '';
      _mid.text = e.noteMid ?? '';
      _end.text = e.noteEnd ?? '';
      _summary.text = e.summary ?? '';
      _place.text = e.place ?? '';
      _pairing.text = e.pairing ?? '';
      _photos.addAll(e.photos);
      _origPhotos = List.of(e.photos);
      _score = e.score;
      _date = DateTime.tryParse(e.date) ?? DateTime.now();
      _deduct = false;
      if (e.stockItemId == null && e.stockPrice != null) {
        _priceCur = e.stockCurrency ?? 'KRW';
        _price.text = _priceCur == 'KRW' ? '${e.stockPrice}' : (e.stockPrice! / 100).toStringAsFixed(2);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.edit != null) return;
      if (_cigarId == null) {
        await _choose();
      } else {
        await _loadStock();
      }
    });
  }

  @override
  void dispose() {
    for (final c in [_start, _mid, _end, _summary, _place, _pairing, _price, _vitolaCtl]) {
      c.dispose();
    }
    super.dispose();
  }

  /// 직접 입력한 구매가 → 저장 단위 (KRW 원, 그 외 센트). 비우면 null
  int? get _manualPrice {
    final v = double.tryParse(_price.text.replaceAll(',', ''));
    if (v == null || v <= 0) return null;
    return _priceCur == 'KRW' ? v.round() : (v * 100).round();
  }

  /// 구매가 입력란을 보여줄지: 재고에서 빼는 경우엔 재고 가격을 쓰니 숨김
  bool get _showManualPrice {
    if (widget.edit != null) return widget.edit!.stockItemId == null;
    return !(_deduct && _deductStockId != null);
  }

  Future<void> _choose() async {
    final r = await PickerScreen.open(context);
    if (r == null) {
      if (_cigarId == null && mounted) Navigator.pop(context);
      return;
    }
    setState(() {
      _cigarId = r.id;
      _cigarName = r.name;
      _vitola = r.vitola;
      _vitolaOther = false;
      _vitolaCtl.clear();
      _deductStockId = r.stockItemId;
      _tags.clear();
    });
    await _loadStock();
  }

  Future<void> _loadStock() async {
    final st = context.read<AppState>();
    final list = await st.db.stockOfCigar(_cigarId!);
    if (!mounted) return;
    setState(() {
      _stockCandidates = list;
      if (_deductStockId == null && list.isNotEmpty) _deductStockId = list.first.id;
      _deduct = _deductStockId != null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = context.read<AppState>();
    final repo = st.repo;
    final cigar = _cigarId == null ? null : repo.byId(_cigarId!);
    final suggested = cigar?.allTags ?? const <String>[];

    return Scaffold(
      appBar: AppBar(title: Text(widget.edit == null ? tr('기록 추가', 'New log') : tr('기록 수정', 'Edit log'))),
      body: _cigarId == null
          ? const SizedBox()
          : ListView(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom), // 하단 안전영역
              children: [
                // 시가
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      const CigarThumb(size: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_cigarName!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                          SubText([
                            if (_vitola != null && _vitola!.isNotEmpty) _vitola!,
                            if (cigar != null && cigar.cuban) tr('쿠바', 'Cuban'),
                            if (cigar != null && cigar.specs['strength'] != null) tr('강도 ${cigar.specs['strength']}', 'Strength ${cigar.specs['strength']}'),
                          ].join(' · ')),
                        ]),
                      ),
                      TextButton(onPressed: _choose, child: Text(tr('변경', 'Change'))),
                    ]),
                  ),
                ),
                const SizedBox(height: 8),
                // 비톨라 — DB 비톨라에서 고르거나 직접 입력 (재고에서 골랐으면 그 값이 기본)
                Builder(builder: (context) {
                  final vitolas = [for (final v in (cigar?.vitolas ?? const <String>[])) stripVitolaBrand(v, cigar!.name)];
                  final cur = (_vitola ?? '').trim();
                  final inList = cur.isNotEmpty && vitolas.any((v) => v.toLowerCase() == cur.toLowerCase());
                  final other = _vitolaOther || (cur.isNotEmpty && !inList);
                  if (vitolas.isEmpty) {
                    if (_vitolaCtl.text != cur) _vitolaCtl.text = cur;
                    return TextField(
                      controller: _vitolaCtl,
                      decoration: InputDecoration(labelText: tr('비톨라', 'Vitola'), hintText: tr('예: Robusto, No.4, 튜보', 'e.g. Robusto, No.4, Tubo')),
                      onChanged: (v) => _vitola = v.trim(),
                    );
                  }
                  return Column(children: [
                    DropdownButtonFormField<String>(
                      initialValue: other ? '__other' : (inList ? vitolas.firstWhere((v) => v.toLowerCase() == cur.toLowerCase()) : null),
                      decoration: InputDecoration(labelText: tr('비톨라', 'Vitola')),
                      hint: Text(tr('선택', 'Select')),
                      items: [
                        for (final v in vitolas) DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: '__other', child: Text(tr('직접 입력', 'Enter manually'))),
                      ],
                      onChanged: (v) => setState(() {
                        if (v == '__other') {
                          _vitolaOther = true;
                          _vitolaCtl.text = inList ? '' : cur;
                          _vitola = _vitolaCtl.text.trim();
                        } else {
                          _vitolaOther = false;
                          _vitola = v;
                        }
                      }),
                    ),
                    if (other) ...[
                      const SizedBox(height: 6),
                      TextField(
                        controller: _vitolaCtl,
                        decoration: InputDecoration(hintText: tr('예: Robusto, No.4, 튜보', 'e.g. Robusto, No.4, Tubo')),
                        onChanged: (v) => _vitola = v.trim(),
                      ),
                    ],
                  ]);
                }),
                const SizedBox(height: 14),
                // 날짜 · 장소 · 페어링
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: Text(ymd(_date)),
                      onPressed: () async {
                        final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime.now());
                        if (d != null) setState(() => _date = d);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: _place, decoration: InputDecoration(hintText: tr('장소', 'Place'), isDense: true))),
                ]),
                const SizedBox(height: 8),
                TextField(controller: _pairing, decoration: InputDecoration(hintText: tr('페어링 (커피, 위스키, 제로사이다…)', 'Pairing (coffee, whisky, soda…)'), isDense: true)),
                if (_showManualPrice) ...[
                  const SizedBox(height: 8),
                  // 바·라운지에서 산 시가 등 재고 없이 피운 경우의 구매가 (선택). 재고엔 반영 안 됨
                  Row(children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(hintText: tr('구매가 (선택, 1개비)', 'Price paid (optional, 1 stick)'), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _priceCur,
                        decoration: const InputDecoration(isDense: true),
                        items: [for (final c in _currencies) DropdownMenuItem(value: c, child: Text(c))],
                        onChanged: (v) => setState(() => _priceCur = v ?? 'KRW'),
                      ),
                    ),
                  ]),
                ],
                const SizedBox(height: 10),
                // 사진 (폰 안에만 저장)
                if (LogPhotos.supported) ...[
                  _PhotoRow(photos: _photos, onAdd: _addPhoto, onRemove: (n) => setState(() => _photos.remove(n)), onTap: _recrop),
                  const SizedBox(height: 14),
                ],

                // 노트 체크
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(tr('느낀 노트', 'Notes'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        const Spacer(),
                        SubText(tr('${_tags.length}개 체크', '${_tags.length} selected'), size: 11),
                      ]),
                      const SizedBox(height: 4),
                      if (suggested.isNotEmpty) ...[
                        SubText(cigar!.official.isNotEmpty ? tr('공식·리뷰 노트에서 고르기', 'Pick from official and review notes') : tr('리뷰 노트에서 고르기', 'Pick from review notes'), size: 11),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final t in suggested)
                            NoteChip(
                              label: repo.tagName(t),
                              selected: _tags.contains(t),
                              onTap: () => setState(() => _tags.contains(t) ? _tags.remove(t) : _tags.add(t)),
                            ),
                        ]),
                        const SizedBox(height: 12),
                      ] else
                        Padding(padding: const EdgeInsets.only(bottom: 8), child: SubText(tr('이 시가는 아직 노트 자료가 없어요. 아래 전체 노트에서 골라주세요.', 'No note data for this cigar yet. Pick from all notes below.'), size: 12)),
                      InkWell(
                        onTap: () => setState(() => _showAllTags = !_showAllTags),
                        child: Row(children: [
                          Text(_showAllTags ? tr('전체 노트 접기', 'Hide all notes') : tr('전체 노트에서 더 고르기', 'Pick more from all notes'), style: const TextStyle(fontSize: 12, color: C.accent)),
                          Icon(_showAllTags ? Icons.expand_less : Icons.expand_more, size: 16, color: C.accent),
                        ]),
                      ),
                      if (_showAllTags || suggested.isEmpty) ...[
                        const SizedBox(height: 8),
                        for (final g in repo.tagGroups) ...[
                          SubText(g.name, size: 11),
                          const SizedBox(height: 4),
                          Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final t in g.tags)
                              Tooltip(
                                message: t.hintText,
                                child: NoteChip(
                                  label: t.name,
                                  small: true,
                                  selected: _tags.contains(t.id),
                                  onTap: () => setState(() => _tags.contains(t.id) ? _tags.remove(t.id) : _tags.add(t.id)),
                                ),
                              ),
                          ]),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ]),
                  ),
                ),
                const SizedBox(height: 14),

                // 메모
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('흐름 메모', 'Progression memo'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      const SizedBox(height: 10),
                      _Memo(label: tr('초반', 'First third'), ctl: _start),
                      const SizedBox(height: 8),
                      _Memo(label: tr('중반', 'Second third'), ctl: _mid),
                      const SizedBox(height: 8),
                      _Memo(label: tr('후반', 'Final third'), ctl: _end),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),

                // 점수
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('총평', 'Summary'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _summary,
                        minLines: 1,
                        maxLines: 3,
                        decoration: InputDecoration(hintText: tr('한 줄로 — 예: 커피랑 잘 맞음, 또 살 듯', 'One line — e.g. great with coffee, would buy again')),
                      ),
                      const SizedBox(height: 14),
                      Row(children: [
                        Text(tr('점수', 'Score'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        const Spacer(),
                        Text(fmtScore(_score), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: C.accent)),
                      ]),
                      Slider(
                        value: _score,
                        min: 5,
                        max: 10,
                        divisions: 10,
                        activeColor: C.accent,
                        onChanged: (v) => setState(() => _score = (v * 2).round() / 2),
                      ),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        SubText(tr('5 별로', '5 Meh'), size: 11),
                        SubText(tr('7.5 무난', '7.5 Decent'), size: 11),
                        SubText(tr('8.5 또 사고 싶음', '8.5 Would buy again'), size: 11),
                        const SubText('10', size: 11),
                      ]),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),

                // 재고 차감 (수정 모드에선 안 보임)
                if (widget.edit == null && _stockCandidates.isNotEmpty)
                  Card(
                    child: Column(children: [
                      CheckboxListTile(
                        value: _deduct,
                        activeColor: C.accent,
                        title: Text(tr('휴미더 재고에서 1개 빼기', 'Take 1 from humidor stock'), style: const TextStyle(fontSize: 14)),
                        subtitle: _stockCandidates.length > 1 ? Text(tr('어느 줄에서 뺄지 아래에서 선택', 'Choose which row below')) : null,
                        onChanged: (v) => setState(() => _deduct = v ?? false),
                      ),
                      if (_deduct && _stockCandidates.length > 1)
                        RadioGroup<int>(
                          groupValue: _deductStockId,
                          onChanged: (v) => setState(() => _deductStockId = v),
                          child: Column(children: [
                            for (final s in _stockCandidates)
                              RadioListTile<int>(
                                dense: true,
                                value: s.id,
                                activeColor: C.accent,
                                title: Text('${st.humidors.where((h) => h.id == s.humidorId).map((h) => h.name).join()} · ${s.vitola ?? ''} · ${tr('재고 ${s.qty}', 'stock ${s.qty}')}', style: const TextStyle(fontSize: 13)),
                              ),
                          ]),
                        ),
                    ]),
                  ),
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _save,
                  child: Text(tr('저장', 'Save')),
                ),
              ],
            ),
    );
  }

  Future<void> _addPhoto() async {
    final gallery = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: Text(tr('사진 찍기', 'Take photo')), onTap: () => Navigator.pop(ctx, false)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(tr('갤러리에서 선택', 'Choose from gallery')), onTap: () => Navigator.pop(ctx, true)),
        ]),
      ),
    );
    if (gallery == null) return;
    try {
      final bytes = await LogPhotos.instance.pickBytes(gallery: gallery);
      if (bytes == null || !mounted) return;
      final cropped = await cropPhoto(context, bytes);
      if (cropped == null || !mounted) return;
      final name = await LogPhotos.instance.saveBytes(cropped);
      if (mounted) setState(() => _photos.add(name));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('사진을 가져오지 못했어요', 'Could not get the photo'))));
    }
  }

  /// 기존 사진 틀 다시 맞추기: 새 파일로 저장하고 목록에서 교체 (원래 파일은 저장 때 정리)
  Future<void> _recrop(String name) async {
    final bytes = await LogPhotos.instance.readBytes(name);
    if (bytes == null || !mounted) return;
    final cropped = await cropPhoto(context, bytes);
    if (cropped == null || !mounted) return;
    final newName = await LogPhotos.instance.saveBytes(cropped);
    if (!_origPhotos.contains(name)) await LogPhotos.instance.delete(name); // 이번에 추가한 사진이면 바로 정리
    if (mounted) {
      setState(() {
        final i = _photos.indexOf(name);
        if (i >= 0) _photos[i] = newName;
      });
    }
  }

  /// 저장 시: 편집 중 뺀 원래 사진 파일 삭제
  Future<void> _cleanupPhotos() async {
    await LogPhotos.instance.deleteAll(_origPhotos.where((n) => !_photos.contains(n)));
  }

  Future<void> _save() async {
    try {
      await _saveInner();
    } catch (e, st) {
      // 어디서 터졌는지 보이게 — 조용히 멈추지 않는다
      debugPrint('save failed: $e\n$st');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dctx) => AlertDialog(
          title: Text(tr('저장 중 오류', 'Save failed')),
          content: SingleChildScrollView(child: SelectableText('$e\n\n${st.toString().split('\n').take(8).join('\n')}', style: const TextStyle(fontSize: 12))),
          actions: [TextButton(onPressed: () => Navigator.pop(dctx), child: Text(tr('닫기', 'Close')))],
        ),
      );
    }
  }

  /// 저장 이후 부가 작업(공유 업로드·뱃지). 실패해도 기록 자체엔 영향 없게 각각 삼킨다.
  Future<List<AppBadge>> _afterSave(AppState st, int newId) async {
    try {
      final added = st.logs.where((l) => l.id == newId).firstOrNull;
      if (added != null) {
        // 아직 기존 기록을 한 번도 안 올렸으면 이번에 전부, 아니면 이 건만
        if (!await ShareStats.instance.backfilled) {
          await ShareStats.instance.backfill(st.logs);
        } else {
          ShareStats.instance.push(added);
        }
      }
    } catch (e) {
      debugPrint('share after save failed: $e');
    }
    Analytics.instance.logSaved(fromStock: _deduct && _deductStockId != null, edit: false);
    try {
      return await Badges.takeNew(st);
    } catch (e) {
      debugPrint('badges after save failed: $e');
      return const [];
    }
  }

  Future<void> _saveInner() async {
    await _cleanupPhotos();
    final st = context.read<AppState>();
    if (widget.edit != null) {
      await st.db.updateLog(widget.edit!.id, {
        'cigar_id': _cigarId,
        'cigar_name': _cigarName,
        'vitola': _vitola,
        'date': ymd(_date),
        'score': _score,
        'tags': _tags.join(','),
        'note_start': _start.text.trim().isEmpty ? null : _start.text.trim(),
        'note_mid': _mid.text.trim().isEmpty ? null : _mid.text.trim(),
        'note_end': _end.text.trim().isEmpty ? null : _end.text.trim(),
        'summary': _summary.text.trim().isEmpty ? null : _summary.text.trim(),
        'place': _place.text.trim().isEmpty ? null : _place.text.trim(),
        'pairing': _pairing.text.trim().isEmpty ? null : _pairing.text.trim(),
        'photos': _photos.isEmpty ? null : joinPhotos(_photos),
        // 재고 연결 없는 기록만 구매가 직접 수정 가능 (재고에서 뺀 기록은 재고 스냅샷 유지)
        if (widget.edit!.stockItemId == null) 'stock_price': _manualPrice,
        if (widget.edit!.stockItemId == null) 'stock_currency': _manualPrice == null ? null : _priceCur,
      });
      await st.reload();
      final updated = st.logs.where((l) => l.id == widget.edit!.id).firstOrNull;
      if (updated != null) ShareStats.instance.push(updated);
      Analytics.instance.logSaved(fromStock: false, edit: true);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('$_cigarName 기록 수정됨', '$_cigarName log updated'))));
      return;
    }
    await ShareStats.instance.noticeIfNeeded(context);
    if (!mounted) return;
    final newId = await st.db.addLog(
      cigarId: _cigarId!,
      cigarName: _cigarName!,
      vitola: _vitola,
      date: ymd(_date),
      score: _score,
      tags: _tags.toList(),
      noteStart: _start.text.trim().isEmpty ? null : _start.text.trim(),
      noteMid: _mid.text.trim().isEmpty ? null : _mid.text.trim(),
      noteEnd: _end.text.trim().isEmpty ? null : _end.text.trim(),
      summary: _summary.text.trim().isEmpty ? null : _summary.text.trim(),
      place: _place.text.trim().isEmpty ? null : _place.text.trim(),
      pairing: _pairing.text.trim().isEmpty ? null : _pairing.text.trim(),
      photos: List.of(_photos),
      deductStockId: _deduct ? _deductStockId : null,
      // 재고에서 안 뺄 때만 직접 입력한 구매가 사용 (addLog 가 재고 스냅샷을 우선함)
      stockPrice: _showManualPrice ? _manualPrice : null,
      stockCurrency: _showManualPrice && _manualPrice != null ? _priceCur : null,
    );
    // DB에 들어갔으면 그걸로 저장은 끝 — 화면 닫고 알림. 나머지(추천 재계산·업로드·뱃지)는 실패해도 기록은 남는다.
    if (!mounted) return;
    final sm = ScaffoldMessenger.of(context);
    final rootCtx = Navigator.of(context, rootNavigator: true).context;
    Navigator.pop(context);
    sm.showSnackBar(SnackBar(
        content: Text(tr(
      '$_cigarName ${fmtScore(_score)}점 기록${_deduct && _deductStockId != null ? ' · 재고 -1' : ''}',
      '$_cigarName logged at ${fmtScore(_score)}${_deduct && _deductStockId != null ? ' · stock -1' : ''}',
    ))));
    try {
      await st.reload();
    } catch (e, stk) {
      debugPrint('reload after save failed: $e\n$stk');
      sm.showSnackBar(SnackBar(content: Text(tr('기록은 저장됐지만 화면 갱신에 실패했어요: $e', 'Saved, but refresh failed: $e'))));
      return;
    }
    final newBadges = await _afterSave(st, newId);
    // 이 기록으로 새 뱃지를 땄으면 폭죽 — 루트 오버레이에 올리므로 화면을 닫아도 끝까지 보임
    if (rootCtx.mounted) celebrateBadges(rootCtx, newBadges);
  }
}

class _Memo extends StatelessWidget {
  final String label;
  final TextEditingController ctl;
  const _Memo({required this.label, required this.ctl});
  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: ctl,
      minLines: 2,
      maxLines: 5,
      decoration: InputDecoration(labelText: label, alignLabelWithHint: true),
    );
  }
}

/// 기록 폼의 사진 줄: 썸네일들 + 추가 버튼
class _PhotoRow extends StatelessWidget {
  final List<String> photos;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;
  final ValueChanged<String> onTap; // 썸네일 탭 → 틀 다시 맞추기
  const _PhotoRow({required this.photos, required this.onAdd, required this.onRemove, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 72,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (final n in photos)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Stack(children: [
              GestureDetector(
                onTap: () => onTap(n),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: FutureBuilder<File>(
                    key: ValueKey(n),
                    future: LogPhotos.instance.file(n),
                    builder: (_, snap) => snap.hasData
                        ? Image.file(snap.data!, width: 72, height: 72, fit: BoxFit.cover)
                        : Container(width: 72, height: 72, color: C.chip),
                  ),
                ),
              ),
              Positioned(
                top: 2,
                right: 2,
                child: GestureDetector(
                  onTap: () => onRemove(n),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ]),
          ),
        if (photos.length < 6)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onAdd,
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(border: Border.all(color: C.line), borderRadius: BorderRadius.circular(10)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.photo_camera_outlined, color: C.sub, size: 22),
                const SizedBox(height: 2),
                SubText(tr('사진', 'Photo'), size: 10),
              ]),
            ),
          ),
      ]),
    );
  }
}
