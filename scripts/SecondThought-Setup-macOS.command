#!/bin/sh
set -eu
cd "$(dirname "$0")"
export SECONDTHOUGHT_HOME="$(pwd -P)" SECONDTHOUGHT_BUNDLED=1
echo "Setting up SecondThought. The first time takes about 5 minutes."
echo
/bin/sh scripts/install.sh
echo
printf 'Press Return to close this window.'
read -r _
