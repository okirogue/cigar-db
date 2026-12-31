import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../data/photos.dart';
import '../models/local.dart';
import 'picker_screen.dart';
import 'stock_photo.dart';

/// 시가 입고: 시가 선택 → 비톨라 → 수량 → 구매가(선택) → 입고일 → 휴미더
class AddStockScreen extends StatefulWidget {
  final int initialHumidorId;
  final PickResult? preset; // 상세 화면에서 "휴미더에 추가"로 들어올 때
  final StockItem? edit; // 기존 재고 줄 수정 모드
  const AddStockScreen({super.key, required this.initialHumidorId, this.preset, this.edit});

  @override
  State<AddStockScreen> createState() => _AddStockScreenState();
}

const _currencies = ['USD', 'KRW', 'IDR', 'HKD', 'JPY', 'EUR'];

class _AddStockScreenState extends State<AddStockScreen> {
  PickResult? _pick;
  String? _vitola;
  final _vitolaCtl = TextEditingController();
  int _qty = 1;
  final _priceCtl = TextEditingController();
  final _rateCtl = TextEditingController(text: '1400');
  String _cur = 'USD';
  late DateTime _date = DateTime.now();
  late int _humidorId = widget.initialHumidorId;
  String? _photo; // 재고 사진 (기기 로컬)
  String? _origPhoto; // 수정 모드: 원래 사진 (저장 전엔 지우지 않음)
  bool _saved = false;

  bool get _isEdit => widget.edit != null;

  @override
  void initState() {
    super.initState();
    _pick = widget.preset;
    final e = widget.edit;
    if (e != null) _prefill(e);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pick == null) _choose();
    });
  }

  /// 수정 모드: 기존 줄 값을 폼에 채운다
  void _prefill(StockItem e) {
    final st = context.read<AppState>();
    final cigar = e.cigarId.startsWith('custom:') ? null : st.repo.byId(e.cigarId);
    _pick = cigar != null ? PickResult(cigar: cigar) : PickResult(customName: e.cigarName);
    // 비톨라: DB 목록의 항목과 맞으면 드롭다운 선택, 아니면 직접 입력 칸에
    final vs = cigar?.vitolas ?? const <String>[];
    final want = (e.vitola ?? '').trim();
    String? matched;
    if (want.isNotEmpty) {
      for (final v in vs) {
        if (stripVitolaBrand(v, cigar!.name).toLowerCase() == want.toLowerCase()) {
          matched = v;
          break;
        }
      }
    }
    if (matched != null) {
      _vitola = matched;
    } else if (want.isNotEmpty) {
      _vitola = vs.isEmpty ? null : '__other';
      _vitolaCtl.text = want;
    }
    _qty = e.qty < 1 ? 1 : e.qty;
    // 가격: 저장된 개비당 가격 × 수량 = 총액. KRW 는 원, 그 외는 센트 단위라 100 으로 나눈다
    final pps = e.pricePerStick;
    if (pps != null && pps > 0) {
      final total = e.currency == 'KRW' ? (pps * _qty).toDouble() : pps * _qty / 100;
      _priceCtl.text = e.currency == 'KRW' ? total.round().toString() : total.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
    }
    _cur = e.currency;
    _date = DateTime.tryParse(e.addedDate) ?? DateTime.now();
    _humidorId = e.humidorId;
    _photo = e.photo;
    _origPhoto = e.photo;
  }

  @override
  void dispose() {
    // 수정 모드에서 저장 안 하고 나가면, 이 화면에서 새로 고른 사진 파일만 정리 (원래 사진은 유지)
    if (_isEdit && !_saved && _photo != null && _photo != _origPhoto && LogPhotos.supported) {
      LogPhotos.instance.delete(_photo!);
    }
    _vitolaCtl.dispose();
    _priceCtl.dispose();
    _rateCtl.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final r = await PickerScreen.open(context, showStock: false);
    if (r != null) {
      setState(() {
        _pick = r;
        _vitola = null;
        _vitolaCtl.clear();
      });
    } else if (_pick == null && mounted) {
      Navigator.pop(context);
    }
  }

  /// 저장 통화: KO 는 환율 적용해 KRW, EN 은 USD 그대로. 수정 모드는 원래 줄의 통화를 유지
  String get _saveCurrency => _isEdit ? widget.edit!.currency : (L10n.isKo ? 'KRW' : 'USD');

  /// 수정 모드에서 가격을 원래 통화 그대로 입력받는지 (환율 칸 없음)
  bool get _fixedCurrency => _isEdit;

  /// 개비당 가격 (구매가 비우면 null). KRW 는 원, USD 는 센트 단위
  int? get _pricePerStick {
    final total = double.tryParse(_priceCtl.text.replaceAll(',', ''));
    if (total == null || total <= 0 || _qty <= 0) return null;
    if (_fixedCurrency) return _saveCurrency == 'KRW' ? (total / _qty).round() : (total * 100 / _qty).round();
    if (!L10n.isKo) return (total * 100 / _qty).round();
    final rate = _cur == 'KRW' ? 1.0 : (double.tryParse(_rateCtl.text.replaceAll(',', '')) ?? 0);
    if (rate <= 0) return null;
    return (total * rate / _qty).round();
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final cigar = _pick?.cigar;
    final vitolas = cigar?.vitolas ?? const <String>[];
    final pps = _pricePerStick;

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? tr('재고 수정', 'Edit stock') : tr('시가 입고', 'Add to humidor'))),
      body: _pick == null
          ? const SizedBox()
          : ListView(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom), // 하단 안전영역
              children: [
                // 선택된 시가
                Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _choose,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        const CigarThumb(size: 48),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            SubText(tr('선택됨', 'Selected')),
                            Text(_pick!.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                            SubText(cigar == null
                                ? tr('직접 입력', 'Entered manually')
                                : [if (cigar.cuban) tr('쿠바', 'Cuban'), cigar.hasNotes ? tr('노트 有', 'Has notes') : tr('노트 없음', 'No notes')].join(' · ')),
                          ]),
                        ),
                        Text(tr('변경', 'Change'), style: const TextStyle(fontSize: 13, color: C.accent)),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      // 비톨라
                      SubText(tr('비톨라', 'Vitola')),
                      const SizedBox(height: 4),
                      if (vitolas.isNotEmpty)
                        DropdownButtonFormField<String>(
                          initialValue: _vitola,
                          hint: Text(tr('선택', 'Select')),
                          items: [
                            for (final v in vitolas) DropdownMenuItem(value: v, child: Text(stripVitolaBrand(v, cigar!.name))),
                            DropdownMenuItem(value: '__other', child: Text(tr('직접 입력', 'Enter manually'))),
                          ],
                          onChanged: (v) => setState(() => _vitola = v),
                        ),
                      if (vitolas.isEmpty || _vitola == '__other') ...[
                        const SizedBox(height: 6),
                        TextField(controller: _vitolaCtl, decoration: InputDecoration(hintText: tr('예: Robusto, No.4, 튜보', 'e.g. Robusto, No.4, Tubo'))),
                      ],
                      const SizedBox(height: 12),
                      // 수량
                      SubText(tr('수량', 'Qty')),
                      const SizedBox(height: 4),
                      Row(children: [
                        _Sq(icon: Icons.remove, onTap: () => setState(() => _qty = (_qty - 1).clamp(1, 999))),
                        Expanded(
                          child: Text('$_qty', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        ),
                        _Sq(icon: Icons.add, onTap: () => setState(() => _qty = (_qty + 1).clamp(1, 999))),
                        const SizedBox(width: 8),
                        for (final n in [5, 10, 20, 25]) ...[
                          PillChip(label: '$n', selected: _qty == n, onTap: () => setState(() => _qty = n)),
                          const SizedBox(width: 6),
                        ],
                      ]),
                      const SizedBox(height: 12),
                      // 가격
                      SubText(tr('구매가 (선택, 총액)', 'Price paid (optional, total)')),
                      const SizedBox(height: 4),
                      Row(children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _priceCtl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              hintText: tr('비우면 공란', 'Leave blank to skip'),
                              prefixText: _fixedCurrency ? (_saveCurrency == 'KRW' ? null : '$_saveCurrency ') : (L10n.isKo ? null : r'$ '),
                              suffixText: _fixedCurrency && _saveCurrency == 'KRW' ? tr('원', 'KRW') : null,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        if (L10n.isKo && !_fixedCurrency) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _cur,
                              items: [for (final c in _currencies) DropdownMenuItem(value: c, child: Text(c))],
                              onChanged: (v) => setState(() => _cur = v ?? 'USD'),
                            ),
                          ),
                        ],
                      ]),
                      if (L10n.isKo && !_fixedCurrency && _cur != 'KRW') ...[
                        const SizedBox(height: 8),
                        Row(children: [
                          SubText(tr('환율 1 $_cur =', 'Rate 1 $_cur =')),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 110,
                            child: TextField(
                              controller: _rateCtl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(isDense: true, suffixText: tr('원', 'KRW')),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ]),
                      ],
                      const SizedBox(height: 8),
                      if (pps != null)
                        RichText(
                          text: TextSpan(style: const TextStyle(fontSize: 12, color: C.sub), children: [
                            TextSpan(text: tr('개비당 약 ', 'About ')),
                            TextSpan(text: fmtPrice(pps, _saveCurrency), style: const TextStyle(color: C.text, fontWeight: FontWeight.w700)),
                            if (!L10n.isKo) const TextSpan(text: ' per stick'),
                          ]),
                        )
                      else
                        SubText(tr('구매가를 안 쓰면 카드에 가격이 표시되지 않아요', 'Without a price, the card shows no price')),
                      const SizedBox(height: 12),
                      // 입고일
                      SubText(tr('입고일', 'Date added')),
                      const SizedBox(height: 4),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today_outlined, size: 16),
                        label: Align(alignment: Alignment.centerLeft, child: Text(ymd(_date))),
                        onPressed: () async {
                          final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime.now());
                          if (d != null) setState(() => _date = d);
                        },
                      ),
                      if (LogPhotos.supported) ...[
                        const SizedBox(height: 12),
                        // 사진 (안드로이드만, 기기에만 저장)
                        SubText(tr('사진 (선택)', 'Photo (optional)')),
                        const SizedBox(height: 4),
                        Row(children: [
                          StockThumb(photo: _photo, size: 56, onTap: _photo == null ? null : () => showStockPhoto(context, _photo!)),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            icon: Icon(_photo == null ? Icons.add_a_photo_outlined : Icons.cached, size: 16),
                            label: Text(_photo == null ? tr('사진 넣기', 'Add photo') : tr('바꾸기', 'Change')),
                            onPressed: () async {
                              final n = await pickStockPhoto(context);
                              if (n == null || !mounted) return;
                              final old = _photo;
                              setState(() => _photo = n);
                              // 수정 모드의 원래 사진은 저장 시점에 정리 (취소하면 그대로 남아야 함)
                              if (old != null && old != _origPhoto) await LogPhotos.instance.delete(old);
                            },
                          ),
                          if (_photo != null)
                            IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () async {
                                final old = _photo!;
                                setState(() => _photo = null);
                                if (old != _origPhoto) await LogPhotos.instance.delete(old);
                              },
                            ),
                        ]),
                        SubText(tr('사진은 이 기기에만 저장돼요 (동기화·백업 안 됨)', 'Photos stay on this device only (not synced or backed up)')),
                      ],
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
                SubText(tr('넣을 휴미더', 'Humidor')),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final h in st.humidors)
                    ChoiceChip(
                      label: Text(h.name),
                      selected: _humidorId == h.id,
                      selectedColor: C.accent,
                      labelStyle: TextStyle(color: _humidorId == h.id ? Colors.white : C.text),
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: C.line),
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _humidorId = h.id),
                    ),
                  if (st.canAddHumidor)
                    ActionChip(
                      label: const Icon(Icons.add, size: 18, color: C.accent),
                      backgroundColor: Colors.transparent,
                      side: const BorderSide(color: Color(0xFFB8A999)),
                      onPressed: () async {
                        final c = TextEditingController();
                        final name = await showDialog<String>(
                          context: context,
                          builder: (dctx) => AlertDialog(
                            title: Text(tr('휴미더 이름', 'Humidor name')),
                            content: TextField(controller: c, autofocus: true),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(dctx), child: Text(tr('취소', 'Cancel'))),
                              TextButton(onPressed: () => Navigator.pop(dctx, c.text.trim()), child: Text(tr('확인', 'OK'))),
                            ],
                          ),
                        );
                        if (name != null && name.isNotEmpty) {
                          final id = await st.db.addHumidor(name);
                          await st.reload();
                          setState(() => _humidorId = id);
                        }
                      },
                    ),
                ]),
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _save,
                  child: Text(_isEdit ? tr('저장', 'Save') : tr('입고 ($_qty개비)', 'Add ($_qty)')),
                ),
              ],
            ),
    );
  }

  Future<void> _save() async {
    final st = context.read<AppState>();
    final v = (_vitola == null || _vitola == '__other') ? _vitolaCtl.text.trim() : stripVitolaBrand(_vitola!, _pick!.cigar?.name ?? '');
    final e = widget.edit;
    if (e != null) {
      // 시가를 안 바꿨으면 원래 id·이름 유지 (custom: id 재생성으로 달라지는 일 방지)
      final sameCigar = _pick!.id == e.cigarId || (_pick!.cigar == null && _pick!.name == e.cigarName);
      await st.db.updateStock(
        e.id,
        humidorId: _humidorId,
        cigarId: sameCigar ? e.cigarId : _pick!.id,
        cigarName: sameCigar ? e.cigarName : _pick!.name,
        vitola: v.isEmpty ? null : v,
        qty: _qty,
        pricePerStick: _pricePerStick,
        currency: _saveCurrency,
        addedDate: ymd(_date),
        photo: _photo,
      );
      _saved = true;
      // 사진을 바꿨거나 지웠으면, 더 이상 아무 줄도 안 쓰는 옛 파일만 삭제
      if (_origPhoto != null && _origPhoto != _photo && LogPhotos.supported && await st.db.stockPhotoRefs(_origPhoto!) == 0) {
        await LogPhotos.instance.delete(_origPhoto!);
      }
      await st.reload();
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('재고 수정됨', 'Stock updated'))));
      return;
    }
    await st.db.addStock(
      humidorId: _humidorId,
      cigarId: _pick!.id,
      cigarName: _pick!.name,
      vitola: v.isEmpty ? null : v,
      qty: _qty,
      pricePerStick: _pricePerStick,
      currency: _saveCurrency,
      addedDate: ymd(_date),
      photo: _photo,
    );
    // 위시리스트에 있던 시가면 입고했으니 뺀다
    if (st.inWishlist(_pick!.id)) await st.db.deleteWishByCigar(_pick!.id);
    await st.reload();
    if (!mounted) return;
    Navigator.pop(context, true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('${_pick!.name} $_qty개비 입고', 'Added $_qty × ${_pick!.name}'))));
  }
}

/// DB 비톨라는 "romeo no.1 ..." 처럼 라인 이름이 앞에 붙어 있어 떼어낸다.
String stripVitolaBrand(String vitola, String lineName) {
  final v = vitola.trim();
  final l = lineName.trim().toLowerCase();
  if (l.isNotEmpty && v.toLowerCase().startsWith(l)) {
    final rest = v.substring(l.length).trim();
    if (rest.isNotEmpty) return capWords(rest);
  }
  return capWords(v);
}

String capWords(String s) => s.split(' ').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');

class _Sq extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _Sq({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: C.line)),
          child: Icon(icon, size: 18),
        ),
      );
}
