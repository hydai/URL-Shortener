#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
exec ruby .github/scripts/redirects.rb "$@"
