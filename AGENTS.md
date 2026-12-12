# Rules for agents working on this site

Personal website of Bogdan Ceachi (applied AI scientist, co-founder of Zaya AI): Jekyll on the Academic Pages
theme, published to GitHub Pages from `main`. Read this file before changing anything. `README.md` has the map of
the repository; `.claude/skills/blog-post/SKILL.md` has the step-by-step workflow for blog posts.

Bogdan writes to agents in Romanian. Answer him in Romanian; everything on the site is written in English
(blog posts also in Romanian, see below).

## 1. Writing rules (content)

**Voice.** Short, direct, friendly. Say what the reader should understand and remember; leave out lab-notebook
detail. No greetings like "Hi, I'm Bogdan" (the name is already on the page), no hype words, no emoji in text.
Stories and opinions may use the first person. Documentation (tutorials, notebook posts, guides) is written for the
reader: say what the code, the data or the method does, or address the reader; no "I" or "we" whose meaning is unclear.

**Links.** Every method, library, tool, dataset, model, paper or article the text names is a link at its first
mention (and again where a section is about it): to its official documentation, its paper (DOI or arXiv) or the
article itself, e.g. "MIPROv2 uses [Optuna](https://optuna.org/)'s [TPE](<Optuna's TPESampler page>)". Papers and
articles also go in the References, with their link, cited as `[[n]](url)`. Open every link before using it: it must
load and be the page you mean. Prefer stable addresses (DOI, arXiv, a commit link for a file in a repository) and
the final address over one that redirects.

**Facts.** Never invent a number, date, affiliation, partner, result or quote. Every claim must come from a
source you have read: the paper (PDF or publisher page), Crossref (`https://api.crossref.org/works/<doi>`),
the CV in `../resume/`, or Bogdan himself. When something cannot be checked, ask instead of guessing.

**Unpublished work.** For manuscripts in progress (`category: in-progress` in `_publications/`) show only the
problem and the aim. No results, numbers, method details, model names or target journal until it is published.

**Papers and posts stay separate.** Each paper lives once, in `_publications/`, and is shown on the
**My Academic Papers** page (`/publications/`) and, if among the newest three, on the home page. Papers are never
listed on the blog. Do not write a blog post that retells a paper. A post about a paper must add something the
paper does not have (a tutorial, a notebook, the story behind it, an opinion) and links the paper with
`paper: <file name without .md>`, which adds the paper's Abstract / DOI / PDF / BibTeX / Code buttons.

**Home page.** Only two sections, in this order: Latest Posts, then My Academic Papers. Do not add others (news,
selected publications, …) unless Bogdan asks.

**Name and authors.** The site shows the full name "Bogdan Ceachi". In author lists use `Surname I.`, wrap his
name in bold (`**Ceachi B.**`), and shorten long lists with `et al.` (or `…` when his position is far down).

**Publications** (`_publications/<YYYY-MM-DD-slug>.md`, one file per paper):
- `abstract`: the official abstract, word for word, from the publisher or Crossref. Keep structured labels
  (`**Background:**`, `**Methods:**`, …) in bold on separate paragraphs. Do not summarise or edit it.
- `badge`: the journal's short name, or `In progress`. `venue`: the journal name.
- `header.teaser`: a landscape image (about 4:3) in `images/publications/`.
- `bibtexurl`: a file in `files/bibtex/` with only standard BibTeX fields (no internal ones).
- Links: `doi` always when there is one; `paperurl` (+ `paperlabel: HTML` for a web page instead of a PDF); `code`.

**Formats and topics.** Every blog entry has one format (`kind:`, from `_data/kinds.yml`: coffee-post, theory,
survey, project) and one topic (`categories:`, from `_data/blog_categories.yml`). Use only the formats and topics in
those files; add a new one there only when Bogdan asks, never as a label hard-coded in a template. A topic told in
steps is a blog in several parts (`_series/<blog>/`, English only, see `README.md`): one entry in the blog list,
with its parts in the left column. Demo or placeholder content must say so in a notice at the top and lives in
`examples/` (not built), never in the live folders.

**Surveys** list only papers you have checked (title, authors, year and DOI from Crossref or the publisher);
the notes say what each paper adds to the question, nothing it does not say.

**Blog posts** (`_posts/` in English, `_posts/ro/` in Romanian): follow `.claude/skills/blog-post/SKILL.md`.
Every post has exactly one category from `_data/blog_categories.yml`, an `excerpt` under 200 characters, a
`header.teaser` image and a `ref` shared with its translation. Write the English version first; add the
Romanian one before publishing (correct diacritics ș/ț with comma below, Romanian number format 98,3%).

**Posts with code** (a notebook we write and run, diagrams, experiments). The site is not a place for code
infrastructure, so the work is split in two:
- **The workshop, `playground/<slug>/`** (one folder per post, same slug as the post; git-ignored, never built):
  its own Python environment, libraries, API keys (`.env`), downloaded data, caches, saved runs, experiments.
  Nothing in it is published. Test and try things here, never in the site's folders.
- **What is published**: the post in both languages (`_drafts/` while we work, `_posts/` when Bogdan says to
  publish), its images (`images/posts/<slug>/`) and the final run notebook (`notebooks/<slug>.ipynb`, which
  "Open in Colab" and "View notebook" open). The notebook installs its pinned packages in its first cell and reads
  keys from the environment (or Colab secrets): it never contains a key, and no output prints one.

`tools/playground.sh new | run | draft` goes from one to the other; `README.md` ("Posts with code") has the steps.
Numbers in the text come from the run outputs, never from memory.

**Figures.** Use figures from a paper only when it is open access under CC BY; end the caption with
"Figure from [n], CC BY 4.0." and list the paper in the references. Never use images from paywalled papers.
Draw our own diagrams as Mermaid blocks in the house style (colours by role, short labels, compact layouts):
`.claude/skills/blog-diagrams/SKILL.md`.

**About text** (`_includes/custom/sidebar-about.md`, shown under the photo on every page): a few sentences,
generalist (turning AI research into products; computer vision, deep learning, LLM agents), with digital
pathology only as the Zaya example, ending with the line about mountains and travel. Change it only when asked.

**Privacy.** No phone numbers, home address, private emails of others or patient data on the site. The CV PDF in
`files/` is a public download: it is the public variant (`../resume/main_public.tex`, the CV without the phone
number), copied by `./dev.sh`. Never put the application CV (`Bogdan_Ceachi_CV.pdf` from `../resume`, which has the
phone) there; check any new PDF with `pdftotext` before adding it.

## 2. Code rules

**Where code goes.** Our additions live in clearly named places; keep it that way:
- templates: `_includes/custom/` · styles: `_sass/custom/` (imported at the end of `assets/css/main.scss`)
- what the blog lists: `_includes/custom/blog-items.html` (use it instead of `site.posts` in any new list)
- formats: `_data/kinds.yml`, their details in `_includes/custom/kinds/<id>.html`, their pages in `_plugins/kind_pages.rb`
- build-time checks: `_plugins/blog_rules.rb` · scripts: `tools/` · local preview: `dev.sh`
- anything a post needs to run (environments, libraries, data, experiments): `playground/<slug>/`, never committed

Edit theme files (`_layouts/`, the rest of `_includes/` and `_sass/`, `assets/`) only when there is no other way,
keep the change small, and add the file to the "Theme files edited locally" list in `README.md`.

**Known traps.**
- Do not edit `_config.yml` (or any YAML) with multi-line or DOTALL regular expressions: one such edit once deleted
  233 lines. Edit line by line or by hand, then compare with `git diff _config.yml` before building.
- Liquid variables are global within a page. Do not name a loop variable like a front-matter field
  (`category`, `page`, `post` in nested includes); use specific names (`pubcat`, `row_category`).
- The theme script `assets/js/plugins/jquery.greedy-navigation.js` sets inline styles on the sidebar; CSS that has
  to beat it needs `!important` (see `_sass/custom/_base.scss`).
- The theme shows every direct child of the sidebar as a block (`.sticky > *`), `<script>` included: put scripts
  inside the element they belong to (see `_includes/custom/series-menu.html`).
- Changes in `_plugins/` (like `_config.yml`) need a restart of `./dev.sh`.
- Liquid reads tags even inside `{% comment %}`: a usage example there must be valid syntax
  (`{% include x.html kind=list_k %}`, not `kind=<a format>`), or the build fails.
- Inline `<script>` blocks: use `/* */` comments, never `//`. In production every page is compressed onto one line
  (`_layouts/compress.html`, skipped by `./dev.sh`), so a `//` comment switches off the rest of the script and the
  bug shows only on the live site. `tools/check_site.sh` catches it.
- `_config.yml` changes need a restart of `./dev.sh`; other files rebuild on save.
- Open the preview at `http://localhost:4000`, not `127.0.0.1` (the theme's assets point to localhost).
- Do not add Jekyll plugins that GitHub's build would not install, and keep `Gemfile` and `_config.yml` plugins in sync.

**Before handing work back.**
1. `tools/check_site.sh`: production build (it runs the post rules), internal link check and inline-script check.
   Must pass. After changing `_plugins/`, the rules or the blog templates, also `tools/test_rules.sh` (all cases
   must pass; add a case for each new rule).
2. Look at the changed pages in the browser at desktop and phone width, and in dark mode (the toggle in the header).
3. Update `README.md` if you added, moved or renamed files.

**Git.** Commit or push only when Bogdan asks. `origin` is the public repository Ceachi/Ceachi.github.io: a push
to `main` deploys the live site (https://ceachi.github.io). The old private repository Ceachi/personal-profile holds
the earlier history: never add it as a remote or push anything from it here, its history contains a CV with the
phone number. Never commit secrets; `Gemfile.lock`, `_site/` and `vendor/` are ignored on purpose.
