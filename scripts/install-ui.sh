#!/bin/sh
set -eu

# Pin the UI API and renderer used by this project. Dependencies remain untracked.
revision=ff934e46656379ee41b37729865597fbbf00c8fe
target=.local/vmodules/ui
if [ -d "$target/.git" ]; then
    actual=$(git -C "$target" rev-parse HEAD)
    if [ "$actual" = "$revision" ]; then
        printf '%s\n' 'vlang/ui is ready.'
        exit 0
    fi
    printf '%s\n' "Existing UI checkout differs from the pinned revision: $actual" >&2
    exit 1
fi
mkdir -p .local/vmodules
git clone --depth 1 https://github.com/vlang/ui "$target"
git -C "$target" fetch --depth 1 origin "$revision"
git -C "$target" checkout --detach "$revision"
