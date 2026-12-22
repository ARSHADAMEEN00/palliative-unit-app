import 'package:web/web.dart' as web;

class BillingWindow {
  // Reserve a tab while the click still has browser user activation.
  final _tab = web.window.open('about:blank', '_blank');

  BillingWindow() {
    final tab = _tab;
    if (tab == null) return;
    tab.opener = null;
    tab.document.title = 'Plan and billing';
    final body = tab.document.body!;
    body.style.cssText = 'display:grid;place-items:center;min-height:100vh;'
        'margin:0;background:#f7f9fc;color:#174399;font:500 18px system-ui';
    body.textContent = 'Loading your plan and billing…';
  }

  Future<bool> open(Uri uri) async {
    final tab = _tab;
    if (tab == null) {
      // A popup blocker may refuse the new tab.
      web.window.location.assign(uri.toString());
      return true;
    }
    if (tab.closed || tab.location.href != 'about:blank') return false;
    tab.location.replace(uri.toString());
    return true;
  }

  void cancel() {
    final tab = _tab;
    if (tab != null && !tab.closed && tab.location.href == 'about:blank') {
      tab.close();
    }
  }
}
