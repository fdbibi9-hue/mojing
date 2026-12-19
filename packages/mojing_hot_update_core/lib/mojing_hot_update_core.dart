/// Mojing static-resource hot update: pure Dart flow & policy layer.
///
/// Only static resources (images, json, text, audio, config tables) are ever
/// downloaded. No Dart or native code is hot-updated.
library;

export 'src/version.dart';
export 'src/manifest.dart';
export 'src/update_state.dart';
export 'src/update_policy.dart';
export 'src/kv_store.dart';
export 'src/update_store.dart';
export 'src/update_logger.dart';
export 'src/update_paths.dart';
export 'src/downloader.dart';
export 'src/network_info.dart';
export 'src/update_reporter.dart';
export 'src/update_manager.dart';
export 'src/ffi/rust_core.dart';
