#!/bin/sh
set -e

# Xcode Cloud post-clone script
# Installs Flutter and runs dependency resolution before the build phase.

# Navigate to the Flutter project root.
# CI_PRIMARY_REPOSITORY_PATH points to the repo root; visaif/ is the Flutter project.
cd "$CI_PRIMARY_REPOSITORY_PATH/visaif"

# Install Flutter SDK
git clone https://github.com/flutter/flutter.git --depth 1 -b stable "$HOME/flutter"
export PATH="$HOME/flutter/bin:$PATH"

# Pre-cache iOS artifacts and resolve dependencies
flutter precache --ios
flutter pub get

# Install CocoaPods dependencies
cd ios
pod install
