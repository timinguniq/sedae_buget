import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:sedae_budget/entity/entity.dart';

part 'app_initial_info.freezed.dart';

@freezed
abstract class AppInitialInfo with _$AppInitialInfo {
  /// 부분마다 따로 읽는다. 못 읽은 부분은 null(모름)이고, 나머지는 그대로 판정에 쓴다.
  const factory AppInitialInfo({
    AppVersion? android,
    AppVersion? ios,
    AppServiceStatus? serviceStatus,
  }) = _AppInitialInfo;
}
