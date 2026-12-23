/// 뒤로가기를 화면이 먼저 받아 쓰게 하는 곳.
///
/// 탭 번호마다 처리기를 하나 둔다. 처리기가 true를 주면(예: 아래 창을 닫았으면)
/// 앱은 꺼지지 않는다.
class BackGuard {
  BackGuard._();

  static final Map<int, bool Function()> _handlers = {};

  static void register(int tab, bool Function() handler) => _handlers[tab] = handler;

  static void unregister(int tab, bool Function() handler) {
    if (identical(_handlers[tab], handler)) _handlers.remove(tab);
  }

  /// [tab] 화면이 뒤로가기를 썼으면 true.
  static bool handle(int tab) => _handlers[tab]?.call() ?? false;
}
