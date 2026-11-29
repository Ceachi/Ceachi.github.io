---
title: "Demo survey: the building blocks behind segmentation models in pathology"
date: 2026-11-25 10:00:00+0200
excerpt: "Demo survey: three papers whose ideas show up in most segmentation models used on pathology slides."
ref: demo-survey-segmentation-building-blocks
kind: survey
categories: [Digital Pathology]
tags: [segmentation, architectures]
header:
  teaser: posts/demo-survey/thumbnail.svg
question: Which ideas do most segmentation models for pathology slides build on?
papers:
  - title: "U-Net: Convolutional Networks for Biomedical Image Segmentation"
    authors: Ronneberger O., Fischer P., Brox T.
    year: 2015
    venue: MICCAI
    doi: 10.1007/978-3-319-24574-4_28
    note: An encoder and a decoder joined by skip connections, the shape of most segmentation networks since.
  - title: "Deep Residual Learning for Image Recognition"
    authors: He K., Zhang X., Ren S., Sun J.
    year: 2016
    venue: CVPR
    doi: 10.1109/CVPR.2016.90
    note: Residual connections make very deep encoders trainable; ResNets became a default backbone.
  - title: "An Image is Worth 16x16 Words: Transformers for Image Recognition at Scale"
    authors: Dosovitskiy A., Beyer L., Kolesnikov A., et al.
    year: 2021
    venue: ICLR
    url: https://arxiv.org/abs/2010.11929
    note: Vision Transformers, the architecture behind most recent pathology foundation models.
---

<div class="notice--warning" markdown="1">
**Demo.** Placeholder text, to show how a survey looks: the question, a short synthesis, and the papers listed
below with their links.
</div>

<div class="notice--info" markdown="1">
**In short**

- Most segmentation models for slides are an encoder that understands the tissue and a decoder that draws the mask.
- The encoder is often a residual network or a vision transformer, the latter in most pathology foundation models.
- Skip connections carry fine detail from the encoder to the decoder.
</div>

## The common shape

U-Net set the shape: an encoder that shrinks the image into features, a decoder that grows them back into a mask,
and skip connections between the two so that edges are not lost.

## What goes inside the encoder

Residual networks made deep encoders trainable and are still a common choice. Vision transformers look at the whole
image at once; most recent pathology foundation models are vision transformers pretrained on large collections of
slides.

> The takeaway: when you meet a new segmentation model, look for the encoder, the decoder and the skips.
