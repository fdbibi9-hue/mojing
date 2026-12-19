import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';

/// User facing Chinese texts for phases and errors.
abstract final class UpdateTexts {
  static String phase(UpdatePhase p) => switch (p) {
        UpdatePhase.idle => '空闲',
        UpdatePhase.checking => '正在检查资源更新…',
        UpdatePhase.available => '发现新资源',
        UpdatePhase.upToDate => '资源已是最新',
        UpdatePhase.downloading => '正在下载资源包',
        UpdatePhase.verifying => '正在校验资源包',
        UpdatePhase.patching => '正在合并差分补丁',
        UpdatePhase.extracting => '正在解压资源',
        UpdatePhase.switching => '正在切换生效',
        UpdatePhase.success => '资源更新完成',
        UpdatePhase.failed => '资源更新失败',
      };

  static String error(UpdateError? e) {
    if (e == null) return '';
    return switch (e.kind) {
      UpdateErrorKind.noNetwork => '网络不可用，请检查网络后重试',
      UpdateErrorKind.timeout => '网络超时，已保存下载进度，可稍后继续',
      UpdateErrorKind.httpStatus => '服务器暂时不可用，请稍后重试',
      UpdateErrorKind.manifestInvalid => '更新清单异常，已忽略本次更新',
      UpdateErrorKind.cellularNotAllowed => '当前为移动网络，需确认后才会下载',
      UpdateErrorKind.diskSpace => '存储空间不足，请清理后重试',
      UpdateErrorKind.hashMismatch => '资源包校验失败，已丢弃',
      UpdateErrorKind.zipCorrupt => '资源包已损坏，已丢弃',
      UpdateErrorKind.patchFailed => '差分合并失败',
      UpdateErrorKind.io => '读写本地文件失败',
      UpdateErrorKind.switchRolledBack => '切换失败，已自动恢复原资源',
      UpdateErrorKind.switchFailed => '切换失败，已恢复内置资源',
      UpdateErrorKind.incompatible => '该资源包与当前版本不兼容',
      UpdateErrorKind.locked => '已有更新任务在进行中',
      UpdateErrorKind.cancelled => '已暂停，下次可继续下载',
      UpdateErrorKind.unknown => '更新失败，请稍后重试',
    };
  }

  static String history(String result) => switch (result) {
        'success' => '更新成功',
        'failed' => '更新失败',
        'rollback' => '已回滚',
        'reset' => '恢复内置',
        _ => result,
      };
}
