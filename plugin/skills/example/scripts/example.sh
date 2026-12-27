#!/bin/bash
# Gets SwiftDex's example deck from GitHub, or brings it up to date, and opens
# it. It is kept in the caches folder, so that the next time is quick.
#
#   example.sh                                    presents it
#   example.sh Export --format pdf --output out   exports it

set -euo pipefail

folder="$HOME/Library/Caches/swift-dex/example"
if [ ! -d "$folder/.git" ]; then
    mkdir -p "$(dirname "$folder")"
    git clone --quiet --depth 1 https://github.com/hagmas/swift-dex "$folder"
elif [ -n "$(git -C "$folder" status --porcelain)" ]; then
    echo "$folder has changes of yours, so it is opened as it is" >&2
elif git -C "$folder" fetch --quiet --depth 1 origin main; then
    git -C "$folder" reset --quiet --hard FETCH_HEAD
else
    echo "GitHub could not be reached, so the copy from last time is opened" >&2
fi

package="$folder/Examples/SwiftDexExample"
echo "The slides are in $package/Sources/Slides"
[ $# -gt 0 ] || set -- Talk
exec swift run --package-path "$package" "$@"
