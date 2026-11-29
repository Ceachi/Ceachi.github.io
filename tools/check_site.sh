#!/usr/bin/env bash
# Check the site before committing: a production build (which also runs the rules in _plugins/blog_rules.rb),
# a scan of every internal link and image in the generated pages, and a check that no inline script uses a
# // comment (production compresses each page onto one line, so such a comment switches off the rest of the script).
#
#   tools/check_site.sh
#
# Exits non-zero if the build fails, a link points to a page or file that does not exist, or an inline script
# has a // comment.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/opt/ruby@3.4/bin:$PATH"

out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT

echo "Building (production)..."
if ! log="$(JEKYLL_ENV=production bundle exec jekyll build --destination "$out" 2>&1)"; then
  # Show the error and the line after it (the rule's message), without colours, Sass notices or the Ruby trace.
  clean="$(printf '%s\n' "$log" | sed $'s/\x1b\\[[0-9;]*m//g' | grep -vE "DEPRECATION WARNING|^[[:space:]]+from " || true)"
  errors="$(grep -iE -A1 "error" <<<"$clean" || true)"
  if [[ -n "$errors" ]]; then head -n 12 <<<"$errors"; else tail -n 25 <<<"$clean"; fi
  echo "Build failed (see above)."
  exit 1
fi
# Jekyll warnings (e.g. a post without its Romanian version); the theme's Sass deprecation notices are left out.
grep -iE "translation:|conflict:|warning:|error|done in" <<<"$log" | grep -viE "deprecation|verbose mode" || true

python3 -I - "$out" <<'EOF'
import html, os, re, sys

root = sys.argv[1]
broken, pages, bad_scripts = {}, 0, set()
inline_script = re.compile(r"<script(?![^>]*\bsrc=)(?![^>]*application/ld\+json)[^>]*>(.*?)</script>", re.S)
line_comment = re.compile(r"(?<![:\\/\"'])//")   # // not part of a URL, a string start or an escape
for folder, _, files in os.walk(root):
    for name in files:
        if not name.endswith(".html"):
            continue
        pages += 1
        path = os.path.join(folder, name)
        text = open(path, encoding="utf-8", errors="ignore").read()
        if any(line_comment.search(js) for js in inline_script.findall(text)):
            bad_scripts.add(os.path.relpath(path, root))
        for match in re.finditer(r'(?:href|src)="(?:https://ceachi\.github\.io)?(/[^"#?]*)', text):
            url = html.unescape(match.group(1))
            if url.startswith("//"):
                continue
            target = os.path.join(root, url.lstrip("/"))
            if url.endswith("/"):
                target = os.path.join(target, "index.html")
            if not any(os.path.exists(p) for p in (target, target + ".html", os.path.join(target, "index.html"))):
                broken.setdefault(url, set()).add(os.path.relpath(path, root))
print(f"{pages} pages, {len(broken)} broken internal link(s)")
for url, sources in sorted(broken.items()):
    print(f"  {url}  <- {', '.join(sorted(sources)[:3])}")
if bad_scripts:
    print(f"{len(bad_scripts)} page(s) with a // comment in an inline script (use /* */ instead):")
    for page in sorted(bad_scripts)[:10]:
        print(f"  {page}")
sys.exit(1 if broken or bad_scripts else 0)
EOF
