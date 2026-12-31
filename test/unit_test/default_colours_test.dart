import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/features/onboarding/domain/entity/user_data_mask_entity.dart';

void main() {
  test('a new user gets the app colours, and keeps them after a restart', () {
    final setup = UserDataMaskEntity();
    expect(setup.useMaterialYou, isFalse);
    expect(setup.accentColor, isNull);
    // What an untouched config means has to agree with what setup saves.
    final stored = ConfigEntity.fromConfigDBO(ConfigDBO.empty());
    expect(stored.useMaterialYou, setup.useMaterialYou);
  });

  test('a saved choice of wallpaper colours is kept', () {
    final dbo = ConfigDBO.empty()..useMaterialYou = true;
    expect(ConfigEntity.fromConfigDBO(dbo).useMaterialYou, isTrue);
  });
}
