#!/bin/sh
# Everything: run this before you merge.
set -eu
cd "$(dirname "$0")"
swift --version
swift test
