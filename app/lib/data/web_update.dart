import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'web_reload_stub.dart' if (dart.library.html) 'web_reload_web.dart';

/// 웹판 새 버전 감지. 같은 origin 의 version.json(빌드 시 생성) 을 캐시 없이 읽어
/// 실행 중인 빌드 번호와 비교한다. 새 빌드가 있으면 [latest] 에 번호가 들어간다.
class WebUpdate {
  WebUpdate._();
  static final instance = WebUpdate._();

  final ValueNotifier<int?> latest = ValueNotifier(null);
  Timer? _timer;
  int _mine = 0;

  Future<void> start() async {
    if (!kIsWeb) return;
    _mine = int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;
    // 첫 확인은 조금 늦게 (초기 로딩과 겹치지 않게), 이후 15분마다
    Timer(const Duration(seconds: 20), check);
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => check());
  }

  Future<void> check() async {
    if (!kIsWeb || _mine == 0) return;
    try {
      final uri = Uri.base.resolve('version.json').replace(queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'});
      final r = await http.get(uri, headers: {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'}).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return;
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final b = int.tryParse('${j['build_number'] ?? ''}') ?? 0;
      if (b > _mine) latest.value = b;
    } catch (_) {}
  }

  /// 서비스워커·캐시를 비우고 새로고침 → 새 빌드로 뜬다
  void reload() => hardReload();

  void dispose() => _timer?.cancel();
}
