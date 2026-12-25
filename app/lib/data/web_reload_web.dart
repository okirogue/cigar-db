import 'dart:js_interop';

@JS('eval')
external JSAny? _eval(JSString code);

/// 서비스워커 등록 해제 + Cache Storage 비우기 + 새로고침.
/// Flutter 의 offline-first 서비스워커는 새 빌드가 있어도 이전 캐시를 먼저 주므로 직접 비운다.
void hardReload() {
  _eval('''
(async function () {
  try {
    if (navigator.serviceWorker) {
      var regs = await navigator.serviceWorker.getRegistrations();
      await Promise.all(regs.map(function (r) { return r.unregister(); }));
    }
    if (window.caches) {
      var keys = await caches.keys();
      await Promise.all(keys.map(function (k) { return caches.delete(k); }));
    }
  } catch (e) {}
  location.reload();
})();
'''.toJS);
}
