/// 构建口味开关。
///
/// - 64 位全特效版：默认值 false，保留液态玻璃与沉浸光感全部特效。
/// - 32 位无特效版：构建时传 `--dart-define=MJ_NO_EFFECTS=true`，
///   在编译期关闭液态玻璃、沉浸光场、模糊、阴影与动效，功能逻辑保持不变。
library;

const bool kNoEffectsBuild = bool.fromEnvironment('MJ_NO_EFFECTS');
