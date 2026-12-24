/// Версия приложения должна совпадать с `version:` в pubspec.yaml.
/// Это проверяется тестом `app_info_test.dart`.
const String kAppVersion = '0.2.0';
const int kAppBuild = 2;

const String kRepoOwner = 'hayatodzava';
const String kRepoName = 'moon-illuminator';
const String kRepoUrl = 'https://github.com/$kRepoOwner/$kRepoName';
const String kReleasesApiUrl =
    'https://api.github.com/repos/$kRepoOwner/$kRepoName/releases/latest';
const String kReleasesPageUrl = '$kRepoUrl/releases/latest';

/// Сравнивает версии вида `0.2.0` / `v0.10.1` по числовым компонентам.
/// Возвращает отрицательное, ноль или положительное число.
int compareVersions(String a, String b) {
  List<int> parse(String value) {
    final cleaned = value.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final core = cleaned.split(RegExp(r'[-+]')).first;
    final parts = core.split('.');
    return List<int>.generate(3, (index) {
      if (index >= parts.length) return 0;
      return int.tryParse(parts[index]) ?? 0;
    });
  }

  final left = parse(a);
  final right = parse(b);
  for (var i = 0; i < 3; i++) {
    final diff = left[i].compareTo(right[i]);
    if (diff != 0) return diff;
  }
  return 0;
}

bool isVersionNewer(String candidate, String current) =>
    compareVersions(candidate, current) > 0;
