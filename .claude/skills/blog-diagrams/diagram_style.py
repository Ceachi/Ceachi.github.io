"""Colours of the blog's Mermaid diagrams, one meaning per colour (see SKILL.md in this folder).

`tools/playground.sh new` copies this file into playground/<slug>/. A notebook generator puts a line `%%STYLE%%` at
the end of each diagram and replaces it with STYLE, so the English and Romanian versions share one palette.
"""
STYLE = """  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3"""
