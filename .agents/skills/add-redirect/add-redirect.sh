#!/usr/bin/env bash
# Create and verify one short-link entry in _redirects/.
# Usage: add-redirect.sh <slug> <url> [--title "..."] [--description "..."] [--force]
set -euo pipefail

usage() { sed -n '2,3p' "$0" >&2; exit 2; }
slug=${1:-}; url=${2:-}
[ -n "$slug" ] && [ -n "$url" ] || usage
shift 2
title=""; description=""; force=0
while [ $# -gt 0 ]; do
  case $1 in
    --title) title=${2:-}; shift 2 ;;
    --description) description=${2:-}; shift 2 ;;
    --force) force=1; shift ;;
    *) echo "error: unknown option $1" >&2; usage ;;
  esac
done

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "error: run this inside the repo" >&2; exit 1; }
cd "$root"

# Resolve the project's Ruby before running any validation or writing a file.
ver=$(cat .ruby-version)
if [ "$(ruby -e 'print RUBY_VERSION' 2>/dev/null || true)" != "$ver" ]; then
  for d in "$HOME/.rubies/ruby-$ver/bin" "$HOME/.rbenv/versions/$ver/bin" \
           "$HOME/.asdf/installs/ruby/$ver/bin" "$HOME/.local/share/mise/installs/ruby/$ver/bin"; do
    if [ -x "$d/ruby" ]; then
      export PATH="$d:$PATH"; break
    fi
  done
fi
if [ "$(ruby -e 'print RUBY_VERSION' 2>/dev/null || true)" != "$ver" ] || ! bundle check >/dev/null; then
  echo "error: install Ruby $ver and run 'bundle install'" >&2
  exit 1
fi

url=$(ruby -r./.github/scripts/redirects -e '
  slug, url = ARGV
  abort "error: use lowercase letters, digits and single hyphens" unless Redirects::SLUG.match?(slug)
  abort "error: reserved slug" if slug == "template" || Redirects::LEGACY.any? { |s| s.downcase == slug }
  begin
    puts Redirects.normalize_url(url)
  rescue ArgumentError => e
    abort "error: #{e.message}"
  end
' -- "$slug" "$url")

entry="_redirects/$slug.md"
if [ -e "_redirects/$slug.markdown" ]; then entry="_redirects/$slug.markdown"; fi
if [ -e "$entry" ] && [ "$force" -eq 0 ]; then
  echo "error: $entry already exists (pass --force to overwrite)" >&2; exit 1
fi

if probe=$(curl -sS -o /dev/null --max-time 8 -w '%{http_code} %{redirect_url}' "$url" 2>/dev/null); then
  code=${probe%% *}; loc=${probe#* }
  case $code in
    200) echo "ok: target answers 200" ;;
    30[1278]) echo "warning: target answers $code -> $loc (use the final URL unless the redirect is intended)" ;;
    000) echo "note: target not reachable from here, check skipped" ;;
    *) echo "warning: target answers HTTP $code" ;;
  esac
else
  echo "note: target check skipped (no network)"
fi

# --- write the entry (same shape as _redirects/template.md)
title=${title:-$slug}
description=${description:-$title}
esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
printf -- '---\ntitle: "%s"\ndescription: "%s"\nredirect_to: "%s"\n---\n' \
  "$(esc "$title")" "$(esc "$description")" "$(esc "$url")" > "$entry"
echo "wrote $entry:"; sed 's/^/  /' "$entry"

.github/scripts/validate-redirects.sh
bundle exec jekyll build --strict_front_matter >/dev/null
.github/scripts/validate-redirects.sh --built

echo
echo "next: git add $entry && git commit -s -m 'feat: add $slug short link'"
echo "link after deploy: https://url.hyd.ai/$slug/"
