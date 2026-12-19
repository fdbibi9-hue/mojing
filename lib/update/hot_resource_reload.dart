/// 重新载入热更资源包里的本地内容（模板、题库、词条、流派、样式令牌）。
///
/// 开场检查完成、或用户在「我的 / 资源版本」里手动检查并应用新资源后调用，
/// 让内存里的覆盖表与磁盘上的生效版本保持一致；资源回退到内置时也会清空旧覆盖。
library;

import '../data/local_templates.dart' show loadHotLocalTemplates;
import '../data/mbti_bank.dart' show loadHotMbtiBank;
import '../data/method_notes.dart' show loadHotMethodNotes;
import '../data/schools.dart' show loadHotSchools;
import '../design/hot_tokens.dart' show MjHotTokens;

Future<void> reloadHotResources() async {
  await loadHotLocalTemplates();
  await loadHotMbtiBank();
  await loadHotMethodNotes();
  await loadHotSchools();
  await MjHotTokens.load();
}
