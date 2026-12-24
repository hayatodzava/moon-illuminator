import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/moon_catalog.dart';

import 'support/fakes.dart';

void main() {
  test('setCustomGradient для double отправляет 2 цвета и 3 позиции, не трогая лишнее', () async {
    final api = FakeMoonApi(status: makeStatus());
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    expect(
      await controller.setCustomGradient(
        palette: kCustom2PaletteId,
        colors: const [0xFF2A1A, 0x22CC88],
        positions: const [10, 140, 220],
      ),
      isTrue,
    );
    final patch = api.statePatches.single;
    expect(patch.palette, 'custom2');
    expect(patch.color, 0xFF2A1A);
    expect(patch.color2, 0x22CC88);
    expect(patch.color3, isNull);
    expect(patch.positions, [10, 140, 220]);
    expect(patch.power, isNull);
    expect(patch.currentLimitMa, isNull);
    expect(controller.status!.palette, 'custom2');
    expect(controller.status!.customColor, 0xFF2A1A);
    expect(controller.status!.gradientColor2, 0x22CC88);
    expect(controller.status!.gradientPositions, [10, 140, 220]);
    expect(controller.status!.activePalette.title, 'Свой двойной градиент');
    expect(controller.actionError, isNull);
  });

  test('setCustomGradient для triple отправляет три цвета, позиции и сохраняет их в статусе', () async {
    final api = FakeMoonApi(status: makeStatus());
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    expect(
      await controller.setCustomGradient(
        palette: kCustom3PaletteId,
        colors: const [0x112233, 0x445566, 0x778899],
        positions: const [20, 100, 180],
      ),
      isTrue,
    );
    final patch = api.statePatches.single;
    expect(patch.palette, 'custom3');
    expect(patch.color, 0x112233);
    expect(patch.color2, 0x445566);
    expect(patch.color3, 0x778899);
    expect(patch.positions, [20, 100, 180]);
    final status = controller.status!;
    expect(status.palette, 'custom3');
    expect(status.gradientColor2, 0x445566);
    expect(status.gradientColor3, 0x778899);
    expect(status.gradientPositions, [20, 100, 180]);
    expect(status.activePalette.positions, [20, 100, 180]);
    expect(status.activePalette.colors, hasLength(3));
  });

  test(
    'некорректные цвета/позиции градиента отклоняются локально без запроса',
    () async {
      final api = FakeMoonApi();
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      Future<void> bad({
        required String palette,
        required List<int> colors,
        required List<int> positions,
      }) async {
        expect(
          await controller.setCustomGradient(
            palette: palette,
            colors: colors,
            positions: positions,
          ),
          isFalse,
        );
        expect(controller.actionError, isNotNull);
      }

      await bad(
        palette: 'amber',
        colors: const [1, 2],
        positions: const [0, 100, 200],
      );
      await bad(
        palette: 'custom2',
        colors: const [1],
        positions: const [0, 100, 200],
      );
      await bad(
        palette: 'custom2',
        colors: const [1, 2, 3],
        positions: const [0, 100, 200],
      );
      await bad(
        palette: 'custom3',
        colors: const [1, 2],
        positions: const [0, 100, 200],
      );
      await bad(
        palette: 'custom3',
        colors: const [-1, 2, 3],
        positions: const [0, 100, 200],
      );
      await bad(
        palette: 'custom3',
        colors: const [1, 0x1000000, 3],
        positions: const [0, 100, 200],
      );
      await bad(
        palette: 'custom3',
        colors: const [1, 2, 3],
        positions: const [0, 255],
      );
      await bad(
        palette: 'custom3',
        colors: const [1, 2, 3],
        positions: const [0, 256, 200],
      );
      await bad(
        palette: 'custom2',
        colors: const [1, 2],
        positions: const [64, 64, 192],
      );
      expect(controller.actionError, contains('совпадать'));
      await bad(
        palette: 'custom3',
        colors: const [1, 2, 3],
        positions: const [0, 150, 150],
      );
      expect(api.statePatches, isEmpty);
    },
  );
}
