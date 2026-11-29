---
title: "Demo: ce este fereastra de context, într-un minut"
date: 2026-11-27 10:00:00+0200
excerpt: "Articol demo: de ce un model de limbaj uită începutul unui document lung și ce poți face."
ref: demo-context-window
categories: [Large Language Models]
tags: [llm, context]
header:
  teaser: posts/demo-context-window/thumbnail.svg
---

<div class="notice--warning" markdown="1">
**Demo.** Text de umplutură, ca să se vadă cum arată un articol. Va fi înlocuit sau șters.
</div>

<div class="notice--info" markdown="1">
**Pe scurt**

- Un model de limbaj citește deodată o cantitate limitată de text: fereastra lui de context.
- Fereastra se măsoară în tokeni, bucăți de cuvinte, nu în pagini.
- Ce rămâne în afara ferestrei, modelul nu vede.
</div>

## Tokeni, nu cuvinte

Un model nu citește cuvinte, ci tokeni: bucăți scurte de text, adesea un cuvânt sau o parte din el. Fereastra de
context este numărul de tokeni pe care modelul îi poate primi deodată, inclusiv întrebarea ta și răspunsul lui.

## Ce nu încape nu se vede

Dacă un document e mai lung decât fereastra, partea care nu încape pur și simplu nu există pentru model. Nu e
uitată; nu a fost citită niciodată.

## Cum lucrezi cu documente lungi

Împarte documentul în bucăți, găsește bucățile care contează pentru întrebare și dă-i modelului doar pe acelea.
Asta e ideea din spatele căutării (retrieval): întâi cauți, apoi întrebi.

> De reținut: un model folosește doar ce încape în fereastra lui, așa că alege ce pui acolo.
