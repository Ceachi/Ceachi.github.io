---
title: "Sinteză demo: piesele de bază ale modelelor de segmentare în patologie"
date: 2026-11-25 10:00:00+0200
excerpt: "Sinteză demo: trei articole ale căror idei apar în majoritatea modelelor de segmentare folosite pe lame de patologie."
ref: demo-survey-segmentation-building-blocks
kind: survey
categories: [Digital Pathology]
tags: [segmentation, architectures]
header:
  teaser: posts/demo-survey/thumbnail.svg
question: Pe ce idei se bazează majoritatea modelelor de segmentare pentru lamele de patologie?
papers:
  - title: "U-Net: Convolutional Networks for Biomedical Image Segmentation"
    authors: Ronneberger O., Fischer P., Brox T.
    year: 2015
    venue: MICCAI
    doi: 10.1007/978-3-319-24574-4_28
    note: Un encoder și un decoder legate prin conexiuni skip, forma majorității rețelelor de segmentare de atunci.
  - title: "Deep Residual Learning for Image Recognition"
    authors: He K., Zhang X., Ren S., Sun J.
    year: 2016
    venue: CVPR
    doi: 10.1109/CVPR.2016.90
    note: Conexiunile reziduale fac antrenabile encoderele foarte adânci; ResNet a devenit o coloană vertebrală standard.
  - title: "An Image is Worth 16x16 Words: Transformers for Image Recognition at Scale"
    authors: Dosovitskiy A., Beyer L., Kolesnikov A., et al.
    year: 2021
    venue: ICLR
    url: https://arxiv.org/abs/2010.11929
    note: Vision Transformers, arhitectura majorității modelelor fundaționale recente din patologie.
---

<div class="notice--warning" markdown="1">
**Demo.** Text de umplutură, ca să se vadă cum arată o sinteză: întrebarea, o sinteză scurtă și articolele listate
mai jos, cu linkurile lor.
</div>

<div class="notice--info" markdown="1">
**Pe scurt**

- Majoritatea modelelor de segmentare pentru lame sunt un encoder care înțelege țesutul și un decoder care desenează masca.
- Encoderul e adesea o rețea reziduală sau un vision transformer, acesta din urmă în majoritatea modelelor fundaționale din patologie.
- Conexiunile skip duc detaliile fine din encoder în decoder.
</div>

## Forma comună

U-Net a stabilit forma: un encoder care comprimă imaginea în trăsături, un decoder care le extinde înapoi într-o
mască și conexiuni skip între cele două, ca marginile să nu se piardă.

## Ce e în encoder

Rețelele reziduale au făcut antrenabile encoderele adânci și sunt încă o alegere obișnuită. Vision transformers
privesc toată imaginea deodată; majoritatea modelelor fundaționale recente din patologie sunt vision transformers
preantrenați pe colecții mari de lame.

> De reținut: când întâlnești un model nou de segmentare, caută encoderul, decoderul și conexiunile skip.
