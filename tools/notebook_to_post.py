#!/usr/bin/env python3
"""Turn an already-run Jupyter/Colab notebook into a blog post, or into one part of a blog in several parts.

Nothing is executed: the page shows the notebook exactly as it was saved (code, text output, plots, HTML tables,
audio players), plus an "Open in Colab" button so readers can run it themselves.

A post:
    python3 tools/notebook_to_post.py path/to/my-analysis.ipynb \
        --title "What I learned from X" \
        --excerpt "One sentence for the blog list." \
        --category "Digital Pathology" \
        [--kind theory] [--date 2026-12-01] [--tags a,b] [--draft] [--teaser posts/my-analysis/cover.png]
  writes _posts/<date>-<slug>.md (or _drafts/<slug>.md with --draft); media go to images/posts/<slug>/.
  --lang ro: the Romanian version, from notebooks/<slug>.ro.ipynb (same code and outputs, text translated);
  writes _posts/ro/ (or _drafts/ro/) with the same ref, and links that notebook.

A part of a blog in several parts (the blog's _series/<blog>/index.md must exist):
    python3 tools/notebook_to_post.py notebooks/audio-data/spectrograms.ipynb \
        --series audio-data --title "Spectrograms" [--part "Part 2 · Features"] [--number 3] \
        [--excerpt "One line shown in the list of parts."]
  writes _series/<blog>/<NN>-<slug>.md (NN: --number, or the next free number); media go to
  images/posts/<blog>/<slug>/.

Keep the notebook in this repository (e.g. notebooks/) and push it: Colab opens it from GitHub (the repository must
be public for that). Standard library only; no Jupyter needed.
"""
import argparse
import base64
import datetime as dt
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
AUDIO_SRC = re.compile(r"data:audio/([\w.+-]+);base64,([A-Za-z0-9+/=\s]+)")   # IPython.display.Audio output
AUDIO_EXT = {"wav": "wav", "x-wav": "wav", "wave": "wav", "mpeg": "mp3", "mp3": "mp3", "ogg": "ogg", "webm": "webm"}
DEFAULT_REPO = "Ceachi/Ceachi.github.io"
DEFAULT_BRANCH = "main"


def text_of(value):
    return "".join(value) if isinstance(value, list) else (value or "")


def fence(text, lang="text"):
    text = ANSI.sub("", text).rstrip("\n")
    ticks = "````" if "```" in text else "```"
    return f"{ticks}{lang}\n{text}\n{ticks}"


def output_block(inner, markdown=True, extra_class=""):
    attr = ' markdown="1"' if markdown else ""
    cls = ("nb-output " + extra_class).strip()
    return f'<div class="{cls}"{attr}>\n\n{inner}\n\n</div>'


CODE = re.compile(r"(```.*?```|~~~.*?~~~|`[^`\n]+`)", re.S)          # left alone by fix_math
DISPLAY_MATH = re.compile(r"(\$\$.+?\$\$)", re.S)
# $x$ as Pandoc reads it: no space after the opening $ or before the closing one, no digit after the closing one
# (so "$5 and $10" stays text).
INLINE_MATH = re.compile(r"(?<![\\$])\$(?=[^\s$])([^$\n]+?)(?<=[^\s\\])\$(?![$\d])")


def fix_math(md):
    """Jupyter reads $x$ (inline) and $$x$$ (display); kramdown, and so MathJax on the site, reads only $$x$$, and
    shows it as display math only when it stands in a paragraph of its own. Rewrite the first, give the second its
    paragraph; code is left as it is."""
    out = []
    for i, chunk in enumerate(CODE.split(md)):
        if i % 2:
            out.append(chunk)
            continue
        pieces = DISPLAY_MATH.split(chunk)
        for j, piece in enumerate(pieces):
            if j % 2 == 0:
                pieces[j] = INLINE_MATH.sub(r"$$\1$$", piece)
            elif re.search(r"(\A|\n)[ \t]*\Z", pieces[j - 1]) and re.match(r"[ \t]*(\n|\Z)", pieces[j + 1]):
                pieces[j] = f"\n\n{piece}\n\n"     # alone on its lines: a display block
        out.append(re.sub(r"\n{3,}", "\n\n", "".join(pieces)))
    return "".join(out)


def clean_html(html):
    html = re.sub(r"<script\b.*?</script>", "", html, flags=re.S | re.I)
    html = re.sub(r"<style\b.*?</style>", "", html, flags=re.S | re.I)
    return html.strip()


def convert(nb, image_dir, image_url, alt="Output of cell"):
    lang = (nb.get("metadata", {}).get("language_info", {}) or {}).get("name") \
        or (nb.get("metadata", {}).get("kernelspec", {}) or {}).get("language") or "python"
    parts, images = [], []

    def save(name, content, image=True):
        # The folder is created with the first file, so a notebook without media leaves nothing behind.
        image_dir.mkdir(parents=True, exist_ok=True)
        path = image_dir / name
        path.write_bytes(content) if isinstance(content, bytes) else path.write_text(content, encoding="utf-8")
        if image:
            images.append(path.relative_to(ROOT / "images").as_posix())   # teaser candidates
        return f"{image_url}/{name}"

    first_markdown = True
    for i, cell in enumerate(nb.get("cells", []), start=1):
        source = text_of(cell.get("source")).rstrip()
        if cell.get("cell_type") == "markdown":
            if first_markdown:
                # The post title comes from --title; drop the notebook's own top-level title.
                source = re.sub(r"\A\s*# [^\n]*\n?", "", source).strip()
                first_markdown = False
            # Images pasted into a markdown cell are stored in the notebook as `attachment:<name>`.
            for att_name, att_data in (cell.get("attachments") or {}).items():
                for mime, ext in (("image/png", "png"), ("image/jpeg", "jpg"), ("image/gif", "gif")):
                    if mime in att_data:
                        stem = re.sub(r"[^A-Za-z0-9_-]+", "-", Path(att_name).stem).strip("-") or "image"
                        url = save(f"cell-{i}-{stem}.{ext}", base64.b64decode(text_of(att_data[mime])))
                        source = source.replace(f"attachment:{att_name}", url)
                        break
            if source:
                parts.append(fix_math(source))
            continue
        if cell.get("cell_type") != "code":
            continue
        if source:
            parts.append(fence(source, lang))
        for k, out in enumerate(cell.get("outputs", []), start=1):
            kind = out.get("output_type")
            if kind == "stream":
                parts.append(output_block(fence(text_of(out.get("text")))))
            elif kind == "error":
                parts.append(output_block(fence(f"{out.get('ename')}: {out.get('evalue')}"), extra_class="nb-error"))
            elif kind in ("execute_result", "display_data"):
                data = out.get("data", {})
                saved = False
                for mime, ext in (("image/png", "png"), ("image/jpeg", "jpg")):
                    if mime in data:
                        url = save(f"cell-{i}-{k}.{ext}", base64.b64decode(text_of(data[mime])))
                        parts.append(output_block(f"![{alt} {i}]({url})"))
                        saved = True
                        break
                if saved:
                    continue
                html = text_of(data.get("text/html"))
                audio = AUDIO_SRC.findall(html)
                if audio:
                    for n, (subtype, b64) in enumerate(audio, start=1):
                        ext = AUDIO_EXT.get(subtype.lower(), "wav")
                        suffix = f"-{n}" if len(audio) > 1 else ""
                        url = save(f"cell-{i}-{k}{suffix}.{ext}", base64.b64decode(re.sub(r"\s+", "", b64)), image=False)
                        parts.append(output_block(f'<audio controls preload="none" src="{url}"></audio>', markdown=False))
                    continue
                if "image/svg+xml" in data:
                    url = save(f"cell-{i}-{k}.svg", text_of(data["image/svg+xml"]))
                    parts.append(output_block(f"![{alt} {i}]({url})"))
                elif "text/html" in data:
                    parts.append(output_block(clean_html(text_of(data["text/html"])), markdown=False, extra_class="nb-html"))
                elif "text/markdown" in data:
                    parts.append(output_block(fix_math(text_of(data["text/markdown"]))))
                elif "text/plain" in data:
                    parts.append(output_block(fence(text_of(data["text/plain"]))))
    return "\n\n".join(parts), images


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("notebook", type=Path)
    ap.add_argument("--title", required=True)
    ap.add_argument("--excerpt", help="one sentence, under 200 characters (required for a post)")
    ap.add_argument("--category", help="a name from _data/blog_categories.yml (required for a post)")
    ap.add_argument("--kind", default="coffee-post",
                    help="the format, an id from _data/kinds.yml (post only; a format may need more fields, see README)")
    ap.add_argument("--series", metavar="BLOG", help="write a part of _series/BLOG/ instead of a post")
    ap.add_argument("--part", help="with --series: the group heading in the list of parts, e.g. 'Part 1 · Basics'")
    ap.add_argument("--number", type=int, help="with --series: the part number (default: the next free one)")
    ap.add_argument("--date", default=dt.date.today().isoformat())
    ap.add_argument("--tags", default="", help="comma-separated")
    ap.add_argument("--slug", help="defaults to the notebook file name")
    ap.add_argument("--teaser", help="image path inside /images/; defaults to the first output image")
    ap.add_argument("--colab-url", help="defaults to the notebook on GitHub, opened in Colab")
    ap.add_argument("--repo", default=DEFAULT_REPO)
    ap.add_argument("--branch", default=DEFAULT_BRANCH)
    ap.add_argument("--draft", action="store_true", help="write to _drafts/ (local preview only)")
    ap.add_argument("--lang", choices=["en", "ro"], default="en",
                    help="ro: the Romanian version (notebook <slug>.ro.ipynb), written to _posts/ro/ or _drafts/ro/")
    args = ap.parse_args()

    if args.excerpt and len(args.excerpt) > 200:
        sys.exit("--excerpt must be under 200 characters.")
    if args.series:
        series_dir = ROOT / "_series" / args.series
        if not (series_dir / "index.md").is_file():
            sys.exit(f"_series/{args.series}/index.md does not exist: create the blog's first page first (see README.md).")
        if args.draft:
            sys.exit("--draft is for posts; a part goes live with its blog.")
        if args.lang == "ro":
            sys.exit("Blogs in several parts are in English only.")
    elif not (args.excerpt and args.category):
        sys.exit("A post needs --excerpt and --category (or pass --series BLOG to write a part of a blog in several parts).")

    nb_path = args.notebook.resolve()
    nb = json.loads(nb_path.read_text(encoding="utf-8"))
    stem = re.sub(r"\.ro$", "", nb_path.stem) if args.lang == "ro" else nb_path.stem   # x.ro.ipynb -> x
    slug = args.slug or re.sub(r"[^a-z0-9]+", "-", stem.lower()).strip("-")
    media = f"posts/{args.series}/{slug}" if args.series else f"posts/{slug}"
    alt = "Rezultatul celulei" if args.lang == "ro" else "Output of cell"
    body, images = convert(nb, ROOT / "images" / media, f"/images/{media}", alt)

    teaser = args.teaser or (images[0] if images else None)
    if not teaser and not args.series:
        sys.exit("No output image to use as the teaser; pass --teaser posts/<slug>/<image> (inside /images/).")

    try:
        rel = nb_path.relative_to(ROOT).as_posix()
    except ValueError:
        rel = None
        print("note: the notebook is outside this repository; pass --colab-url to link it.", file=sys.stderr)
    colab = args.colab_url or (f"https://colab.research.google.com/github/{args.repo}/blob/{args.branch}/{rel}" if rel else "")
    tags = [t.strip() for t in args.tags.split(",") if t.strip()]

    if args.series:
        front = ["---", f"title: {json.dumps(args.title, ensure_ascii=False)}"]
        if args.part:
            front.append(f"part: {json.dumps(args.part, ensure_ascii=False)}")
        if args.excerpt:
            front.append(f"description: {json.dumps(args.excerpt, ensure_ascii=False)}")
    else:
        front = [
            "---",
            f"title: {json.dumps(args.title, ensure_ascii=False)}",
            f"date: {args.date} 10:00:00+0200",
            f"excerpt: {json.dumps(args.excerpt, ensure_ascii=False)}",
            f"ref: {slug}",
            f"categories: [{args.category}]",
            *([f"kind: {args.kind}"] if args.kind != "coffee-post" else []),
            f"tags: [{', '.join(tags)}]",
            "header:",
            f"  teaser: {teaser}",
        ]
    if rel:
        front.append(f"notebook: {rel}")
    if colab:
        front.append(f"colab: {colab}")
    if rel and args.branch != DEFAULT_BRANCH:
        front.append(f"branch: {args.branch}")  # used by the "View notebook" link
    front.append("---")

    post = "\n".join(front) + "\n\n{% include custom/notebook-badges.html %}\n\n{% raw %}\n" + body + "\n{% endraw %}\n"
    if args.series:
        taken = [int(m.group(1)) for f in series_dir.glob("*.md") if (m := re.match(r"(\d+)-", f.name))]
        number = args.number or (max(taken, default=0) + 1)
        out = series_dir / f"{number:02d}-{slug}.md"
    else:
        out_dir = ROOT / ("_drafts" if args.draft else "_posts") / ("ro" if args.lang == "ro" else "")
        out_dir.mkdir(parents=True, exist_ok=True)
        out = out_dir / (f"{slug}.md" if args.draft else f"{args.date}-{slug}.md")
    out.write_text(post, encoding="utf-8")
    print(f"wrote {out.relative_to(ROOT)}; media in images/{media}/")


if __name__ == "__main__":
    main()
