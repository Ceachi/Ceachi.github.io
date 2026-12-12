---
name: blog-post
description: Write, translate or convert a blog post for Bogdan Ceachi's site (Academic Pages / Jekyll) in both English and Romanian. Use when asked to write a new post, translate a post to Romanian (or back), update a post in both languages, or turn a Jupyter/Colab notebook into a post.
---

# Bilingual blog posts

Read `AGENTS.md` first: its writing rules (voice, facts, papers and posts kept separate, figures, privacy) apply
to every post.

Every post exists in **English** (the main language, `_posts/YYYY-MM-DD-slug.md`) and **Romanian**
(`_posts/ro/YYYY-MM-DD-slug.md`, same file name). The two share `ref: slug`; the post menu links them.
The blog list, home page and category pages show English posts; readers switch language inside a post.

## Front matter (both languages)

```yaml
---
title: ...
date: 2026-12-01 10:00:00+0200      # same date in both files
excerpt: One sentence, under 200 characters.
ref: slug                            # same value in both files (the file name without the date)
categories: [Digital Pathology]      # the topic: exactly one name from _data/blog_categories.yml, in English in both files
kind: survey                         # the format (optional, default coffee-post): an id from _data/kinds.yml, same in both
                                     # files; some formats need more fields (README.md, "Formats and topics")
tags: [kebab-case, english-tags]     # same tags in both files
header:
  teaser: posts/slug/thumbnail.jpg   # image inside /images/, same in both files
paper: 2025-09-05-paper-file         # optional, same in both files: a file in _publications/ (no .md) when the post
                                     # builds on a paper; shows its Abstract / DOI / PDF / BibTeX / Code buttons.
                                     # The post must add something new: never retell the paper (it already
                                     # has its place on the My Academic Papers page).
---
```

`lang` is set automatically (`en` in `_posts/`, `ro` in `_posts/ro/`; drafts: `_drafts/` and `_drafts/ro/`), so leave
it out. The build fails if a rule is broken (`_plugins/blog_rules.rb`): missing category/excerpt/teaser/ref, a `ref`
used twice in one language (give a copied post a new `ref`), or a Romanian post without its English original.
An English post without a Romanian version only produces a warning: add the translation before publishing.

## Writing style

Short and direct: what the reader should understand and remember, without lab-notebook detail.
Recommended structure (it reads well and feeds the post menu):

1. An "In short" box with three bullets:
   `<div class="notice--info" markdown="1">` … `</div>` (Romanian: **Pe scurt**).
2. `## The problem` → `## What we did` → `## What we found` → `## Why it matters`
   (Romanian: `## Problema` → `## Ce am făcut` → `## Ce am obținut` → `## De ce contează`).
3. A closing quote: `> The takeaway: …` (Romanian: `> De reținut: …`).
4. `## References` (Romanian: `## Referințe`), numbered, with DOI links; cite in the text as `[[1]](https://doi.org/...)`.

These `##` headings feed the post menu, so keep them short.

**Links** (`AGENTS.md`, "Links"): every method, library, tool, dataset, model, paper or article named in the text is
a link at its first mention, to its documentation, paper or the article itself, e.g. `[MIPROv2](https://dspy.ai/...)`,
"uses [Optuna](https://optuna.org/)'s [TPE](...)". Code names get the link too: ``[`dspy.Predict`](...)``. Open each
link before using it (it must load and be the right page); papers and articles also go in the References.

**Documentation posts** (a notebook or a guide that should also work as a reference) are written for the reader, not
as a diary: no "I" or "we" whose meaning is unclear ("the notebook uses…", "the search keeps…", or "you"). The
structure of the first one (`dspy-prompt-search`): first where the step sits and what it is good for, then the ideas,
then the implementation in the order a team would do it, each step with what it contains, a diagram and the code
that does it. Whatever does not need a run (the setting, the ideas, how the result is used) comes before the code;
only the parts that need the result stay at the end:

1. Title, "In short" (where the step sits, the problem, what the tool is and whether the application needs it at
   run time, the steps to use it, what the post runs).
2. `## Where the step sits in <a system>`: a provider-neutral diagram of the larger system (for an agent: router,
   loop with tools, memory, checks) with the prompts marked, the colour legend, a diagram of where this post's step
   goes, what the step is good for there, and one sentence saying the rest of the post is about that step.
3. `## The problem`: how that step is done without the tool (code + a diagram of the usual flow) and its weak points.
4. `## What <tool> is`: link to its code and docs; `### What changes` (diagram of the new flow, the new part in its
   own group, then a before/after table); `### One call, step by step` (sequence diagram); what the tool changes and
   what it does not; `### What comes out, and where <tool> is needed` (whether the application must run the tool or
   can use its result without it: a diagram and a table pointing to the steps that do it); `### The pieces` (table).
5. `## Three steps from a task to an application`: one diagram of the steps and a table (step, what is done, what
   comes out, what it is in this post). Then `## Setup`.
6. `## Step 1 · Prepare` with numbered `###` parts (1.1 define the step, 1.2 the data: its structure, real rows, a
   chart, and what a team's own file looks like and how to build it, 1.3 the split, 1.4 the metric, 1.5 the rule that
   will choose, written before any search).
7. `## Step 2 · Search`: the baseline, how the methods work in general, one `###` per method (the idea in one or two
   diagrams, then its code and outputs), and the choice between them by the rule, on a selection set no method was
   tuned on, with the baseline as a candidate.
8. `## Step 3 · Ship`: the check on test (accuracy with a 95% interval, paired comparison with the baseline), the
   cost, saving and loading in the application, when to run it again;
   using the result without the tool when that is possible (export it, call the model with the provider's own
   client, check the export against what the tool sends); evaluating it where it runs (a diagram of the levels and
   a table of criteria: the step alone, the whole system, production), with the step level measured in the notebook.
9. `## Takeaways`, `## References`.

Comparisons of methods have to hold up: sets large enough that the differences are bigger than the noise (the
standard error of an accuracy near 75% is about 2.5 points on 300 examples, 1.4 on 1,000), the choice made on data
no method was tuned on, and test data that never influenced a decision (if it did, leave it out and say so). Run
the notebook first on small sets and budgets, in a fresh cache, to check the code and measure the cost before the
full run.

The post menu lists the `##` headings, and the `###` headings of the section being read.

Diagrams: `.claude/skills/blog-diagrams/SKILL.md` (colours by role, short labels, compact layouts).

Figures: `{% include custom/figure.html src="/images/posts/slug/file.png" caption="..." %}` (optional `width="60%"` for
tall figures). Images live in `images/posts/slug/`. Links to other posts: `{% post_url 2024-11-03-slug %}` in
English, `{% post_url ro/2024-11-03-slug %}` in Romanian.

## Translating (English → Romanian, or the reverse)

- Translate title, excerpt, body text, figure captions, the "In short" box, headings and the takeaway.
  Use correct Romanian diacritics (ă, â, î, ș, ț with comma below) and Romanian number format (98,3%; 1.059).
- Keep unchanged: date, `ref`, category, tags, teaser, image paths, DOIs, URLs, reference titles
  (papers keep their original English titles), code, and model/method names.
- Every link of the original stays, on the translated words, with the same URL; diagrams are translated too
  (`blog-diagrams` skill, "Romanian versions").
- Use established Romanian medical terms (e.g. lamă, frotiu, colorație, imunohistochimie, invazie limfovasculară).
- In captions, "Figure from [1], CC BY 4.0." becomes "Figură din [1], CC BY 4.0."

## Blogs in several parts

For a topic told in steps (up to a whole course): `_series/<blog>/index.md` plus one file per part
(`01-slug.md`, `02-slug.md`, …), English only, no translation. The structure and front matter are in `README.md`
("Write a blog in several parts"). Never call it a course or series on the site: it is a blog. Each part follows the
writing style below (short, an "In short" box when it helps, `##` headings that feed "On this page"). A part from a
notebook: `tools/notebook_to_post.py ... --series <blog> --title "..." [--part "Part 2 · ..."]`.

## Notebook posts (posts with code)

Work in the playground, publish only the result (`AGENTS.md` and `README.md`, "Posts with code"):

```bash
tools/playground.sh new <slug> <packages>   # playground/<slug>/: own Python, packages, .env for keys, diagram_style.py
tools/playground.sh run <slug> --preview    # runs playground/<slug>/<slug>.ipynb up to the first cell tagged "costly"
tools/playground.sh run <slug>              # the full run (ask Bogdan first when it calls paid APIs), outputs saved in it
tools/playground.sh draft <slug> --title "..." --excerpt "..." --title-ro "..." --excerpt-ro "..." \
  --category "..." [--kind ...] [--tags a,b] [--teaser ...]
```

Write the notebook as a guided walkthrough: a short markdown cell before each code cell saying what it does and
why, diagrams in the house style (`blog-diagrams` skill), plots with a white background. Its first code cell installs
the exact versions from `playground/<slug>/requirements.txt`; keys come from the environment (Colab:
`google.colab.userdata`), never written in the notebook or printed.

- **Edit the text without re-running.** Build the notebook from a script in the playground (`make_notebook.py`:
  a list of cells; on each build, code cells whose source did not change keep their saved outputs). Text, diagrams and
  links can then change any number of times for free; only changed code cells need a new run.
- **Show the post before any long or paid run.** Tag the cells that call paid APIs or take long with the tag `costly`
  (cell metadata `{"tags": ["costly"]}`); `run --preview` stops before the first one, and `draft` then shows the post
  with the outputs so far. The full run waits for Bogdan's go-ahead (say what it costs and how long it takes).
- **Romanian:** `playground/<slug>/<slug>.ro.ipynb` has the same cells in the same order, the text cells translated
  (built by a `make_ro.py` from the English notebook). `draft` with `--title-ro` / `--excerpt-ro` puts its text
  together with the English run's code and outputs into `notebooks/<slug>.ro.ipynb` and `_drafts/ro/<slug>.md`, so
  both posts show the same results.

`draft` copies the notebook to `notebooks/<slug>.ipynb` and writes `_drafts/<slug>.md` (code, outputs, plots, HTML
tables; nothing is executed; images in `images/posts/<slug>/`; "Open in Colab" / "View notebook" work once the
notebook is on GitHub). The published copies are cleaned: Python warnings, log lines, progress bars and one-off notices are
removed, leading blank lines dropped, and the home folder written as `~`. Every number in the prose comes from the
saved outputs; after a new run, update the text in both languages.

## Check before finishing

```bash
tools/check_site.sh   # production build (runs the post rules) + internal link check
./dev.sh              # then open http://localhost:4000 (localhost, not 127.0.0.1)
```

Open both language versions, switch language from the post menu, and check the figures and links.
