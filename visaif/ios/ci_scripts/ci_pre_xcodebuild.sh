#!/bin/sh
set -e

if [ -z "${CI_PRIMARY_REPOSITORY_PATH:-}" ]; then
  echo "CI_PRIMARY_REPOSITORY_PATH is not set" >&2
  exit 1
fi

cd "$CI_PRIMARY_REPOSITORY_PATH/visaif"

if [ ! -x "$HOME/flutter/bin/flutter" ]; then
  git clone https://github.com/flutter/flutter.git --depth 1 -b stable "$HOME/flutter"
fi
export PATH="$HOME/flutter/bin:$PATH"

flutter precache --ios
flutter pub get

cd ios
pod install

if [ ! -f Runner/GeneratedPluginRegistrant.m ]; then
  echo "GeneratedPluginRegistrant.m was not created by flutter pub get" >&2
  exit 1
fi

if [ ! -d Pods/file_selector_ios ]; then
  echo "file_selector_ios pod was not installed by pod install" >&2
  exit 1
fi
