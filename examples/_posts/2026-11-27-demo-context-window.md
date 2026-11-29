---
title: "Demo: what a context window is, in one minute"
date: 2026-11-27 10:00:00+0200
excerpt: "Demo article: why a language model forgets the start of a long document, and what to do about it."
ref: demo-context-window
categories: [Large Language Models]
tags: [llm, context]
header:
  teaser: posts/demo-context-window/thumbnail.svg
---

<div class="notice--warning" markdown="1">
**Demo.** Placeholder text, to show how an article looks. It will be replaced or removed.
</div>

<div class="notice--info" markdown="1">
**In short**

- A language model reads a limited amount of text at once: its context window.
- The window is measured in tokens, pieces of words, not in pages.
- Whatever falls outside the window, the model does not see.
</div>

## Tokens, not words

A model does not read words but tokens: short pieces of text, often a word or part of one. The context window is
the number of tokens the model can take in at once, your question and its answer included.

## What does not fit is not seen

If a document is longer than the window, the part that does not fit is simply not there for the model. It is not
forgotten; it was never read.

## Working with long documents

Split the document into pieces, find the pieces that matter for the question, and give the model only those. This
is the idea behind retrieval: search first, then ask.

> The takeaway: a model can only use what fits in its window, so choose what goes in.
