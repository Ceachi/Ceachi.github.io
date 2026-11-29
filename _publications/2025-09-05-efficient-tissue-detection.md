---
title: "Efficient Tissue Detection in Whole-Slide Images Using Classical and Hybrid Methods: Benchmark on TCGA Cancer Cohorts"
collection: publications
category: manuscripts
permalink: /publication/2025-09-05-efficient-tissue-detection
date: 2025-09-05
venue: "Cancers"
badge: "Cancers"
authors: "**Ceachi B.**, Muresan F., Trăscău M., Florea A.M."
excerpt: "An annotation-free tissue detector for whole-slide images that runs on a CPU and nearly matches a supervised UNet++ at 12× the speed."
header:
  teaser: publications/tissue-detection.jpg
doi: "10.3390/cancers17172918"
paperurl: "https://www.mdpi.com/2072-6694/17/17/2918/pdf"
code: "https://github.com/aimas-upb/efficient-tissue-detection-wsi"
bibtexurl: "/files/bibtex/ceachi2025tissue.bib"
citation: "Ceachi B., Muresan F., Trăscău M., Florea A.M. Efficient Tissue Detection in Whole-Slide Images Using Classical and Hybrid Methods: Benchmark on TCGA Cancer Cohorts. <i>Cancers</i> 17(17):2918, 2025."
abstract: |
  **Background:** Whole-slide images (WSIs) are crucial in pathology for digitizing tissue slides, enabling pathologists and AI models to analyze cancer patterns at gigapixel scale. However, their large size incorporates artifacts and non-tissue regions that slow AI processing, consume resources, and introduce errors like false positives. Tissue detection serves as the essential first step in WSI pipelines to focus on relevant areas, but deep learning detection methods require extensive manual annotations.

  **Methods:** This study benchmarks four thumbnail-level tissue detection methods—Otsu’s thresholding, K-Means clustering, our novel annotation-free Double-Pass hybrid, and GrandQC’s UNet++ on 3322 TCGA WSIs from nine cancer cohorts, evaluating accuracy, speed, and efficiency.

  **Results:** Double-Pass achieved an mIoU of 0.826—very close to the deep learning GrandQC model’s 0.871—while processing slides on a CPU in just 0.203 s per slide, markedly faster than GrandQC’s 2.431 s per slide on the same hardware. As an annotation-free, CPU-optimized method, it therefore enables efficient, scalable thumbnail-level tissue detection on standard workstations.

  **Conclusions:** The scalable, annotation-free Double-Pass pipeline reduces computational bottlenecks and facilitates high-throughput WSI preprocessing, enabling faster and more cost-effective integration of AI into clinical pathology and research workflows. Comparing Double-Pass against established methods, this benchmark demonstrates its novelty as a fast, robust and annotation-free alternative to supervised methods.
---
