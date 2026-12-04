export 'update_manifest.dart';

/// The app's version, "major.minor.patch": `version` in pubspec.yaml, which
/// the build passes (scripts/build-*.ps1: --dart-define=APP_VERSION=1.1.0).
/// "0.0.0" is a development build.
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '0.0.0');

/// The GitHub repository, "owner/name", for the source link. The in-app
/// updater's is engine/app_update.dart's updateRepo.
const githubRepo = 'arshia8058/ArshiaVPN';
