# Contract: Golden Tests and Accessibility Harness

Covers FR-040 to FR-045, FR-026, User Story 5, and SC-009 and SC-016. The rationale is in [research R10](../research.md#r10-golden-tests-and-the-5-comparator).

## Comparator

`test/support/ds_golden_comparator.dart` is test-only and never exported.

```dart
/// Comparator that accepts golden images differing by at most [threshold] of their pixels.
final class DsGoldenComparator extends LocalFileComparator {
  DsGoldenComparator(super.testFile);

  /// The single place the tolerance is set: 5% of the pixels.
  static const double threshold = 0.05;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(imageBytes, await getGoldenBytes(golden));
    if (result.passed || result.diffPercent <= threshold) {
      // print measured difference when > 0, e.g. "ds_button/primary__white_label__light.png: 1.84% (tolerated)"
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);   // writes failures/*.png
    result.dispose();
    throw FlutterError('$error\nMeasured ${(result.diffPercent * 100).toStringAsFixed(2)}% > 5.00% allowed. …');
  }

  // A missing golden fails with a message naming `flutter test --update-goldens --tags golden`.
  @override
  Future<List<int>> getGoldenBytes(Uri golden) async { … }
}
```

`test/flutter_test_config.dart` sets everything up once per test file:

```dart
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  goldenFileComparator = DsGoldenComparator(
      (goldenFileComparator as LocalFileComparator).basedir.resolve('placeholder_test.dart'));
  await DsTestFonts.load();   // Roboto (as 'Roboto' and 'Forest Sans') and MaterialIcons from test/fonts/
  await testMain();
}
```

## Golden matrix

| Dimension | Values |
|-----------|--------|
| Component | every entry of `DsComponentCatalog.all` |
| State | every state that the accessibility harness lists for the component (enabled, disabled, loading, error, each tone, …) |
| Brand | `white_label` and `forest`, read from `widgetbook/brands/` |
| Mode | `light`, `dark` |

- **Path**: `test/components/goldens/<component>/<state>__<brand>__<mode>.png`, for example `ds_button/loading__forest__dark.png`. The state is the harness key in file-name form (`showing an error` → `showing_an_error`).
- **Cases**: `test/support/ds_component_cases.dart` holds each component's states and its golden surface size. The component's accessibility test and its golden test both read that list.
- **Rendering**:
  - Each image holds one component in one state. It is cropped to a `RepaintBoundary` around the component, with `context.dsSpacing.md` padding, on the mode's `background` (FR-043).
  - The surface size is fixed per component, and `devicePixelRatio` is 2.0 (FR-044). The image is captured with `RenderRepaintBoundary.toImage(pixelRatio: 2.0)`, because `matchesGoldenFile(finder)` captures at a pixel ratio of 1.0.
  - Animations are settled before capture. Indeterminate progress indicators are captured at a fixed tick with `tester.pump(Duration(milliseconds: 500))`.
  - A brand that names only generic families, such as the white label, means "the platform font". The test engine draws family-less text as blocks, whatever fonts are loaded, so the matrix gives such styles the `Roboto` family: the platform font of the Android target that widget tests emulate.
- **Tags**: golden tests carry the tag `golden`, listed under "Test tags" in the package README (there is no `dart_test.yaml`).

### Primary-color list

These images must fail when the Forest brand's primary-action color changes (SC-009). The color is `color.brand.600` in light mode and `color.brand.300` in dark mode.

| Component | States |
|-----------|--------|
| `DsButton` | `primary`, `loading` |
| `DsLoadingIndicator` | `spinning at the large icon size` |

The default-size loading indicator is not on the list. Its ring fills under 5% of its image (a changed Forest color measures 4.94%), so the tolerance hides the change. Its color is covered by the behavior test.

## Commands

| Purpose | Command |
|---------|---------|
| Run everything (goldens included) | `flutter test` |
| Run only goldens | `flutter test --tags golden` |
| Regenerate after an intentional change (FR-045) | `flutter test --update-goldens --tags golden` |
| Check goldens on Linux | `docker run --rm -v "$PWD":/w -w /w ghcr.io/cirruslabs/flutter:3.47.9 flutter test --tags golden` |

`failures/` folders are git-ignored (`**/failures/` in `.gitignore`).

## Accessibility harness

`test/support/ds_a11y_harness.dart` extends the 0.1.0 harness:

- **Coverage**: it runs every case for each brand × mode, where the brands are white label and forest (FR-026, SC-016).
- **Checks**:
  - `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, and `textContrastGuideline`;
  - no overflow at `TextScaler.linear(2)` on a 320-wide surface.
- **Golden cases**: the same case list feeds the golden matrix, so every accessibility-checked state also has a golden image.

## Required tests (in Gherkin, per the house rules)

```text
// Feature: Golden comparison tolerates cross-platform rendering
Given two images differing in 3% of pixels   When compared, Then the comparison passes and reports 3.00%
Given two images differing in 6% of pixels   When compared, Then it fails, names the image, reports 6.00%, and writes failures/
Given a golden that does not exist           When compared, Then it fails and the message names --update-goldens
// Feature: A real visual change is caught
Given the forest brand with brand.600 and brand.300 changed  When each golden on the primary-color list runs, Then it fails (SC-009)
```
