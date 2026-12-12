#!/usr/bin/env bash
# The work area for posts with code: playground/<slug>/, one folder per post, git-ignored and never built.
# Environments, libraries, API keys, data and experiments stay there; the site gets only the post, its images and the
# final run notebook. See AGENTS.md ("Posts with code") and README.md ("Posts with code").
#
#   tools/playground.sh new <slug> [package ...]   create playground/<slug>/ with its own Python (uv) and the packages;
#                                                  writes requirements.txt (exact versions), an empty .env for keys
#                                                  and diagram_style.py (the diagrams' colours)
#   tools/playground.sh run <slug> [--preview]     run playground/<slug>/<slug>.ipynb top to bottom in that Python,
#                                                  with the keys from its .env, and save the outputs in the notebook;
#                                                  --preview stops before the first cell tagged "costly"
#   tools/playground.sh draft <slug> [options]     copy the run notebook to notebooks/<slug>.ipynb (published: Colab
#                                                  and "View notebook" open it) and write the draft post
#                                                  _drafts/<slug>.md; options go to tools/notebook_to_post.py
#                                                  (--title, --excerpt, --category, --kind, --tags, --teaser).
#                                                  Romanian: write playground/<slug>/<slug>.ro.ipynb (same cells, text
#                                                  translated) and add --title-ro "..." --excerpt-ro "..."; its text
#                                                  goes with the English run's code and outputs into
#                                                  notebooks/<slug>.ro.ipynb and _drafts/ro/<slug>.md
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { awk 'NR >= 6 && /^#/ { sub(/^# ?/, ""); print; next } NR >= 6 { exit }' "$0"; exit 1; }
cmd="${1:-}"
slug="${2:-}"
[[ -n "$cmd" && -n "$slug" ]] || usage
[[ "$slug" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || { echo "The slug uses lowercase letters, digits and dashes (it becomes the post's address)."; exit 1; }
shift 2

dir="playground/$slug"
nb="$dir/$slug.ipynb"
py="$dir/.venv/bin/python"

case "$cmd" in
  new)
    command -v uv >/dev/null || { echo "Install uv first: brew install uv"; exit 1; }
    mkdir -p "$dir"
    [[ -x "$py" ]] || uv venv --quiet --python 3.12 "$dir/.venv"
    uv pip install --quiet --python "$py" ipykernel nbclient nbformat python-dotenv "$@"
    uv pip freeze --python "$py" > "$dir/requirements.txt"
    [[ -f "$dir/.env" ]] || printf '%s\n' "# API keys for this post's notebook, one per line, e.g. ANTHROPIC_API_KEY=..." \
      "# Git-ignored. The notebook reads them from the environment; never print them." \
      "# Caches and downloads stay in this folder (also when the notebook runs from VS Code or Jupyter):" \
      "HF_HOME=cache/huggingface" "DSPY_CACHEDIR=cache/dspy" "MPLCONFIGDIR=cache/matplotlib" > "$dir/.env"
    # the diagrams' colours (.claude/skills/blog-diagrams/SKILL.md)
    [[ -f "$dir/diagram_style.py" ]] || cp .claude/skills/blog-diagrams/diagram_style.py "$dir/"
    echo "Ready: $dir. Write the notebook as $nb (in VS Code or Jupyter, pick the kernel $py),"
    echo "then: tools/playground.sh run $slug"
    ;;
  run)
    [[ -x "$py" ]] || { echo "No environment in $dir: run tools/playground.sh new $slug first."; exit 1; }
    [[ -f "$nb" ]] || { echo "No notebook at $nb."; exit 1; }
    # The kernel is this Python (ipykernel installed in it); .env is loaded into the environment the kernel inherits.
    mode="${1:-}"
    [[ -z "$mode" || "$mode" == "--preview" ]] || usage
    "$py" -I - "$nb" "$dir" "$mode" <<'EOF'
import os, sys, time
import nbformat
from dotenv import load_dotenv
from nbclient import NotebookClient

nb_path, workdir = sys.argv[1], sys.argv[2]
load_dotenv(os.path.join(workdir, ".env"))
# Downloads and caches stay in the post's folder, not in the home folder (the .env may set other places).
cache = os.path.abspath(os.path.join(workdir, "cache"))
for var, sub in (("HF_HOME", "huggingface"), ("DSPY_CACHEDIR", "dspy"), ("MPLCONFIGDIR", "matplotlib"),
                 ("TORCH_HOME", "torch"), ("XDG_CACHE_HOME", "xdg")):
    os.environ.setdefault(var, os.path.join(cache, sub))
nb = nbformat.read(nb_path, as_version=4)
preview = len(sys.argv) > 3 and sys.argv[3] == "--preview"
start, ran, stop = time.time(), 0, None
client = NotebookClient(nb, timeout=None, kernel_name="python3", resources={"metadata": {"path": workdir}})
try:
    with client.setup_kernel():
        for index, cell in enumerate(nb.cells):
            if preview and "costly" in cell.metadata.get("tags", []):
                stop = index
                break
            if cell.cell_type == "code":
                client.execute_cell(cell, index)
                ran += 1
finally:
    nbformat.write(nb, nb_path)   # keep the outputs so far, also when a cell fails
done = f"stopped before cell {stop} (tagged costly)" if stop is not None else "ran to the end"
print(f"{nb_path}: {ran} code cells in {time.time() - start:.0f} s, {done}; outputs saved in the notebook.")
EOF
    ;;
  draft)
    [[ -f "$nb" ]] || { echo "No notebook at $nb."; exit 1; }
    ro="$dir/$slug.ro.ipynb"
    common=(); en=(); title_ro=""; excerpt_ro=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --title|--excerpt) en+=("$1" "${2:-}"); shift 2 ;;
        --title-ro) title_ro="${2:-}"; shift 2 ;;
        --excerpt-ro) excerpt_ro="${2:-}"; shift 2 ;;
        *) common+=("$1"); shift ;;
      esac
    done
    if [[ -f "$ro" && ( -z "$title_ro" || -z "$excerpt_ro" ) ]]; then
      echo "$ro exists: add --title-ro \"...\" --excerpt-ro \"...\" for the Romanian post."; exit 1
    fi
    mkdir -p notebooks
    # The published copies: Python warnings, log lines and progress bars are taken out of the outputs, and the home folder
    # (local paths name the user) is written as ~. The playground notebook keeps everything. The Romanian copy is
    # the English run with the Romanian text cells, so both posts show the same code and the same results.
    python3 -I - "$nb" "notebooks/$slug.ipynb" "$ro" "notebooks/$slug.ro.ipynb" <<'EOF'
import copy, json, os, re, sys

src, dst, src_ro, dst_ro = sys.argv[1:5]
home = os.path.expanduser("~")
bar = re.compile(r"\d+%\|.*\||\d+/\d+ \[\d|^Matplotlib is building the font cache")   # progress bars, one-off notices
log = re.compile(r"^\d{4}[/-]\d\d[/-]\d\d \d\d:\d\d:\d\d[,.\d]* (DEBUG|INFO) ")    # logging lines: time, level, ...
progress = re.compile(r"^(Bootstrapping set \d+/\d+|Bootstrapped \d+ full traces after)")  # DSPy's own progress
warning = re.compile(r"^\S.*:\d+: \w*Warning: ")      # path/file.py:21: SomeWarning: ... (+ the source line under it)

def text(value):
    return "".join(value) if isinstance(value, list) else value

def drop_noise(stream):
    kept, after_warning = [], False
    for line in stream.splitlines(keepends=True):
        if after_warning and line.startswith("  "):
            after_warning = False
            continue
        after_warning = bool(warning.match(line))
        if not after_warning and not bar.search(line) and not log.match(line) and not progress.match(line):
            kept.append(line)
    return "".join(kept)

nb = json.load(open(src, encoding="utf-8"))
removed = 0
for cell in nb["cells"]:
    outputs = []
    for out in cell.get("outputs", []):
        if out["output_type"] == "stream":
            body = drop_noise(text(out["text"]))   # progress bars come on stdout too
            if not body.strip():
                removed += 1
                continue
            out["text"] = body.lstrip("\n").replace(home, "~")   # some outputs start with empty lines
        for mime, value in out.get("data", {}).items():
            if mime.startswith("text/") or mime == "image/svg+xml":
                out["data"][mime] = text(value).replace(home, "~")
        if "traceback" in out:
            out["traceback"] = [line.replace(home, "~") for line in out["traceback"]]
        outputs.append(out)
    if "outputs" in cell:
        cell["outputs"] = outputs
json.dump(nb, open(dst, "w", encoding="utf-8"), indent=1, ensure_ascii=False)
print(f"{dst}: published copy ({removed} warning/progress outputs removed, home folder written as ~)")

if os.path.isfile(src_ro):
    ro = json.load(open(src_ro, encoding="utf-8"))
    kinds = [c["cell_type"] for c in nb["cells"]]
    if [c["cell_type"] for c in ro["cells"]] != kinds:
        sys.exit(f"{src_ro} must have the same cells, in the same order, as the English notebook (text translated).")
    out = copy.deepcopy(nb)
    for cell, cell_ro in zip(out["cells"], ro["cells"]):
        if cell["cell_type"] == "markdown":
            cell["source"] = cell_ro["source"]
    json.dump(out, open(dst_ro, "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    print(f"{dst_ro}: Romanian text with the English run's code and outputs")
EOF
    python3 tools/notebook_to_post.py "notebooks/$slug.ipynb" --draft ${en[@]+"${en[@]}"} ${common[@]+"${common[@]}"}
    if [[ -f "$ro" ]]; then
      python3 tools/notebook_to_post.py "notebooks/$slug.ro.ipynb" --draft --lang ro --title "$title_ro" \
        --excerpt "$excerpt_ro" ${common[@]+"${common[@]}"}
    else
      echo "Next: the Romanian text in $ro (same cells), then run draft again with --title-ro and --excerpt-ro."
    fi
    echo "Preview: ./dev.sh, then http://localhost:4000 (drafts are shown only there)."
    ;;
  *) usage ;;
esac
