#!/usr/bin/env bash
# Tests for the build rules (_plugins/blog_rules.rb, _plugins/kind_pages.rb) and the pages they make.
# Each case copies the site to a temporary folder, changes one thing, builds it, and checks the result:
# a broken entry must stop the build with the right message; a valid site must produce the expected pages.
# Nothing in the repository is changed.
#
#   tools/test_rules.sh
#
# Run it after changing _plugins/, _data/kinds.yml rules, the front-matter rules or the blog templates.
# Exits non-zero if any case does not behave as expected. Takes about a minute.
set -uo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/opt/ruby@3.4/bin:$PATH"
repo="$(pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
site="$work/site"
out="$work/out"
passed=0
failed=0

fresh() {   # a clean copy of the site (the gems are shared through a link)
  rm -rf "$site" "$out"
  mkdir -p "$site"
  rsync -a --exclude /_site --exclude /vendor --exclude /.git --exclude /.jekyll-cache "$repo/" "$site/"
  ln -s "$repo/vendor" "$site/vendor"
  rsync -a "$repo/examples/" "$site/" --exclude README.md   # the examples (one per format) are part of every test site
}
build() { (cd "$site" && JEKYLL_ENV=production bundle exec jekyll build -d "$out" 2>&1); }
ok() { echo "ok    $1"; passed=$((passed + 1)); }
ko() { echo "FAIL  $1"; failed=$((failed + 1)); }

# expect_error "<case>" "<text the error must contain>"
expect_error() {
  local log
  if log="$(build)"; then ko "$1 (the build passed; expected: $2)"
  elif grep -qF -- "$2" <<<"$log"; then ok "$1"
  else ko "$1 (expected: $2)"; grep -iE -A1 "error" <<<"$log" | head -4 | sed 's/^/      /'
  fi
}
# expect_in "<case>" "<file in the built site>" "<text it must contain>"
expect_in() {
  if [[ -f "$out/$2" ]] && grep -qF -- "$3" "$out/$2"; then ok "$1"; else ko "$1 ($2 should contain: $3)"; fi
}
# expect_not_in "<case>" "<file in the built site>" "<text it must not contain>"
expect_not_in() {
  if [[ -f "$out/$2" ]] && ! grep -qF -- "$3" "$out/$2"; then ok "$1"; else ko "$1 ($2 should not contain: $3)"; fi
}

post() {    # post <file under _posts/> [extra front-matter lines...]: a valid English post, plus the extra lines
  local file="$site/_posts/$1"; shift
  mkdir -p "$(dirname "$file")"
  {
    echo "---"
    echo "title: Test post"
    echo "date: 2026-01-01 10:00:00+0200"
    echo "excerpt: A test."
    echo "ref: test-post"
    echo "categories: [Digital Pathology]"
    echo "header:"
    echo "  teaser: profile.jpg"
    for line in "$@"; do echo "$line"; done
    echo "---"
    echo "Text."
  } >"$file"
}
drop() { sed -i '' "/^$2/d" "$site/$1"; }   # drop <file> <front-matter key>: remove a line

echo "Valid site (with the examples)"
fresh
if build >/dev/null; then
  ok "the current site and the examples build"
  expect_in     "blog lists every format"           "blog/index.html" 'data-kind="survey"'
  expect_in     "a format has its own page"         "blog/surveys/index.html" "Surveys"
  expect_not_in "a format page lists only its format" "blog/surveys/index.html" 'data-kind="project"'
  expect_in     "a blog in several parts has a first page" "blog/audio-data/index.html" "series-menu"
  expect_not_in "the feed has no Romanian translations" "feed.xml" 'xml:lang="ro"'
  expect_not_in "papers are not on the blog"        "blog/index.html" 'data-type="publication"'
else
  ko "the current site builds"
fi

echo "Posts"
fresh; post 2026-01-01-t.md; drop _posts/2026-01-01-t.md "categories:"
expect_error "post without a category" "add a category"
fresh; post 2026-01-01-t.md; drop _posts/2026-01-01-t.md "excerpt:"
expect_error "post without an excerpt" "add a short description"
fresh; post 2026-01-01-t.md "kind: recipe"
expect_error "unknown format" "unknown kind"
fresh; post 2026-01-01-t.md "kind: survey" "question: Why?"
expect_error "survey without papers" 'needs `papers:`'
fresh; post 2026-01-01-t.md; post 2026-01-02-copy.md
expect_error "two posts share a ref" "is also used by"
fresh; post 2026-01-01-t.md; post ro/2026-01-01-t.md "lang: en"
expect_error "Romanian post with lang: en" "does not match the folder"
fresh; post ro/2026-01-01-t.md
expect_error "Romanian post without the English one" "no English post"
fresh; post 2026-01-01-t.md "paper: no-such-paper"
expect_error "paper that does not exist" "does not match a file in _publications"
fresh; post 2026-01-01-t.md "kind: survey" "question: Why?" "papers: [{title: A}]"; sed -i '' 's/^categories: .*/categories: [Audio]/' "$site/_posts/2026-01-01-t.md"
expect_error "topic the format does not allow" "can be about"

echo "Blogs in several parts"
fresh; mkdir -p "$site/_series/other"; printf -- '---\ntitle: A\n---\nText.\n' >"$site/_series/other/01-a.md"
expect_error "folder without index.md" "add _series/other/index.md"
fresh; printf -- '---\ntitle: Extra\n---\nText.\n' >"$site/_series/audio-data/extra.md"
expect_error "part without a number" "start the file name with the part number"

echo "Formats (_data/kinds.yml)"
fresh; sed -i '' 's/^  slug: projects$/  slug: audio-data/' "$site/_data/kinds.yml"
expect_error "format page address taken by a blog folder" "is also a folder in _series"
fresh; sed -i '' '/^- id: coffee-post$/a\
  details: true
' "$site/_data/kinds.yml"
expect_error "details without a template" "does not exist"
fresh; sed -i '' 's/^  topics: \[Audio, Large Language Models\]$/  topics: [Audio, Cooking]/' "$site/_data/kinds.yml"
expect_error "format topic that is not in the topic list" "not in _data/blog_categories.yml"
fresh; sed -i '' 's/^  nav: false$/  nav: true/' "$site/_data/kinds.yml"
if build >/dev/null; then expect_in "nav: true adds a header link" "index.html" 'href="/blog/projects/"'; else ko "nav: true adds a header link (build failed)"; fi

echo "Many posts"
fresh
for i in $(seq 1 30); do
  post "2026-02-$(printf %02d $(( (i - 1) % 28 + 1 )))-many-$i.md"
  sed -i '' "s/^ref: test-post$/ref: many-$i/" "$site/_posts/2026-02-$(printf %02d $(( (i - 1) % 28 + 1 )))-many-$i.md"
done
if build >/dev/null; then
  rows=$(grep -o 'class="row-item' "$out/blog/index.html" | wc -l | tr -d ' ')
  if [[ $rows -ge 30 ]]; then ok "30 extra posts are all in the blog list ($rows rows)"; else ko "30 extra posts are all in the blog list (found $rows)"; fi
  expect_in "the list is split into pages" "blog/index.html" 'data-page-size="10"'
  expect_in "each format has its topic row" "blog/index.html" 'data-topics-for="coffee-post"'
else
  ko "30 extra posts build"
fi

echo "Site check (tools/check_site.sh)"
fresh; printf -- '---\npermalink: /test-script/\n---\n<script>\n  var a = 1; // a comment\n</script>\n' >"$site/_pages/test-script.html"
if log="$(cd "$site" && tools/check_site.sh 2>&1)"; then ko "a // comment in an inline script is caught (check passed)"
elif grep -qF "test-script/index.html" <<<"$log"; then ok "a // comment in an inline script is caught"
else ko "a // comment in an inline script is caught (failed for another reason)"; fi

echo
echo "$passed passed, $failed failed"
[[ $failed -eq 0 ]]
