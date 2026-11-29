---
title: How a computer stores sound
part: "Part 1 · Basics"
description: Sampling rate, bit depth and the files you will meet.
---

<div class="notice--warning" markdown="1">
**Demo.** Placeholder text, to show how a part looks.
</div>

## Sampling

A computer cannot store a continuous wave, so it measures it at regular moments. The number of measurements per
second is the **sampling rate**. To keep a frequency, you need to sample more than twice as fast as it (the
Nyquist limit). Music on a CD uses 44,100 samples per second; speech models often use 16,000.

## Bit depth

Each sample is stored as a number with a fixed precision, the **bit depth**. With 16 bits, every sample is one of
65,536 levels, enough for most uses.

## Reading a file

In Python, one line gives you the samples as an array and the sampling rate:

```python
import soundfile as sf

samples, sample_rate = sf.read("speech.wav")
print(samples.shape, sample_rate)
```

From here on, audio is just an array of numbers, and the next part looks at one.
