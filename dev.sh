#!/usr/bin/env bash
# Local preview: http://localhost:4000 (rebuilds on save; refresh the browser). Use localhost, not 127.0.0.1.
#
#   ./dev.sh             serve the site, including drafts in _drafts/
#   ./dev.sh --no-drafts serve exactly what will go live
#
# Copies the latest public CV (no phone number) and portfolio PDFs from ../resume and ../portofolio into files/,
# and builds assets/js/main.min.js (the GitHub Action builds it for the live site).
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/opt/ruby@3.4/bin:$PATH"

mkdir -p files
# The public CV (no phone number; built by ../resume/build.sh from main_public.tex), saved under the site's file name.
cp ../resume/Bogdan_Ceachi_CV_public.pdf files/Bogdan_Ceachi_CV.pdf 2>/dev/null \
  || echo "note: ../resume/Bogdan_Ceachi_CV_public.pdf not found (run ../resume/build.sh)"
cp ../portofolio/Bogdan_Ceachi_Portfolio.pdf files/ 2>/dev/null || echo "note: portfolio PDF not found"

if [[ ! -f assets/js/main.min.js || assets/js/_main.js -nt assets/js/main.min.js || assets/js/theme.js -nt assets/js/main.min.js ]]; then
  npx --yes uglify-js@3 assets/js/plugins/jquery.greedy-navigation.js assets/js/_main.js assets/js/theme.js -c -m -o assets/js/main.min.js
fi

bundle config set --local path vendor/bundle >/dev/null
bundle check >/dev/null 2>&1 || bundle install

drafts="--drafts"
if [[ "${1:-}" == "--no-drafts" ]]; then drafts=""; shift; fi
echo "Open http://localhost:4000 (not 127.0.0.1: the theme links its scripts and fonts to localhost)."
exec bundle exec jekyll serve $drafts "$@"
