---
name: blog-diagrams
description: Draw the Mermaid diagrams of Bogdan Ceachi's blog posts and notebooks in the site's house style (colours by role, short labels, compact layouts that fit on one screen), in English and Romanian. Use whenever a post or notebook needs a diagram (a flow, pipeline, before/after comparison, loop, decision, stages or a call sequence), or when diagrams look too tall, crowded or unclear.
---

# Diagrams for blog posts

Diagrams carry the explanation in a documentation post: the reader should get the idea from the diagram and the
two or three sentences around it. They are ```` ```mermaid ```` blocks in the post or in the notebook's markdown
cells. The site draws them with Mermaid 11 (light theme, its own copy `assets/js/mermaid-11.17.2.min.js`, started by `assets/js/_main.js`) on a light panel in both site themes
(`_sass/custom/_blog.scss`), so the colours below work in dark mode too.

## Colours: one meaning per colour

| Class | Colour | Use it for |
|---|---|---|
| `data` | blue `#c9eef5` | inputs, examples, datasets, messages, feedback, anything read |
| `prompt` | yellow `#fdf0a8` | what is being written or tuned (in an LLM post: the prompt, its instruction and examples) |
| `step` | orange `#fdd8b0` | a step, a call to a model, a piece of code that acts |
| `good` | green `#d8f1c6` | a result, an accepted answer, what is kept |
| `bad` | pink `#f9d2e0` | a failure, a wrong answer, what is dropped |
| `box` | white, dashed grey border | a group (subgraph) |

The `classDef` lines are in `diagram_style.py` (this folder). In a notebook generator, end every diagram with a line
`%%STYLE%%` and replace it with `STYLE` (see `playground/<slug>/make_notebook.py` of an earlier post). Without a
generator, paste the six `classDef` lines at the end of the diagram. An unreplaced `%%STYLE%%` is a Mermaid comment:
the diagram draws, without colours.

Say once per post, after the first diagrams, what the colours mean (adapt the yellow): "The colours mean the same in
every diagram: blue for data, yellow for parts of the prompt, orange for a step or a call to a model, green for a
result, pink for a failure."

## Keep it compact

- **One idea per diagram**, about 8 boxes at most. Split a diagram rather than grow it.
- **2 to 4 words per box**, at most two lines (`<br/>`). Details go in the sentence under the diagram.
- **Edge labels** of 1 to 4 words, only where the arrow is not obvious.
- **Layout:** `flowchart LR` for a chain of up to 5 boxes. Groups: `flowchart TD` with `direction LR` inside each
  subgraph, so the groups stack as rows. Never a tall single column: a diagram should fit on one screen (about 350 px
  high at the 760 px content width).
- **Nodes:** rounded, `id("Text"):::class`. Decisions: `id{"Question?"}` without a class.
- **Real values** make diagrams concrete: a real message from the data, a real intent name, the real set sizes.

## Patterns

Chain (the usual flow):

```text
flowchart LR
  A("App code"):::step --> T("Prompt template<br/>written by hand"):::prompt --> L("Model"):::step --> R("intent"):::good
%%STYLE%%
```

Before / after: first the usual flow (above), then the new one, with what is new in its own group whose title says
so; follow it with a short before/after table.

```text
flowchart TD
  subgraph runtime["Every call"]
    direction LR
    A("App code"):::step --> M("Module"):::step --> R("pred.label"):::good
  end
  subgraph compile["Once, before: new with DSPy"]
    direction LR
    D("Labelled examples"):::data --> O("Optimizer"):::step
  end
  compile -->|loaded into the module| runtime
  class runtime,compile box
%%STYLE%%
```

Loop: an edge back, labelled (`J -->|tweak a word| W`); a dotted edge for "sometimes" (`N -.->|start over| W`).

Decision: `M --> Q{"Correct?"}`, then `Q -->|yes| K("Kept"):::good` and `Q -->|no| X("Dropped"):::bad`.

Fan-in: `Z & L & B --> V("Score each"):::step`. Side by side with no arrow: `I("Instruction"):::prompt ~~~ E("Examples"):::prompt`.

Stages: one subgraph per stage (`subgraph prep["1 · Prepare"]`), linked subgraph to subgraph (`prep --> search --> ship`).

Call sequence (who calls whom, with a real input):

```text
sequenceDiagram
  participant App as App code
  participant LM as Model
  App->>LM: classify(text="My PIN is blocked, what do I do?")
  LM-->>App: Prediction(label="pin_blocked")
```

## Traps

- **Keywords as ids** break the diagram: `call` (a subgraph named `call` gave a syntax error), `end`, `class`,
  `style`, `click`, `subgraph`. Use plain ids (`runtime`, `prep`, `a1`).
- **A subgraph's `direction` is ignored** when a node inside it has an edge to a node outside. Link the subgraph
  itself (`compile --> runtime`), not its nodes.
- **Quotes inside a label:** use curly quotes “ ”; a straight `"` ends the label.
- **No `;` in sequence messages** (it ends the statement); no `{{` or `{%` anywhere in a post (Liquid reads them).
- Math does not render inside diagrams: write `l(x) / g(x)`, and put the formula itself under the diagram as `$$...$$`.

## Romanian versions

Same diagram, labels translated, with ș and ț (comma below) and Romanian number format. Use nouns or impersonal
forms ("Rularea programului", "Se păstrează cel mai bun"), never the first person. Keep code (`pred.label`,
`dspy.Predict(Intent)`), method names and quoted data (messages from an English dataset) unchanged.

## Check in the browser

Open the post at http://localhost:4000 (`./dev.sh`) in both languages and run in the console:

```js
[document.querySelectorAll('svg[aria-roledescription]').length,
 [...document.querySelectorAll('svg')].filter(s => /Syntax error/.test(s.textContent)).length]
```

The first number must equal the number of ```` ```mermaid ```` blocks, the second must be 0. Then look at each
diagram at desktop and phone width and in dark mode: no tall columns, no label cut off, text readable without zooming.
