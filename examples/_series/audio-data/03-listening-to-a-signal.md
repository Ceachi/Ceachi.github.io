---
title: "Listening to a signal"
part: "Part 2 · Working with signals"
description: "Make a tone, plot it and play it in a notebook."
notebook: examples/notebooks/audio-data/listening-to-a-signal.ipynb
colab: https://colab.research.google.com/github/Ceachi/Ceachi.github.io/blob/main/examples/notebooks/audio-data/listening-to-a-signal.ipynb
---

{% include custom/notebook-badges.html %}

{% raw %}
<div class="notice--warning" markdown="1">
**Demo.** Placeholder notebook, to show how a part made from a Jupyter notebook looks.
</div>

We make a short tone, look at it, and listen to it, all in a few lines of Python.

## Make a tone

One second of a 440 Hz tone (the note A) that fades out, sampled 8,000 times per second.

```python
import numpy as np

sr = 8000                                      # samples per second
t = np.arange(sr) / sr                         # one second
signal = np.sin(2 * np.pi * 440 * t) * np.exp(-3 * t)
print(f"{len(signal)} samples, {len(signal) / sr:.1f} s")
```

<div class="nb-output" markdown="1">

```text
8000 samples, 1.0 s
```

</div>

## Look at it

The first 20 milliseconds: about nine periods of the wave.

```python
import matplotlib.pyplot as plt
%config InlineBackend.figure_format = 'svg'

plt.figure(figsize=(6, 2))
plt.plot(t[:160] * 1000, signal[:160])
plt.xlabel("time (ms)"); plt.ylabel("amplitude")
plt.show()
```

<div class="nb-output" markdown="1">

![Output of cell 5](/images/posts/audio-data/listening-to-a-signal/cell-5-1.svg)

</div>

## Listen to it

The notebook can play the array directly; on this page it is a normal audio player.

```python
from IPython.display import Audio

Audio(signal, rate=sr)
```

<div class="nb-output">

<audio controls preload="none" src="/images/posts/audio-data/listening-to-a-signal/cell-7-1.wav"></audio>

</div>
{% endraw %}
