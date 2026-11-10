#!/bin/sh
set -e

# Xcode Cloud post-clone script
# Install Flutter here; Xcode Cloud removes workspace files created in this phase.

if [ ! -x "$HOME/flutter/bin/flutter" ]; then
  git clone https://github.com/flutter/flutter.git --depth 1 -b stable "$HOME/flutter"
fi

"$HOME/flutter/bin/flutter" --version
