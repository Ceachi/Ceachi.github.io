# Examples

One finished example of each kind of blog entry, kept here as templates. **They are not part of the live site**
(`examples` is excluded in `_config.yml`). Copy the one you need to its real place, then replace the text.

| Example | Format | Shows |
|---|---|---|
| `_posts/2026-11-27-demo-context-window.md` (+ `_posts/ro/`) | CoffeePost | a post in English and Romanian |
| `_posts/2026-11-25-demo-survey-segmentation-building-blocks.md` (+ `_posts/ro/`) | Survey | `question:`, `papers:` and the list of papers |
| `_series/audio-data/` | Theory | a blog in several parts, `source:`, a part made from a notebook (`notebooks/audio-data/`) with an audio player |
| `_series/paper-assistant/` | Project | `status:`, `stack:` and a project log in parts |

The folders mirror the site: `examples/_posts/x.md` goes to `_posts/x.md`, `examples/images/posts/y/` to
`images/posts/y/`, and so on.

See them in the browser without copying anything: `tools/preview_test_posts.sh 0` (only the examples) or
`tools/preview_test_posts.sh` (the examples and 45 generated test posts), then open http://localhost:4001/blog/.
`tools/test_rules.sh` builds them too, so they stay valid.
