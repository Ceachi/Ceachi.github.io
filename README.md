# ceachi.github.io

Personal website and blog of Bogdan Ceachi, live at **https://ceachi.github.io**:
[Academic Pages](https://github.com/academicpages/academicpages.github.io) (Jekyll, MIT, a fork of Minimal Mistakes)
with a few local additions, deployed to GitHub Pages by `.github/workflows/jekyll.yml` on every push to `main`.

**Agents (and people) changing the site: read [`AGENTS.md`](AGENTS.md) first** for the writing and code rules.

## Preview and check

```bash
./dev.sh             # preview at http://localhost:4000 (localhost, not 127.0.0.1); rebuilds on save
./dev.sh --no-drafts # exactly what will go live
tools/check_site.sh  # before committing: production build + post rules + internal links + inline scripts
tools/test_rules.sh  # after changing _plugins/, the rules or the blog templates: checks each rule still catches its mistake
tools/preview_test_posts.sh 45  # the site with 45 generated test posts on http://localhost:4001 (a temporary copy)
```

`dev.sh` copies the latest public CV (`../resume/Bogdan_Ceachi_CV_public.pdf`: the CV without the phone number,
built by `../resume/build.sh`) and the portfolio PDF into `files/`, and builds `assets/js/main.min.js`.

## What is on the site

- **Home**: the profile sidebar (photo, role, links, a short about text, on every page), then two sections:
  *Latest Posts* (the newest three, or "First posts coming soon") and *My Academic Papers* (the newest three papers;
  the heading and "All papers →" open the full list).
- **My Academic Papers** (`/publications/`): every paper, newest first, with Abstract / DOI / PDF / BibTeX / Code
  buttons. Reached from the home page (not in the header menu).
- **Blog**: every entry, 10 per page. Pick a **format** (CoffeePosts, Theory, Surveys, Projects) and the
  **topics** of that format appear (Digital Pathology, Large Language Models, Audio, …, the rest under *Other*).
  Each format also has its own page (`/blog/surveys/`, `/blog/projects/`, …) with a one-line description and its
  topics. Papers are never listed here.
  A blog in several parts (a topic told in steps, up to a whole course) is one entry in the list; inside it, the left
  column lists its parts and each part has previous / next links.
- **Resume** (`/resume/`; the old `/cv/` redirects there): the PDF, with download buttons for the resume and the
  research portfolio.

## Repository layout

**Content** (what you edit day to day)

| Folder / file | What it holds |
|---|---|
| `_publications/` | One file per paper (authors, venue, official abstract, links), shown on **My Academic Papers** and the home page |
| `_posts/` | Blog posts in English, `YYYY-MM-DD-slug.md` (none yet) |
| `_posts/ro/` | Romanian translations: same file name and `ref` as the English post, published under `/ro/blog/` |
| `_series/<blog>/` | A blog in several parts (English only): `index.md` (first page) + `01-….md`, `02-….md`, published under `/blog/<blog>/` |
| `notebooks/` | The final run notebooks behind notebook posts and parts, copied from the playground (not built into the site; Colab opens them from GitHub) |
| `playground/` | **Not in git, not built.** The workshop for posts with code: one folder per post with its Python environment, API keys (`.env`), data and experiments (see "Posts with code") |
| `examples/` | One finished example per format, as templates; not on the live site (see `examples/README.md`) |
| `_data/` | `kinds.yml` (formats), `blog_categories.yml` (topics), `navigation.yml` (header links), `ui-text.yml` (theme labels) |
| `_includes/custom/sidebar-about.md` | The short text under the profile photo, on every page |
| `_pages/` | `about.md` (home), `publications.html` (My Academic Papers), Blog, Resume (`resume.md`), category/tag archives, 404, sitemap |
| `images/` | `profile.jpg`, `publications/` (paper thumbnails), `posts/<slug>/` (post images, created per post), favicons, `og-image.png` (link preview on LinkedIn and other sites) |
| `files/` | CV (public variant, no phone number) and portfolio PDFs (public downloads), `bibtex/` for the BibTeX buttons |
| `_config.yml` | Site settings and the sidebar (`author:` name, photo, bio, links) |

**Local additions to the theme** (all in clearly named places)

| Folder / file | What it does |
|---|---|
| `_includes/custom/` | `list-row.html` (image-left rows: blog, home, archives), `blog-items.html` (what the blog lists: English posts + first pages of blogs in several parts), `blog-list.html` (the list with its filters and pages: blog page and format pages), `blog-topic-row.html` (the topics of one format), `entry-kind.html` + `kinds/<id>.html` (format label and format-specific details on an entry's page), `series-menu.html` / `series-nav.html` (left-column list of parts, "Part 2 of 5", list of parts, previous / next), `pub-links.html` (Abstract / DOI / PDF / BibTeX / Blog post / Code buttons), `post-menu.html` (language switch + contents on posts: the `##` headings, and the `###` of the section being read), `figure.html` (figures with captions), `notebook-badges.html` (Open in Colab), `scripts.html` (Abstract toggle) |
| `_sass/custom/` | `_base.scss` (accent colour, footer, sidebar layout), `_lists.scss` (rows, buttons, abstracts), `_blog.scss` (filter, post menu, figures, notebooks, blogs in several parts), `_home.scss` (home sections, sidebar text) |
| `_plugins/blog_rules.rb` | Build-time checks for posts and blogs in several parts (see below) |
| `_plugins/kind_pages.rb` | One page per format (`/blog/<slug>/`), optional header links, checks of `_data/kinds.yml` |
| `feed.xml` | RSS/Atom feed of the English posts (replaces the jekyll-feed one, which would list each translated post twice) |
| `tools/check_site.sh` | Production build + internal link check + no `//` comments in inline scripts |
| `tools/test_rules.sh` | Tests: each build rule must stop a broken entry with its message; the demo pages and a long list must build |
| `tools/preview_test_posts.sh` | Serves a temporary copy with many generated test posts, to try pages and filters |
| `tools/notebook_to_post.py` | Turns an already-run Jupyter/Colab notebook into a post |
| `tools/playground.sh` | The workshop for posts with code: `new` (folder + Python env), `run` (runs the notebook), `draft` (notebook → draft post) |
| `AGENTS.md`, `CLAUDE.md` | Rules for agents; `.claude/skills/blog-post/SKILL.md` is the post workflow, `.claude/skills/blog-diagrams/` the diagram style (`SKILL.md`) and its colours (`diagram_style.py`) |
| `dev.sh` | Local preview |

**Theme** (Academic Pages; change only when needed): `_layouts/`, the other files in `_includes/` and `_sass/`,
`assets/` (JS, Font Awesome). Theme files edited locally: `_layouts/single.html` (publication header, abstract,
paper buttons and post menu on posts, Romanian labels, parts navigation, format label and details), `_includes/sidebar.html` (list of parts
instead of the profile on blogs in several parts), `_layouts/default.html` (page language),
`_includes/author-profile.html` (sidebar text), `_includes/post_pagination.html` and `_includes/read-time.html`
(per-language labels), `_includes/scripts.html` (loads `custom/scripts.html`), `assets/js/_main.js` (Mermaid from the site's own copy, `assets/js/mermaid-11.17.2.min.js`, started as soon as the page is parsed), `_includes/head/custom.html` (favicon note),
`_pages/category-archive.html` and `_pages/tag-archive.html` (rows, empty state), `assets/css/main.scss` (imports
`custom/*`). Theme files deleted because nothing uses them: `_layouts/splash.html`, `talk.html`, `archive-taxonomy.html`;
`_includes/comment.html`, `comments.html`, `comments-providers/`, `paginator.html`, `toc`, `gallery`, `feature_row`,
the `archive-single-*cv*` / `*talk*` includes; the extra colour themes in `_sass/theme/`; the local academicons files.

## Add a publication

It appears on the **My Academic Papers** page, newest first (and on the home page if it is among the newest three).
Copy a file in `_publications/` and edit the front
matter: `title`, `category` (`manuscripts` or `in-progress`), `date`, `venue`, `badge`, `authors` (your name in
`**...**`), `excerpt`, `header.teaser`, `abstract` (the official text, word for word), and any of `doi`, `paperurl`
(+ `paperlabel: HTML` for a web page), `bibtexurl`, `code`, `citation`. For work in progress: problem and aim only.

## Write a post

```markdown
---
title: Post title
date: 2026-12-01 10:00:00+0200
excerpt: One sentence shown in the blog list.        # required, under 200 characters
ref: my-post                                          # required: shared with the Romanian version
categories: [Digital Pathology]                       # required: the topic, exactly one from _data/blog_categories.yml
kind: survey                                          # optional: the format, an id from _data/kinds.yml (default: coffee-post)
tags: [foundation-models]
header:
  teaser: posts/my-post/thumbnail.jpg                 # required: image inside /images/
paper: 2025-09-05-efficient-tissue-detection          # optional: a file in _publications/ (no .md); adds the paper's buttons
---

<div class="notice--info" markdown="1">
**In short**

- Three things the reader should remember.
</div>

Text in Markdown: **bold**, *italic*, [links](https://example.com), lists, tables, > quotes.

{% include custom/figure.html src="/images/posts/my-post/figure.png" caption="Caption." %}
```

Math is MathJax with kramdown's `$$...$$`: inside a sentence it is inline, in a paragraph of its own it is a
display formula; a single `$` stays text (`tools/notebook_to_post.py` rewrites a notebook's `$x$` for you).
Diagrams: a ```` ```mermaid ```` block (drawn on a light panel in both themes; top-down `flowchart TD` reads better on
phones). Mermaid is served with the site, not from a CDN: to update it, replace `assets/js/mermaid-<version>.min.js`
(the package's `dist/mermaid.min.js`) and the file name in `assets/js/_main.js`. Interactive charts: a ```` ```plotly ```` block holding the chart's Plotly JSON (it follows the light/dark theme).

The build stops, naming the file, if a post has no category (or an unknown one), no `excerpt`, no `ref`, a missing
teaser image, a `paper:` that matches no file in `_publications/`, or is a Romanian post without its English
original, has a `lang` that does not match its folder, or shares its `ref` with another post in the same language.
An English post without a Romanian version only warns. Do not retell a paper in a post: papers have their own page.

**Romanian version:** copy the file to `_posts/ro/` with the same name, keep `ref`, date, category, tags and images,
and translate the text. The post menu then shows an English / Română switch. Drafts work the same way:
`_drafts/` and `_drafts/ro/` (shown only by `./dev.sh`).

**From a notebook:** see "Posts with code" below.

## Posts with code

A post built on code we write and run (a guided notebook, our own diagrams, experiments) keeps the work and the
result apart. The site is not a place for code infrastructure:

```mermaid
flowchart LR
  subgraph W["playground/slug/ · local only, git-ignored, not built"]
    E[".venv · libraries<br/>.env · API keys<br/>data · caches · runs"]
    N["slug.ipynb<br/>written and run here"]
  end
  subgraph S["the site · in git"]
    NB["notebooks/slug.ipynb<br/>final run notebook"]
    P["_drafts/ → _posts/<br/>EN + RO post"]
    I["images/posts/slug/"]
  end
  E --- N
  N -- "playground.sh draft" --> NB
  NB -- "notebook_to_post.py" --> P
  NB --> I
```

```bash
tools/playground.sh new dspy-prompt-search dspy matplotlib   # folder + own Python (uv) + packages + empty .env
#   + diagram_style.py; put keys in playground/dspy-prompt-search/.env (ANTHROPIC_API_KEY=...), write
#   dspy-prompt-search.ipynb there (VS Code / Jupyter: kernel playground/dspy-prompt-search/.venv/bin/python)
tools/playground.sh run dspy-prompt-search --preview          # runs it up to the first cell tagged "costly"
tools/playground.sh run dspy-prompt-search                    # the full run, outputs saved in the notebook
tools/playground.sh draft dspy-prompt-search --title "..." --excerpt "..." --title-ro "..." --excerpt-ro "..." \
  --category "Large Language Models"
#   copies it to notebooks/ and writes _drafts/dspy-prompt-search.md, and the Romanian ones when
#   playground/dspy-prompt-search/dspy-prompt-search.ro.ipynb exists (same cells, text translated)
./dev.sh                                                      # preview at http://localhost:4000 (drafts included)
```

- **Only three things reach the site:** the post (both languages), its images and the final notebook. The
  environment, keys, data and experiments stay in `playground/`; delete a folder there when you no longer need it.
- **The published notebook runs anywhere:** its first cell installs the exact versions it was run with
  (`%pip install dspy==3.5.0 ...`), and it reads keys from the environment or from Colab secrets. It never contains
  a key, and no output prints one.
- **Numbers in the text come from the saved outputs.** Re-running changes them (models are not deterministic), so
  after a new run, update the text and both language versions.
- **Text changes cost nothing.** The notebook is built by a script in the playground (`make_notebook.py`, a list of
  cells); code cells whose source did not change keep their saved outputs, so text, diagrams and links can be
  edited without a new run. `make_ro.py` writes the Romanian notebook from it (same cells, text translated).
- **Long or paid cells are tagged `costly`.** `run --preview` stops before the first one, so the post can be read
  before anything expensive runs; the full run waits for Bogdan's go-ahead.
- **The published copies are cleaned** by `draft`: Python warnings, log lines, progress bars (on stdout or stderr)
  and one-off notices removed, the home folder written as `~`. The Romanian notebook (`notebooks/<slug>.ro.ipynb`) is the English run with the
  Romanian text, so both posts show the same results.
- **Diagrams** follow `.claude/skills/blog-diagrams/SKILL.md`; every method, tool and paper named in the text is a
  link (`AGENTS.md`, "Links").
- **Publishing** (when Bogdan says so): move both drafts to `_posts/` and `_posts/ro/` with the date, then commit
  them with `notebooks/<slug>.ipynb` and `images/posts/<slug>/`.

`tools/notebook_to_post.py` (called by `draft`) converts without running anything: code, outputs, plots, HTML
tables and audio players, plus "Open in Colab" / "View notebook" (they work once the notebook is on GitHub).

## Formats and topics

Every entry has a **format** (`kind:`, what kind of writing it is) and a **topic** (`categories:`, what it is
about). They are independent: a survey can be about pathology, a theory entry about audio.

- **Topics** live in `_data/blog_categories.yml`. Add one with three lines (name, description, icon).
- **Topics per format**: a format can list the topics it may be about (`topics: [...]` in `_data/kinds.yml`); the
  build stops if an entry uses another one. Picking the format on the blog shows only its topics. Without a list,
  the format can be about any topic and shows the ones its entries use (CoffeePosts work this way).
- **Formats** live in `_data/kinds.yml`: id, name, label, slug, description, icon. The blog filter, the label on
  each entry and the format's own page (`/blog/<slug>/`) follow from that file. Add a format by adding an entry.
- A format can **require fields** (`required: [...]`); the build stops if an entry misses one. Today: Theory entries
  need `source:` (the course), surveys need `question:` and `papers:`, projects need `status:`.
- A format can **show extra details** on the entry's page (`details: true` + `_includes/custom/kinds/<id>.html`):
  the course the notes come from, the survey's question and its list of papers, the project's status, code, demo
  and stack. `examples/` has one finished entry per format; copy its front matter.
- **Pages**: `blog_page_size` in `_config.yml` (10) entries at a time, after filtering, with page numbers under the
  list; the page is part of the link (`/blog/#kind=survey&page=2`). Try a long list with `tools/preview_test_posts.sh`.
- **Own pages**: every format has a page listing only its entries, with its topics, e.g. `/blog/surveys/`.
  Each entry's format label links there. `nav: true` in `_data/kinds.yml` also puts the page in the header menu,
  after Blog (e.g. "Blog · Projects · Resume").

## Write a blog in several parts

For a topic told in steps, up to a whole course. English only. It is listed on the blog as one entry (with
"N parts"); the parts never appear on their own in the blog list, the feed or the category pages.

```
_series/audio-data/
  index.md                 first page: what the blog is about; the list of parts is added below it
  01-what-is-sound.md      a part (the number sets the order; the address drops it: /blog/audio-data/what-is-sound/)
  02-sampling.md
```

`index.md` has the same front matter as a post, without `ref`:

```markdown
---
title: Audio Data for Machine Learning
date: 2026-12-01 10:00:00+0200    # places the blog in the list; move it forward when you add parts, if you like
excerpt: One sentence shown in the blog list.
categories: [Audio]
tags: [audio]
header:
  teaser: posts/audio-data/thumbnail.png
---
```

A part needs only a title; `part:` groups parts under headings in the menu, `description:` is a line under its
title in the list of parts:

```markdown
---
title: How a computer stores sound
part: "Part 1 · Basics"
description: Sampling rate, bit depth and the files you will meet.
---
```

A part from a notebook: `python3 tools/notebook_to_post.py notebooks/audio-data/spectrograms.ipynb --series audio-data
--title "Spectrograms" --part "Part 2 · Features"` (it takes the next number; `--number 3` to choose). The build stops
if `index.md` is missing or incomplete, or a part's file name does not start with its number.

## Publish

The live site is built from the `main` branch of the public repository
[Ceachi/Ceachi.github.io](https://github.com/Ceachi/Ceachi.github.io) (git remote `origin`). A push to `main` runs
the workflow, which builds the site and deploys it to GitHub Pages in about two minutes (Settings → Pages → Source:
GitHub Actions; progress in the repository's Actions tab).

The earlier history lives only in the private repository `Ceachi/personal-profile` (not cloned here). Do not add
it as a remote or push anything from it to `origin`: its old commits contain a CV with the phone number. The public
`main` was started fresh, without that history.
