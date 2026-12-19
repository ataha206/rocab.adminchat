#!/bin/sh
# Xcode Cloud: runs after the repo is cloned, before xcodebuild.
# Installs Flutter and CocoaPods, generates Flutter config and installs pods.
set -e

FLUTTER_VERSION="${FLUTTER_VERSION:-3.47.4}"
REPO="$CI_PRIMARY_REPOSITORY_PATH"

# Flutter SDK (pinned to the version used locally)
git clone https://github.com/flutter/flutter.git --depth 1 -b "$FLUTTER_VERSION" "$HOME/flutter"
export PATH="$PATH:$HOME/flutter/bin"
flutter --disable-analytics
flutter precache --ios

# CocoaPods (needed before `flutter build`, which runs pod install itself)
HOMEBREW_NO_AUTO_UPDATE=1 brew install cocoapods

cd "$REPO"
flutter pub get

# Optional build-time values from the workflow's environment variables:
#   API_BASE_URL  -> --dart-define=API_BASE_URL=...
#   DART_DEFINES  -> space-separated KEY=VALUE pairs, e.g. "DEBUG=false ROUTING_URL=http://..."
DEFINES=""
[ -n "$API_BASE_URL" ] && DEFINES="--dart-define=API_BASE_URL=$API_BASE_URL"
for kv in $DART_DEFINES; do DEFINES="$DEFINES --dart-define=$kv"; done

# Writes ios/Flutter/Generated.xcconfig (release mode, build number from Xcode Cloud)
flutter build ios --config-only --release --no-codesign --build-number="$CI_BUILD_NUMBER" $DEFINES

# Podfile.lock is not tracked: plugin versions come from pubspec.lock, and the
# lock would otherwise pin pods that no longer match after a plugin upgrade.
# A stale or flaky spec fetch fails the whole build, so retry once.
cd ios
if ! pod install; then
  echo "pod install failed - retrying with --repo-update"
  pod repo update || true
  pod install --repo-update --verbose
fi

exit 0
