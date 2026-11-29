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

Figures: `{% include custom/figure.html src="/images/posts/slug/file.png" caption="..." %}` (optional `width="60%"` for
tall figures). Images live in `images/posts/slug/`. Links to other posts: `{% post_url 2024-11-03-slug %}` in
English, `{% post_url ro/2024-11-03-slug %}` in Romanian.

## Translating (English → Romanian, or the reverse)

- Translate title, excerpt, body text, figure captions, the "In short" box, headings and the takeaway.
  Use correct Romanian diacritics (ă, â, î, ș, ț with comma below) and Romanian number format (98,3%; 1.059).
- Keep unchanged: date, `ref`, category, tags, teaser, image paths, DOIs, URLs, reference titles
  (papers keep their original English titles), code, and model/method names.
- Use established Romanian medical terms (e.g. lamă, frotiu, colorație, imunohistochimie, invazie limfovasculară).
- In captions, "Figure from [1], CC BY 4.0." becomes "Figură din [1], CC BY 4.0."

## Blogs in several parts

For a topic told in steps (up to a whole course): `_series/<blog>/index.md` plus one file per part
(`01-slug.md`, `02-slug.md`, …), English only, no translation. The structure and front matter are in `README.md`
("Write a blog in several parts"). Never call it a course or series on the site: it is a blog. Each part follows the
writing style below (short, an "In short" box when it helps, `##` headings that feed "On this page"). A part from a
notebook: `tools/notebook_to_post.py ... --series <blog> --title "..." [--part "Part 2 · ..."]`.

## Notebook posts

For an already-run Jupyter/Colab notebook (outputs saved in the file):

```bash
python3 tools/notebook_to_post.py path/to/my-analysis.ipynb \
  --title "..." --excerpt "..." --category "Digital Pathology" --tags a,b [--draft]
```

It writes the post (code, text output, plots, HTML tables; nothing is executed), saves images in
`images/posts/<slug>/`, and adds "Open in Colab" / "View notebook" buttons. Keep the notebook in the repository (e.g. a `notebooks/` folder)
and push it; Colab can open it only if the repository is public. Then write the Romanian version by hand
in `_posts/ro/` with the same `ref`; keep the code and outputs, translate the prose.

## Check before finishing

```bash
tools/check_site.sh   # production build (runs the post rules) + internal link check
./dev.sh              # then open http://localhost:4000 (localhost, not 127.0.0.1)
```

Open both language versions, switch language from the post menu, and check the figures and links.
