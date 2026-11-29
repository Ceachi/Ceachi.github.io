#!/usr/bin/env bash
# Preview the site with the examples (examples/: one entry per format) and many generated test posts, to see how
# the blog behaves with a long list: pages, the format and topic filters, the format pages. Works on a temporary
# copy; the repository is not changed.
#
#   tools/preview_test_posts.sh [count] [port]     default: 45 posts on port 4001 (0: only the examples)
#   then open http://localhost:<port>/blog/        (Ctrl+C stops it and deletes the copy)
#
# The posts cycle through the formats in _data/kinds.yml and, for each format, through the topics it may use
# (its `topics`, or every topic in _data/blog_categories.yml). Titles start with "Test post".
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/opt/ruby@3.4/bin:$PATH"
count="${1:-45}"
port="${2:-4001}"
repo="$(pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

rsync -a --exclude /_site --exclude /vendor --exclude /.git --exclude /.jekyll-cache "$repo/" "$work/site/"
ln -s "$repo/vendor" "$work/site/vendor"
rsync -a "$repo/examples/" "$work/site/" --exclude README.md   # the examples, at their real places

python3 -I - "$work/site" "$count" <<'EOF'
import datetime, re, sys
from pathlib import Path

site, count = Path(sys.argv[1]), int(sys.argv[2])
topics = re.findall(r"^- name: (.+)$", (site / "_data/blog_categories.yml").read_text(), re.M)
kinds = []
for block in re.split(r"^(?=- id: )", (site / "_data/kinds.yml").read_text(), flags=re.M)[1:]:
    kid = re.search(r"^- id: (.+)$", block, re.M).group(1).strip()
    label = re.search(r"^  label: (.+)$", block, re.M).group(1).strip()
    listed = re.search(r"^  topics: \[(.+)\]", block, re.M)
    kinds.append((kid, label, [t.strip() for t in listed.group(1).split(",")] if listed else topics))
teasers = sorted(p.relative_to(site / "images").as_posix() for p in (site / "images/posts").glob("*/thumbnail.*"))
extra = {
    "theory": ["source:", "  title: Test course", "  provider: Test provider"],
    "survey": ["question: A test question?", "papers:", "  - title: A test paper", "    authors: Author A.",
               "    year: 2020", "    url: https://example.org"],
    "project": ["status: in progress"],
}
start = datetime.date(2026, 11, 20)
for i in range(1, count + 1):
    kid, label, allowed = kinds[(i - 1) % len(kinds)]
    topic = allowed[((i - 1) // len(kinds)) % len(allowed)]
    day = start - datetime.timedelta(days=i)
    article = "an" if label[0].lower() in "aeiou" else "a"
    lines = ["---", f'title: "Test post {i}: {article} {label.lower()} about {topic}"', f"date: {day} 10:00:00+0200",
             f'excerpt: "Generated test post number {i}, to try the blog with a long list."', f"ref: test-post-{i}",
             f"kind: {kid}", f"categories: [{topic}]", "tags: [test]", "header:", f"  teaser: {teasers[i % len(teasers)]}",
             *extra.get(kid, []), "---", "", "Generated test post.", ""]
    (site / "_posts" / f"{day}-test-post-{i}.md").write_text("\n".join(lines), encoding="utf-8")
print(f"{count} test posts added to the temporary copy.")
EOF

echo "Open http://localhost:$port/blog/  (Ctrl+C to stop; the copy is then deleted)"
cd "$work/site"
bundle exec jekyll serve --port "$port" 2>&1 | grep --line-buffered -vE "Translation:|DEPRECATION|^\s+(from|│|╷|╵)|More info|root stylesheet"
