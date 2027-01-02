#!/usr/bin/env python3
"""Nobody can hear while working on this, so: measure and look.

    python3 tools/look_at_sounds.py                     a table of all sounds
    python3 tools/look_at_sounds.py fire_ ice_          only those that start like this
    python3 tools/look_at_sounds.py --sheet=/tmp/a.png fire_     and a picture of them
    python3 tools/look_at_sounds.py --mix=/tmp/f.wav --sheet=/tmp/m.png     a recording of the game

The table: seconds, peak (dB), loudest fifth of a second as an ear weighs it (dB),
the same against the plan in build_sounds.py, where the middle of the spectrum lies
(Hz), slope (dB per octave from 100 Hz to 8 kHz), share of the energy from 2.5 to 5
kHz and below 80 Hz (%), time to the loudest moment and to 20 dB below it (ms), and
what is wrong: an offset, a click at the start, at the end or where a loop closes.
"""
import glob
import os
import re
import sys

import numpy as np
from scipy.io import wavfile

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_sounds as made

AUDIO = made.OUT


def read(file):
	rate, x = wavfile.read(file)
	return rate, x.astype(float) / np.iinfo(x.dtype).max


def one(x):
	return x if x.ndim == 1 else x.mean(axis=1)


def spectrum(x, rate):
	size = min(8192, len(x))
	step = max(1, size // 2)
	win = np.hanning(size)
	p = np.mean([np.abs(np.fft.rfft(x[i:i + size] * win)) ** 2 for i in range(0, max(1, len(x) - size + 1), step)], axis=0)
	return np.fft.rfftfreq(size, 1 / rate), p


def slope(x, rate):
	"""dB per octave of the energy in third-octave bands, per hertz."""
	f, p = spectrum(x, rate)
	mids = 100 * 2 ** (np.arange(0, 19) / 3)
	mids = mids[mids < rate * 0.4]
	lv = [10 * np.log10(p[(f >= m / 1.13) & (f < m * 1.13)].mean() + 1e-16) for m in mids]
	return np.polyfit(np.log2(mids), lv, 1)[0]


def envelope(x, rate, w=0.005):
	k = max(1, int(rate * w))
	return np.sqrt(np.convolve(x * x, np.ones(k) / k, "same"))


def measure(name, x, rate, loop):
	x = one(x)
	f, p = spectrum(x, rate)
	e = envelope(x, rate)
	top = int(e.argmax())
	below = np.nonzero(e[top:] < e[top] * 0.1)[0]
	wrong = []
	if abs(x.mean()) > 0.002:
		wrong.append("offset")
	jump = np.abs(np.diff(x))
	usual = np.percentile(jump, 99.5) + 1e-5
	if loop:
		if abs(x[0] - x[-1]) > 1.6 * usual:
			wrong.append("seam")
		edge = int(rate * 0.05)
		parts = 20 * np.log10(np.sqrt(np.mean(x[:len(x) // edge * edge].reshape(-1, edge) ** 2, axis=1)) + 1e-9)
		if abs(parts[0] - parts[-1]) > max(3, np.percentile(np.abs(np.diff(parts)), 97)):
			wrong.append("step at the seam")
	else:
		if abs(x[0]) > 0.003:
			wrong.append("click at the start")
		if np.abs(x[-20:]).max() > 0.002:
			wrong.append("click at the end")
	if np.abs(x).max() > 0.995:
		wrong.append("clips")
	return dict(name=name, long=len(x) / rate, peak=20 * np.log10(np.abs(x).max() + 1e-9), loud=made.loudness(x, rate), centre=(f * p).sum() / p.sum(), slope=slope(x, rate),
		sharp=100 * made.share(x, 2500, 5000, rate), deep=100 * made.share(x, 0, 80, rate), up=1000 * top / rate, down=1000 * (below[0] if len(below) else len(x) - top) / rate, wrong=", ".join(wrong))


def family(name):
	return re.sub(r"_\d$", "", name)


def sheet(items, file):
	"""Spectrogram and envelope of each, all on the same scales so they can be compared."""
	import matplotlib
	matplotlib.use("Agg")
	import matplotlib.pyplot as plt
	columns = 1 if len(items) == 1 else min(4, len(items))
	rows = -(-len(items) // columns)
	fig, axes = plt.subplots(rows * 2, columns, figsize=(5.2 * columns if len(items) > 1 else 18, 3.3 * rows if len(items) > 1 else 8), squeeze=False, gridspec_kw=dict(height_ratios=[3, 1] * rows, hspace=0.35, wspace=0.12))
	for ax in axes.flat:
		ax.axis("off")
	for i, (name, x, rate) in enumerate(items):
		x = one(x)
		top, under = axes[i // columns * 2][i % columns], axes[i // columns * 2 + 1][i % columns]
		size = 2048 if len(x) > rate * 0.4 else 1024
		hop = max(64, len(x) // 900)
		padded = np.concatenate([np.zeros(size // 2), x, np.zeros(size)])
		at = np.arange(0, len(x), hop)
		s = np.abs(np.fft.rfft(padded[at[:, None] + np.arange(size)] * np.hanning(size), axis=1)).T / size * 4
		f = np.fft.rfftfreq(size, 1 / rate)
		top.axis("on")
		top.pcolormesh(at / rate, f[1:], 20 * np.log10(s[1:] + 1e-7), vmin=-95, vmax=-20, cmap="magma", shading="auto", rasterized=True)
		top.set_yscale("log")
		top.set_ylim(30, 16000)
		top.set_yticks([50, 100, 200, 500, 1000, 2500, 5000, 10000], ["50", "100", "200", "500", "1k", "2.5k", "5k", "10k"], fontsize=7)
		top.axhspan(2500, 5000, color="white", alpha=0.07)
		top.set_title(name, fontsize=9)
		top.tick_params(labelsize=7)
		under.axis("on")
		under.plot(np.arange(len(x)) / rate, 20 * np.log10(envelope(x, rate, 0.01) + 1e-6), lw=0.8)
		under.set_ylim(-80, 0)
		under.set_xlim(0, len(x) / rate)
		under.grid(alpha=0.3)
		under.tick_params(labelsize=6)
	fig.savefig(file, dpi=70, bbox_inches="tight")
	print("picture:", file)


def mix_report(file):
	"""A recording of the game: how loud it is and how much it moves."""
	rate, x = read(file)
	top = np.abs(x).max()
	m = one(x)
	w = int(rate * 0.4)
	k = made.ear(m, rate) ** 2
	parts = np.array([-0.691 + 10 * np.log10(k[i:i + w].mean() + 1e-12) for i in range(0, len(k) - w, w // 4)])
	loud = parts[parts > -70]
	gated = loud[loud > 10 * np.log10(np.mean(10 ** (loud / 10))) - 10]
	print("%s: %.1f s, peak %.1f dB, loudness %.1f (all of it, gated), quiet moments %.1f, loud moments %.1f, loudest %.1f" % (os.path.basename(os.path.dirname(file)) or file, len(m) / rate, 20 * np.log10(top), 10 * np.log10(np.mean(10 ** (gated / 10))), np.percentile(parts, 10), np.percentile(parts, 95), parts.max()))
	f, p = spectrum(m, rate)
	print("   slope %.1f dB per octave, 2.5 to 5 kHz %.1f%%, below 80 Hz %.1f%%" % (slope(m, rate), 100 * made.share(m, 2500, 5000, rate), 100 * made.share(m, 0, 80, rate)))
	return rate, x


def main():
	args = sys.argv[1:]
	picture = next((a.split("=", 1)[1] for a in args if a.startswith("--sheet=")), None)
	recording = [a.split("=", 1)[1] for a in args if a.startswith("--mix=")]
	wanted = [a for a in args if not a.startswith("--")]
	if recording:
		items = []
		for file in recording:
			rate, x = mix_report(file)
			items.append((os.path.basename(os.path.dirname(file)) or file, x, rate))
		if picture:
			sheet(items, picture)
		return
	items = []
	print("%-18s %5s %6s %6s %5s %6s %6s %6s %6s %5s %6s" % ("", "long", "peak", "loud", "plan", "centre", "slope", "sharp", "deep", "up", "down"))
	for file in sorted(glob.glob(os.path.join(AUDIO, "*.wav"))):
		name = os.path.basename(file)[:-4]
		if wanted and not any(name.startswith(w) for w in wanted):
			continue
		rate, x = read(file)
		items.append((name, x, rate))
		m = measure(name, x, rate, family(name) in made.LOOPS)
		plan = made.LOUD.get(family(name))
		print("%-18s %5.2f %6.1f %6.1f %5s %6.0f %6.1f %5.1f%% %5.1f%% %5.0f %6.0f  %s" % (name, m["long"], m["peak"], m["loud"], "?" if plan is None else "%+.1f" % (m["loud"] - plan), m["centre"], m["slope"], m["sharp"], m["deep"], m["up"], m["down"], m["wrong"]))
	print("%d files, %.1f MB" % (len(items), sum(os.path.getsize(f) for f in glob.glob(os.path.join(AUDIO, "*.wav"))) / 1e6))
	if picture:
		sheet(items, picture)


if __name__ == "__main__":
	main()
