#!/usr/bin/env python3
"""Makes every sound of the game from scratch, so there is nothing to license.

    python3 tools/build_sounds.py                 all of them (about two minutes)
    python3 tools/build_sounds.py fire_ word_     only those that start like this
    python3 tools/look_at_sounds.py fire_         then measure and look at them

One world: an old stone hall at night. Everything is tuned to D Dorian (D E F G A
B C), so words said after each other become a phrase and the impact brings it home
to D. docs/sound.md says why each family sounds as it does.

Every sound has its own random numbers, seeded with its name: changing one never
changes another, and the same script always makes the same files.
"""
import os
import sys
import zlib
from multiprocessing import Pool

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, lfilter, resample_poly, sosfilt

R = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
D4 = 293.665

# How loud each sound is made: the loudest fifth of a second, weighted like an ear
# (K weighting, dB below full scale). The game only changes it for distance, size
# and who did it. Quiet and often at the top, rare and huge at the bottom.
LOUD = {
	"hall": -43, "hum": -37, "tense": -32, "howl": -23, "beam": -28, "spirit": -37,
	"bed_fire": -32, "bed_ice": -34, "bed_bolt": -33, "bed_water": -32,
	"chill_done": -29, "land": -32, "too_small": -30, "sear": -30, "hands_cool": -29, "drip": -27, "boil": -27,
	"word_gather": -21, "word_chill": -24, "word_shell": -20.5, "word_pierce": -21.5, "word_split": -20.5, "word_push": -20.5, "word_pull": -20.5,
	"word_spin": -21, "word_root": -19.5, "word_kindle": -19.5, "word_freeze": -20.5, "word_charge": -20,
	"gather_thin": -24, "gather_none": -21,
	"fizzle": -25, "quench": -23, "ignite": -22, "freeze_over": -22, "swallowed": -23, "shaken": -22, "shell_crack": -22, "strike": -19.5,
	"dash": -21, "start_word": -21, "word_made": -19.5,
	"release_small": -20, "release_mid": -17.5, "release_great": -13.5, "foe_great": -15.5, "pass": -17, "planted": -18, "risen": -14.5,
	"shield_raise": -18, "shield_draw": -18, "shield_mend": -19.5, "shield_lower": -24, "shield_hit": -15, "shield_break": -12, "clash": -14,
	"hurt_small": -18, "hurt_mid": -14, "hurt_great": -11.5, "burst": -11.5,
	"raw": -19,
	"fire_small": -17, "fire_mid": -12.5, "fire_great": -9,
	"ice_small": -18.5, "ice_mid": -13.5, "ice_great": -10.5,
	"bolt_tiny": -26, "bolt_small": -18.5, "bolt_mid": -13.5, "bolt_great": -9.5,
	"steam_small": -21, "steam_mid": -14.5, "steam_great": -11,
	"water_small": -20, "water_mid": -14.5, "water_great": -11,
	"plasma_mid": -12, "plasma_great": -9,
	"count": -18, "fight": -12.5, "round_won": -13.5, "round_lost": -14.5,
}


# --- time, pitch, curves ---------------------------------------------------

def secs(d):
	return int(R * d)


def clock(n):
	return np.arange(n) / R


def hz(steps):
	"""Half tones above the D over middle C."""
	return D4 * 2.0 ** (steps / 12.0)


def rise(t, a):
	"""0 to 1 within a seconds, round at both ends."""
	return 0.5 - 0.5 * np.cos(np.pi * np.clip(t / a, 0, 1))


def dying(t, a, tau):
	return rise(t, a) * np.exp(-np.maximum(0, t - a) / tau)


def hump(t, top, width_before, width_after):
	"""Swells to 1 at `top` and sinks again. Zero at the ends."""
	w = np.where(t < top, width_before, width_after)
	return np.cos(np.pi / 2 * np.clip((t - top) / w, -1, 1)) ** 2


def wander(n, rate, rng):
	"""A slow random curve round 0, about 1 high. Its ends join."""
	spec = np.fft.rfft(rng.standard_normal(n))
	f = np.fft.rfftfreq(n, 1 / R)
	spec *= np.exp(-(f / rate) ** 2)
	spec[0] = 0
	x = np.fft.irfft(spec, n)
	return x / (x.std() + 1e-12)


# --- colour ----------------------------------------------------------------

def band(lo, hi, tilt=0.0, steep=2):
	"""A curve over frequency: what is between lo and hi, with so many dB per octave."""
	def curve(f):
		f = np.maximum(f, 1.0)
		return (f / np.sqrt(lo * hi)) ** (tilt / 6.02) / np.sqrt(1 + (lo / f) ** (2 * steep)) / np.sqrt(1 + (f / hi) ** (2 * steep))
	return curve


def peak(f, middle, octaves):
	return np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / middle) / octaves) ** 2)


def tint(x, curve, joins=False):
	n = len(x)
	m = n if joins else n + 4096
	return np.fft.irfft(np.fft.rfft(x, m) * curve(np.fft.rfftfreq(m, 1 / R)), m)[:n]


def air(n, rng, curve, joins=False):
	return tint(rng.standard_normal(n), curve, joins)


def moving(x, gain, size=1024, joins=False):
	"""A filter that changes over time. gain(t, f) gets a row of times and a column
	of frequencies."""
	hop = size // 4
	n = len(x)
	if joins:
		pad = size * 2
		src = np.concatenate([x[-pad:], x, x[:pad]])
	else:
		pad = size
		src = np.concatenate([np.zeros(pad), x, np.zeros(pad + size)])
	frames = (len(src) - size) // hop + 1
	at = np.arange(frames) * hop
	win = np.hanning(size + 1)[:-1]
	pieces = src[at[:, None] + np.arange(size)] * win
	t = (at + size / 2 - pad) / R
	if joins:
		t = np.mod(t, n / R)
	f = np.fft.rfftfreq(size, 1 / R)
	spec = np.fft.rfft(pieces, axis=1) * gain(t[None, :], f[:, None]).T
	back = np.fft.irfft(spec, size, axis=1) * win
	out = np.zeros(len(src))
	for i in range(frames):
		out[at[i]:at[i] + size] += back[i]
	return out[pad:pad + n] / 1.5


def low(x, f, o=2):
	return sosfilt(butter(o, f / (R / 2), output="sos"), x)


def high(x, f, o=2):
	return sosfilt(butter(o, f / (R / 2), "high", output="sos"), x)


def warm(x, drive):
	"""Soft saturation. Gives low notes the overtones that small speakers need."""
	up = resample_poly(np.concatenate([x, np.zeros(64)]), 2, 1)
	return resample_poly(np.tanh(up * drive) / np.tanh(drive), 1, 2)[:len(x)]


def at(x, db):
	"""Scales a layer: its loudest twentieth of a second gets this level."""
	w = secs(0.05)
	p = np.convolve(x * x, np.ones(w) / w, "same") if len(x) > w else np.array([np.mean(x * x)])
	return x * 10 ** (db / 20) / (np.sqrt(p.max()) + 1e-12)


def mix(n, *layers):
	"""Adds layers of the form x or (x, start in seconds)."""
	out = np.zeros(n)
	for layer in layers:
		x, start = layer if isinstance(layer, tuple) else (layer, 0.0)
		i = secs(start)
		k = min(len(x), n - i)
		if k > 0:
			out[i:i + k] += x[:k]
	return out


# --- instruments -----------------------------------------------------------

def modes(f, partials, n, rng, beat=0.0012, attack=0.002):
	"""Something struck: each partial is (ratio, level, seconds to die away), twice and
	slightly apart, so that it shimmers. f may be a curve."""
	t = clock(n)
	turn = np.cumsum(np.broadcast_to(f, n)) / R
	out = np.zeros(n)
	for ratio, level, tau in partials:
		if np.max(f) * ratio > 15000:
			continue
		e = level * np.exp(-t / tau)
		b = beat * rng.uniform(0.4, 1.0)
		out += e * (np.sin(2 * np.pi * ratio * (1 - b) * turn) + 0.7 * np.sin(2 * np.pi * ratio * (1 + b) * turn))
	return out * rise(t, attack)


GLASS = [(1, 1, 1.0), (2.32, 0.55, 0.62), (4.25, 0.28, 0.40), (6.63, 0.12, 0.24), (9.38, 0.05, 0.15)]
BOWL = [(1, 1, 1.0), (2.76, 0.5, 0.7), (5.18, 0.22, 0.42), (8.2, 0.08, 0.25)]
# A church bell: hum, prime, minor third, fifth, octave. The third makes it D minor.
BELL = [(0.5, 0.55, 1.5), (1, 0.9, 1.0), (1.189, 0.55, 0.85), (1.498, 0.32, 0.6), (2, 0.8, 0.7), (2.51, 0.2, 0.4), (3.01, 0.22, 0.32), (4.1, 0.12, 0.22), (5.4, 0.06, 0.15)]
WOOD = [(1, 1, 1.0), (3.93, 0.35, 0.35), (9.2, 0.10, 0.18)]
DRUM = [(1, 1, 1.0), (1.593, 0.55, 0.55), (2.136, 0.35, 0.4), (2.296, 0.28, 0.35), (2.917, 0.18, 0.28)]


def lasting(partials, tau, bright=1.0):
	"""The same body with another length and brightness."""
	return [(r, a * bright ** i, d * tau) for i, (r, a, d) in enumerate(partials)]


def pluck(f, n, rng, bright=0.5, tau=0.4):
	"""A string: a burst of noise goes round a loop that loses its highs."""
	period = R / f - 1.0
	k = int(period)
	part = period - k
	keep = 10 ** (-3 * (1 / f) / (tau * 6.9 / 2.3))      # so that it dies away with tau
	b = 0.5 * (1 - bright) * 0.5
	loop = np.convolve([b, 1 - 2 * b, b], [1 - part, part]) * keep
	a = np.zeros(k + 4)
	a[0] = 1
	a[k:k + 4] -= loop
	burst = np.zeros(n)
	m = int(period) + 1
	x = rng.standard_normal(m)
	x = lfilter([1 - (1 - bright) * 0.85], [1, -(1 - bright) * 0.85], x)
	x -= x.mean()
	burst[:m] = x * np.hanning(m + 2)[1:-1] ** 0.3
	pick = int(m * 0.21) + 1                              # picked near one end: thins some overtones
	burst[pick:] -= 0.7 * burst[:-pick]
	y = low(lfilter([1], a, burst), 900 + 2600 * bright, 1)
	return y / (np.abs(y).max() + 1e-9)


VOWELS = {
	"ah": [(700, 0.20, 1.0), (1090, 0.16, 0.55), (2500, 0.13, 0.12)],
	"oh": [(480, 0.22, 1.0), (850, 0.17, 0.45), (2400, 0.13, 0.05)],
	"oo": [(320, 0.26, 1.0), (760, 0.18, 0.22), (2300, 0.13, 0.02)],
}


def throat(f, vowel):
	return 0.05 + sum(a * peak(f, m, w) for m, w, a in VOWELS[vowel])


def choir(notes, n, rng, vowel="ah", people=3, joins=False, breath=0.12):
	"""Voices: every one a little off, with its own vibrato, through the shape of a mouth."""
	t = clock(n)
	out = np.zeros(n)
	for f0 in notes:
		for p in range(people):
			f = f0 * 2 ** (rng.normal(0, 6) / 1200)
			speed = rng.uniform(4.6, 5.8)
			if joins:                                      # whole turns only, so that the ends meet
				f = round(f * n / R) * R / n
				speed = round(speed * n / R) * R / n
			depth = rng.uniform(0.0016, 0.0042)
			bend = depth * np.sin(2 * np.pi * speed * t + rng.uniform(0, 6.28)) * (1 if joins else rise(t, 0.7))
			if joins:
				bend -= bend.mean()
			phase = 2 * np.pi * np.cumsum(f * (1 + bend)) / R + rng.uniform(0, 6.28)
			c = 2 * np.cos(phase)
			before, now = np.zeros(n), np.sin(phase)
			voice = np.zeros(n)
			for h in range(1, int(min(4200 / f, 40)) + 1):
				voice += now * throat(np.array(h * f), vowel) * h ** -0.75
				before, now = now, c * now - before
			out += voice
	out /= np.sqrt((out ** 2).mean()) + 1e-9
	hush = air(n, rng, lambda f: throat(f, vowel) * band(200, 3000, -3)(f), joins)
	return out + breath * hush / (hush.std() + 1e-9)


def boom(n, f0, f1, fall, tau, attack=0.003, drive=1.6):
	"""The weight below: a drop in pitch that lands on a note."""
	t = clock(n)
	f = f1 + (f0 - f1) * np.exp(-t / fall)
	x = np.sin(2 * np.pi * np.cumsum(f) / R) * dying(t, attack, tau)
	return warm(x, drive)


def snap(n, rng, d=0.0025, lo=250, hi=5000, tilt=-3):
	"""What makes it hit."""
	t = clock(n)
	return air(n, rng, band(lo, hi, tilt)) * np.exp(-t / d) * rise(t, 0.0004)


def scatter(n, times, grain, joins=False):
	"""Puts small sounds at many moments. grain(i) makes one."""
	out = np.zeros(n)
	for i, s in enumerate(times):
		g = grain(i)
		k = int(s * R)
		if joins:
			np.add.at(out, (k + np.arange(len(g))) % n, g)
		elif k < n:
			m = min(len(g), n - k)
			out[k:k + m] += g[:m]
	return out


def moments(rng, rate, until, thins=0.0):
	"""Random moments, `rate` a second at first, thinning out."""
	out = []
	s = 0.0
	while True:
		now = rate * np.exp(-s / thins) if thins > 0 else rate
		if now < 0.4:
			return out
		s += rng.exponential(1 / now)
		if s >= until:
			return out
		out.append(s)


def embers(n, rng, rate, until, thins=0.0, f=(500, 2400), joins=False):
	"""Crackling: tiny hollow snaps, few of them loud."""
	def grain(_i):
		m = secs(0.018)
		t = clock(m)
		f0 = f[0] * (f[1] / f[0]) ** rng.random()
		tau = rng.uniform(0.0008, 0.0035)
		x = np.sin(2 * np.pi * f0 * t + rng.uniform(0, 1)) + 0.7 * rng.standard_normal(m)
		return low(x * np.exp(-t / tau) * rise(t, 0.0003), 5200) * rng.pareto(2.2) * 0.4
	x = np.tanh(0.8 * scatter(n, moments(rng, rate, until, thins), grain, joins))
	return x * np.exp(-clock(n) / (thins * 1.6)) if thins > 0 else x


def roar(n, rng, shape, rough=0.45, joins=False):
	"""Fire that moves air. shape(t) gives how open it is, from 0 to 1."""
	x = rng.standard_normal(n)
	def gain(t, f):
		o = shape(t)
		cut = 170 * 2 ** (3.4 * o)
		return (f / 200 + 0.15) ** -0.55 / (1 + (f / cut) ** 3) * (1 - np.exp(-(f / 55) ** 2)) * (1 + 1.3 * peak(f, 130 + 90 * o, 0.3) + 0.9 * peak(f, 420 + 300 * o, 0.28))
	y = moving(x, gain, 2048, joins)
	flutter = np.exp(rough * wander(n, 11, rng) + 0.3 * wander(n, 34, rng))
	return y * flutter


def lake(rng, f0=3400, f1=190, d=0.35):
	"""A crack running through ice: the high part arrives first."""
	n = secs(d)
	t = clock(n)
	f = f1 + (f0 - f1) / (1 + t / 0.011) ** 1.6
	return np.sin(2 * np.pi * np.cumsum(f) / R) * dying(t, 0.001, d * 0.22)


def glitter(n, rng, rate, until, thins, notes, tau=(0.08, 0.35), joins=False):
	"""Splinters that ring, each on a note of the scale."""
	def grain(_i):
		f = hz(rng.choice(notes)) * rng.uniform(0.996, 1.004)
		d = rng.uniform(*tau)
		m = secs(min(d * 5, 1.6))
		return modes(f, [(1, 1, d), (2.32, 0.3, d * 0.5), (4.25, 0.1, d * 0.3)], m, rng, attack=0.0015) * rng.uniform(0.15, 1.0) ** 1.6 * (hz(24) / f) ** 0.9
	return scatter(n, moments(rng, rate, until, thins), grain, joins)


def tearing(n, rng, tau, dense=900, f=(300, 4200)):
	"""Electricity: a rain of short sparks that come in clumps."""
	t = clock(n)
	clumps = np.exp(1.1 * wander(n, 45, rng))
	hits = (rng.random(n) < dense / R * clumps * np.exp(-t / tau)) * rng.standard_normal(n) * (0.4 + rng.random(n) ** 3 * 3)
	x = tint(hits, band(f[0], f[1], -3.5, 2))
	return x


def buzz(n, rng, f, tau, index=5.0, jump=0.35):
	"""Electricity with a note in it: one wave shaking another, hopping about."""
	t = clock(n)
	hop = np.repeat(rng.uniform(1 - jump, 1 + jump, n // 380 + 1), 380)[:n]
	hop = low(hop - 1, 400) + 1
	c = 2 * np.pi * np.cumsum(f * (1 + 0.02 * (hop - 1))) / R
	return np.sin(c + index * np.exp(-t / tau) * hop * np.sin(c * 0.5 + 0.6 * np.sin(c * 3.01))) * np.exp(-t / tau)


def thunder(n, rng, start, tau, lumps=9):
	"""Rolls: many slow blows that arrive one after another."""
	t = clock(n)
	e = np.zeros(n)
	for i in range(lumps):
		s = start + min(rng.exponential(tau * 0.55), tau * 1.3)      # a late one would sound like a mistake
		w = rng.uniform(0.06, 0.24) * (1 + s)
		e += np.where(t > s, np.minimum(1, (t - s) / 0.02) * np.exp(-np.maximum(0, t - s) / w), 0) * np.exp(-s / tau) * rng.uniform(0.4, 1)
	x = rng.standard_normal(n)
	y = moving(x, lambda t, f: (f / 90 + 0.2) ** -0.9 / (1 + (f / (150 + 900 * np.exp(-t / (0.5 * tau)))) ** 3) * (1 - np.exp(-(f / 34) ** 2)), 4096)
	return y * e * np.exp(0.35 * wander(n, 16, rng))


def bubbles(n, rng, rate, until, thins=0.0, f=(260, 1300), joins=False):
	"""Water: each bubble is a small note that slides up as it closes."""
	def grain(_i):
		f0 = f[0] * (f[1] / f[0]) ** rng.random()
		tau = 9.0 / f0 + 0.008
		m = secs(tau * 6)
		t = clock(m)
		return np.sin(2 * np.pi * np.cumsum(f0 * (1 + 0.55 * t / (tau * 3))) / R) * dying(t, 0.002, tau) * rng.uniform(0.1, 1) ** 1.8 * (f[0] / f0) ** 0.3
	return scatter(n, moments(rng, rate, until, thins), grain, joins)


def gravel(n, rng, rate, until, thins=0.0):
	"""Small stones."""
	def grain(_i):
		m = secs(0.05)
		f0 = 260 * 6 ** rng.random()
		return modes(f0, [(1, 1, 0.007), (1.7, 0.7, 0.005), (2.9, 0.4, 0.003)], m, rng, attack=0.0006) * rng.uniform(0.1, 1) ** 2
	return scatter(n, moments(rng, rate, until, thins), grain)


def rush(n, rng, path, level, narrow=0.45, tilt=-3.0):
	"""Air that something goes through. path and level are curves over time."""
	return moving(rng.standard_normal(n), lambda t, f: (peak(f, path(t), narrow) + 0.25 * peak(f, path(t) * 2.1, narrow)) * (f / 500 + 0.05) ** (tilt / 6)) * level(clock(n))


# --- the hall --------------------------------------------------------------

def stone_hall(seconds=3.6, seed=7):
	"""What the hall answers to a clap: 26 by 48 metres and 17 high, stone and books.
	Lows stay for three seconds, highs for less than one."""
	rng = np.random.default_rng(seed)
	n = secs(seconds)
	t = clock(n)
	out = np.zeros(n)
	for lo, hi, stays, level in [(70, 180, 2.6, 0.62), (180, 700, 2.7, 1.0), (700, 2200, 2.0, 0.85), (2200, 5000, 1.15, 0.6), (5000, 11000, 0.6, 0.35)]:
		x = tint(rng.standard_normal(n), band(lo, hi, 0, 3))       # levels are per hertz: the lowest stay out, or all is mud
		out += level * x * 10 ** (-3 * t / stays)
	out *= 1 - np.exp(-np.maximum(0, t - 0.018) / 0.030)
	for far in [8.6, 13.1, 17.4, 21.8, 26.0, 33.5, 39.2, 47.0]:      # the first walls that answer
		i = secs(far / 343)
		out[i:i + 60] += rng.choice([-1, 1]) * np.hanning(60) * 40 / far
	f = np.fft.rfftfreq(n, 1 / R)
	heard = np.abs(np.fft.rfft(out)) ** 2
	return out / np.sqrt(heard[(f > 200) & (f < 2000)].mean())


_HALL = None


def in_hall(x, wet, longest):
	global _HALL
	if _HALL is None:
		_HALL = stone_hall()
	n = secs(longest)
	y = np.zeros(n)
	k = min(len(x), n)
	y[:k] = x[:k]
	return y + wet * fftconvolve(x, _HALL)[:n] if wet > 0 else y


# --- measuring and finishing ----------------------------------------------

def ear(x, rate=R):
	"""K weighting, as loudness meters use it."""
	def biquad(f0, q, gain=None):
		k = np.tan(np.pi * f0 / rate)
		if gain is None:
			a0 = 1 + k / q + k * k
			return [1, -2, 1], [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]
		v = 10 ** (gain / 20)
		vb = v ** 0.4996667741545416
		a0 = 1 + k / q + k * k
		return [(v + vb * k / q + k * k) / a0, 2 * (k * k - v) / a0, (v - vb * k / q + k * k) / a0], [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]
	b, a = biquad(1681.974450955533, 0.7071752369554196, 3.999843853973347)
	y = lfilter(b, a, x)
	b, a = biquad(38.13547087602444, 0.5003270373238773)
	return lfilter(b, a, y)


def loudness(x, rate=R, window=0.2):
	"""Of the loudest fifth of a second."""
	y = ear(np.concatenate([x, np.zeros(int(rate * window))]), rate) ** 2
	w = int(rate * window)
	s = np.cumsum(np.concatenate([[0], y]))
	return -0.691 + 10 * np.log10(max((s[w:] - s[:-w]).max() / w, 1e-12))


def share(x, lo, hi, rate=R):
	spec = np.abs(np.fft.rfft(x)) ** 2
	f = np.fft.rfftfreq(len(x), 1 / rate)
	return spec[(f >= lo) & (f < hi)].sum() / spec.sum()


def mellow(x, most):
	"""Takes out harshness between 2.5 and 5 kHz until no more than this is left."""
	for _ in range(8):
		if share(x, 2500, 5000) <= most:
			break
		x = tint(x, lambda f: 1 - 0.28 * peak(f, 3600, 0.55))
	return x


def limit(x, top=0.90):
	"""Rounds off peaks and leaves the rest alone."""
	knee = top * 0.7
	a = np.abs(x)
	over = a > knee
	y = x.copy()
	y[over] = np.sign(x[over]) * (knee + (top - knee) * np.tanh((a[over] - knee) / (top - knee)))
	return y


CREST = 15.0        # dB. A small sound must not carry a needle that is as high as an explosion


def save(name, x, loud, rate=R, joins=False):
	x = np.asarray(x, float)
	if not joins:
		x = high(x - x[0], 24)
		quiet = np.convolve(np.abs(x), np.ones(882) / 882, "same")
		over = np.nonzero(quiet > quiet.max() * 10 ** (-46 / 20))[0]
		x = x[:min(len(x), over[-1] + secs(0.05))]             # nothing after it has died away
		k = min(secs(0.25), len(x) // 4)
		x[-k:] *= rise(clock(k)[::-1], k / R)
		x[:22] *= np.linspace(0, 1, 22)
	else:
		x = x - x.mean(axis=0)
	mono = x if x.ndim == 1 else x.mean(axis=1)
	for _ in range(4):
		x = limit(x * 10 ** ((loud - loudness(mono)) / 20), min(0.90, 10 ** ((loud + CREST) / 20)))
		mono = x if x.ndim == 1 else x.mean(axis=1)
	if rate != R:
		if joins:                                            # through its spectrum, so the ends still meet
			n = len(x)
			m = round(n * rate / R)
			x = np.fft.irfft(np.fft.rfft(x, axis=0)[:m // 2 + 1], m, axis=0) * m / n
		else:
			x = resample_poly(x, rate // 100, R // 100)
	wavfile.write(os.path.join(OUT, name + ".wav"), rate, (np.clip(x, -1, 1) * 32767).round().astype(np.int16))


# --- the twelve words ------------------------------------------------------
# Each is made three times, on D, G and the D above, so that the game can climb the
# scale without stretching a sound far.

STEPS = [0, 5, 12]


def word_gather(rng, v):
	"""A breath in, and a bowl that starts to sing."""
	n = secs(0.62)
	t = clock(n)
	f = hz(STEPS[v]) * 2 ** (-0.30 * np.exp(-t / 0.020))
	bowl = modes(f, [(1, 1, 0.17), (2.004, 0.34, 0.12), (3.01, 0.12, 0.07), (4.3, 0.05, 0.04)], n, rng, 0.002, 0.012)
	below = np.sin(np.pi * np.cumsum(f) / R) * dying(t, 0.012, 0.09)
	breath = rush(n, rng, lambda t: 330 * 2 ** (1.7 * np.clip(t / 0.13, 0, 1)), lambda t: hump(t, 0.085, 0.085, 0.12), 0.4)
	return mix(n, at(bowl, -6), at(below, -12), at(breath, -17))


def word_kindle(rng, v):
	"""A flame that catches with one soft breath, and a warm string. The crackling was
	annoying as often as this word is said, so there is next to none."""
	n = secs(0.75)
	t = clock(n)
	f = hz(STEPS[v] - 12)
	flame = roar(n, rng, lambda t: 0.62 * np.exp(-np.maximum(0, t - 0.04) / 0.18), 0.22) * dying(t, 0.045, 0.15)
	body = np.sin(2 * np.pi * np.cumsum(70 + 75 * np.exp(-t / 0.05)) / R) * dying(t, 0.008, 0.07)
	string = warm(pluck(f, n, rng, 0.45, 0.20) + 0.6 * pluck(f * 1.4983, n, rng, 0.4, 0.16), 1.5)
	return mix(n, at(flame, -6), at(body, -9), (at(string, -7), 0.012), at(low(embers(n, rng, 12, 0.4, 0.15), 1800), -31))


def word_freeze(rng, v):
	"""Glass, struck twice, and a little crack running off."""
	n = secs(0.95)
	f = hz(STEPS[v] + 12)
	one = modes(f, lasting(GLASS, 0.24, 0.8), n, rng)
	two = modes(f * 1.4983, lasting(GLASS, 0.17, 0.7), n, rng)
	cold = air(n, rng, band(900, 2600, -3)) * dying(clock(n), 0.02, 0.07)
	return mix(n, at(one, -7), (at(two, -11), 0.045), (at(lake(rng, 2600, 420, 0.16), -14), 0.01), at(cold, -21), at(glitter(n, rng, 26, 0.35, 0.16, [24, 27, 29, 31]), -19))


def word_charge(rng, v):
	"""A wire that is suddenly alive."""
	n = secs(0.55)
	t = clock(n)
	f = hz(STEPS[v] - 12) * (1 - 0.16 * np.exp(-t / 0.03))
	hum = buzz(n, rng, f, 0.11, 4.0) * rise(t, 0.004)
	gate = 0.35 + 0.65 * (np.sin(2 * np.pi * np.cumsum(24 + 60 * t) / R) > -0.1)
	hum = low(hum * low(gate, 300), 2400)
	above = modes(hz(STEPS[v]), [(1, 1, 0.13), (2.01, 0.4, 0.08), (3.02, 0.2, 0.05)], n, rng, 0.004, 0.006)
	return mix(n, at(hum, -7), at(above, -13), at(tearing(n, rng, 0.09, 420, (500, 3200)), -13), at(snap(n, rng, 0.002, 600, 3800), -13))


def word_chill(rng, v):
	"""A breath out. It lasts exactly as long as heat would be a shock: 0.17 seconds."""
	n = secs(0.22)
	t = clock(n)
	e = rise(t, 0.012) * (1 - 0.35 * t / 0.17) * (1 - rise(t - 0.150, 0.045))
	x = moving(rng.standard_normal(n), lambda t, f: (peak(f, 1500 * 2 ** (-6.5 * t), 0.5) + 0.4 * peak(f, 720, 0.4)) * (f / 800 + 0.1) ** -0.7, 512)
	tone = np.sin(2 * np.pi * np.cumsum(hz(12 + [0, 3, 7][v]) * 2 ** (-1.2 * t)) / R)
	return at(x * e, -8) + at(tone * e, -17)


def word_shell(rng, v):
	"""A lid of stone and glass closing round something."""
	n = secs(0.6)
	t = clock(n)
	f = hz(STEPS[v])
	knock = modes(f, lasting(WOOD, 0.09, 0.9), n, rng, 0.0015, 0.0015)
	dome = modes(f * 1.4983, lasting(GLASS, 0.15, 0.5), n, rng, 0.003, 0.03)
	hollow = moving(rng.standard_normal(n), lambda t, f0: peak(f0, f * 0.5 * 2 ** (1.0 - 5 * np.minimum(t, 0.2)), 0.12)) * dying(t, 0.006, 0.05)
	return mix(n, at(knock, -6), at(dome, -13), at(hollow, -12), at(snap(n, rng, 0.0012, 500, 3000), -18))


def word_pierce(rng, v):
	"""A needle: in, and out on the other side."""
	n = secs(0.42)
	t = clock(n)
	top = hz(STEPS[v] + 12)
	path = top * 2 ** (-1.25 * (1 - np.clip(t / 0.065, 0, 1)) ** 1.5)
	line = np.sin(2 * np.pi * np.cumsum(path) / R) * hump(t, 0.06, 0.06, 0.05)
	tip = modes(top, [(1, 1, 0.085), (2.76, 0.28, 0.045), (5.18, 0.07, 0.02)], n, rng, 0.002, 0.0015)
	thin = rush(n, rng, lambda t: 700 * 2 ** (1.7 * np.clip(t / 0.07, 0, 1)), lambda t: hump(t, 0.06, 0.06, 0.035), 0.3)
	return mix(n, at(line, -13), (at(tip, -7), 0.062), at(thin, -14), (at(snap(n, rng, 0.001, 900, 4000), -18), 0.062))


def word_split(rng, v):
	"""One string becomes two."""
	n = secs(0.7)
	f = hz(STEPS[v])
	a = pluck(f, n, rng, 0.62, 0.20)
	b = pluck(f * 1.4983, n, rng, 0.62, 0.17)
	c = pluck(f * 0.7492, n, rng, 0.5, 0.18)
	return mix(n, at(a, -7), (at(b, -9), 0.062), (at(c, -11), 0.066), (at(snap(n, rng, 0.0012, 800, 3600), -15), 0.060))


def skin(n, rng, f, tau):
	"""A drum. Its skin is tightest when it is struck."""
	t = clock(n)
	return modes(f * (1 + 0.35 * np.exp(-t / 0.018)), lasting(DRUM, tau, 0.8), n, rng, 0.001, 0.003)


def word_push(rng, v):
	"""A palm against the air."""
	n = secs(0.6)
	f = hz(STEPS[v] - 24)
	gust = rush(n, rng, lambda t: 260 * 2 ** (1.9 * np.clip(t / 0.10, 0, 1) - 1.6 * np.clip((t - 0.10) / 0.3, 0, 1)), lambda t: hump(t, 0.075, 0.075, 0.30), 0.55)
	chord = pluck(hz(STEPS[v] - 12), n, rng, 0.3, 0.14)
	return mix(n, at(warm(skin(n, rng, f, 0.12), 1.6), -8), at(gust, -8), at(chord, -14))


def word_pull(rng, v):
	"""A rope drawn tight: gripped at once, a note that is pulled up to its pitch, and air
	that rushes in. It used to grow for a quarter of a second first, and always felt late."""
	n = secs(0.55)
	t = clock(n)
	f = hz(STEPS[v] - 12)
	tight = f * 2 ** (-0.58 * np.exp(-t / 0.045))
	voice = sum(a * np.sin(2 * np.pi * r * np.cumsum(tight) / R) * np.exp(-t * (r - 1) / 0.16) for r, a in [(1, 1), (2, 0.65), (3, 0.40), (4, 0.20), (5, 0.10)])
	grip = mix(n, at(modes(f, lasting(WOOD, 0.05, 0.8), n, rng, 0.001, 0.0015), -6), at(snap(n, rng, 0.002, 300, 2400), -12))
	draw = rush(n, rng, lambda t: 420 * 2 ** (2.0 * np.clip(t / 0.13, 0, 1)), lambda t: hump(t, 0.07, 0.07, 0.075), 0.45)
	return mix(n, at(grip, -9), at(voice * dying(t, 0.012, 0.11), -8), at(draw, -9))


def word_spin(rng, v):
	"""Three notes in a ring, with air going round them."""
	n = secs(0.72)
	t = clock(n)
	f = hz(STEPS[v])
	out = np.zeros(n)
	for i, step in enumerate([0, 3, 2, 0]):
		m = secs(0.34)
		g = f * 2 ** (step / 12)
		u = clock(m)
		pipe = (np.sin(2 * np.pi * g * u) + 0.28 * np.sin(4 * np.pi * g * u) + 0.10 * np.sin(6 * np.pi * g * u)) * dying(u, 0.022, 0.065 + 0.03 * (i == 3))
		out = mix(n, out, (pipe * [0.8, 0.9, 1, 1][i], 0.075 * i))
	turns = 0.5 + 0.5 * np.cos(2 * np.pi * np.cumsum(13.3 - 4 * np.clip(t / 0.6, 0, 1)) / R + np.pi)
	whirl = rush(n, rng, lambda t: 520 * 2 ** (0.9 * np.sin(2 * np.pi * 6.6 * t)), lambda t: hump(t, 0.17, 0.17, 0.45), 0.4) * (0.25 + 0.75 * turns)
	return mix(n, at(out, -8), at(whirl, -10))


def word_root(rng, v):
	"""A stone set down, and the lowest string."""
	n = secs(0.85)
	t = clock(n)
	f = hz(STEPS[v] - 24)
	stone = modes(f * 1.02, [(1, 1, 0.07), (1.83, 0.7, 0.05), (2.71, 0.5, 0.035), (4.4, 0.25, 0.02)], n, rng, 0.002, 0.002)
	string = warm(pluck(f, n, rng, 0.35, 0.33), 2.0)
	creak = scatter(n, 0.05 + np.cumsum(0.011 + 0.0011 * np.arange(12)), lambda i: snap(secs(0.02), rng, 0.003, 220, 900) * (1 - i / 14))
	return mix(n, at(stone, -5), at(string, -7), at(creak, -17), at(gravel(n, rng, 40, 0.22, 0.1), -19))


def gather_thin(rng, v):
	"""The same breath, but little comes."""
	n = secs(0.5)
	f = hz([0, 5][v] + 12)
	breath = rush(n, rng, lambda t: 700 * 2 ** (1.2 * np.clip(t / 0.15, 0, 1)), lambda t: hump(t, 0.09, 0.09, 0.2), 0.3)
	return mix(n, at(breath, -8), at(modes(f, [(1, 1, 0.06), (2.3, 0.2, 0.03)], n, rng, 0.006, 0.02), -15))


def gather_none(rng, v):
	"""A dry breath over an empty jar, and a dull knock."""
	n = secs(0.55)
	t = clock(n)
	jar = moving(rng.standard_normal(n), lambda t, f: peak(f, 175 * 2 ** (-1.2 * np.minimum(t, 0.4)), 0.10) + 0.25 * peak(f, 520, 0.3)) * hump(t, 0.07, 0.07, 0.30)
	knock = modes(116.0, [(1, 1, 0.03), (2.6, 0.6, 0.018), (4.4, 0.25, 0.01)], n, rng, 0.001, 0.002)
	return mix(n, at(jar, -8), (at(knock, -7), 0.09))


# --- hands -----------------------------------------------------------------

def chill_done(rng, v):
	n = secs(0.35)
	return mix(n, at(modes(hz(19), [(1, 1, 0.05), (2.32, 0.15, 0.02)], n, rng, 0.001, 0.003), -8), (at(modes(hz(24), [(1, 1, 0.07), (2.32, 0.12, 0.03)], n, rng, 0.001, 0.003), -9), 0.05))


def hands_cool(rng, v):
	"""The tension lets go."""
	n = secs(0.9)
	sigh = rush(n, rng, lambda t: 900 * 2 ** (-2.2 * np.clip(t / 0.5, 0, 1)), lambda t: hump(t, 0.09, 0.09, 0.5), 0.5)
	return mix(n, at(modes(hz(7), [(1, 1, 0.2), (2, 0.2, 0.1)], n, rng, 0.002, 0.03), -11), (at(modes(hz(0), [(1, 1, 0.26), (2, 0.2, 0.12)], n, rng, 0.002, 0.03), -9), 0.13), at(sigh, -14))


def burst(rng, v):
	"""It goes off in your hands: glass, a flame that slaps, and a wrong note that falls."""
	n = secs(1.7)
	t = clock(n)
	fall = lambda f: np.sin(2 * np.pi * np.cumsum(f * 2 ** (-0.9 * np.clip(t / 0.7, 0, 1))) / R) * dying(t, 0.005, 0.22)
	return mix(n, at(snap(n, rng, 0.003, 300, 4500), -3), at(boom(n, 190, 55, 0.05, 0.24), -5), at(roar(n, rng, lambda t: np.exp(-t / 0.22)) * dying(t, 0.004, 0.16), -6),
		at(fall(hz(-12)) + 0.8 * fall(hz(-11)) + 0.5 * fall(hz(-5)), -13), at(shatter(n, rng, 60, 0.4), -12), at(embers(n, rng, 90, 1.0, 0.3), -15))


def too_small(rng, v):
	n = secs(0.2)
	return modes(210, [(1, 1, 0.02), (2.7, 0.4, 0.012)], n, rng, 0.001, 0.002)


def fizzle(rng, v):
	"""The last of it goes back into the air."""
	n = secs(0.8)
	t = clock(n)
	f = hz([0, -2][v])
	puff = rush(n, rng, lambda t: 850 * 2 ** (-2.4 * np.clip(t / 0.4, 0, 1)), lambda t: hump(t, 0.045, 0.045, 0.42), 0.5)
	sigh = np.sin(2 * np.pi * np.cumsum(f * 2 ** (-0.42 * np.clip(t / 0.4, 0, 1))) / R) * dying(t, 0.02, 0.12)
	return mix(n, at(puff, -8), at(sigh, -14), at(embers(n, rng, 40, 0.5, 0.2), -20))


# --- leaving the hands -----------------------------------------------------

def release_small(rng, v):
	n = secs(0.8)
	gust = rush(n, rng, lambda t: 300 * 2 ** (1.8 * np.clip(t / 0.09, 0, 1) - 2.2 * np.clip((t - 0.09) / 0.45, 0, 1)), lambda t: hump(t, 0.06, 0.06, 0.42), 0.55)
	chord = pluck(hz(-12), n, rng, 0.45, 0.22) + 0.8 * pluck(hz(-5), n, rng, 0.45, 0.2) + 0.5 * pluck(hz([0, 3, 5][v]), n, rng, 0.45, 0.16)
	return mix(n, at(gust, -6), at(chord, -11), at(skin(n, rng, hz(-24), 0.09), -11))


def release_mid(rng, v):
	n = secs(1.2)
	gust = rush(n, rng, lambda t: 230 * 2 ** (2.1 * np.clip(t / 0.11, 0, 1) - 2.6 * np.clip((t - 0.11) / 0.6, 0, 1)), lambda t: hump(t, 0.085, 0.085, 0.65), 0.6)
	chord = warm(pluck(hz(-24), n, rng, 0.4, 0.34) + 0.8 * pluck(hz(-17), n, rng, 0.45, 0.3) + 0.6 * pluck(hz(-12), n, rng, 0.45, 0.26) + 0.35 * pluck(hz([-9, -5][v]), n, rng, 0.4, 0.2), 1.6)
	return mix(n, at(gust, -5), at(chord, -10), at(warm(skin(n, rng, hz(-31), 0.17), 1.8), -7))


def release_great(rng, v):
	"""The hall breathes out with you."""
	n = secs(2.4)
	t = clock(n)
	gust = rush(n, rng, lambda t: 170 * 2 ** (2.4 * np.clip(t / 0.14, 0, 1) - 2.8 * np.clip((t - 0.14) / 1.0, 0, 1)), lambda t: hump(t, 0.12, 0.12, 1.2), 0.65)
	voices = choir([hz(-24), hz(-12), hz(-5), hz(0)], n, rng, "ah", 3) * dying(t, 0.09, 0.42)
	return mix(n, at(gust, -5), at(boom(n, 88, 36.7, 0.06, 0.38), -4), at(warm(skin(n, rng, hz(-31), 0.24), 2.0), -7), at(voices, -12),
		at(warm(pluck(hz(-24), n, rng, 0.45, 0.6) + pluck(hz(-17), n, rng, 0.4, 0.5), 1.8), -13))


def foe_great(rng, v):
	"""A horn from the other side: something large is on its way to you."""
	n = secs(1.9)
	t = clock(n)
	def horn(f):
		out = np.zeros(n)
		for h in range(1, 15):
			opens = np.exp(-(h / (2.2 + 7.0 * hump(t, 0.20, 0.20, 1.1))) ** 1.5)
			out += np.sin(2 * np.pi * h * np.cumsum(f * (1 - 0.03 * np.exp(-t / 0.05))) / R) / h ** 0.6 * opens
		return out
	call = (horn(hz(-24)) + 0.7 * horn(hz(-24) * 1.004) + 0.6 * horn(hz(-18)) + 0.4 * horn(hz(-12))) * hump(t, 0.16, 0.16, 1.4)
	return mix(n, at(warm(call, 1.3), -7), at(skin(n, rng, hz(-31), 0.25), -8), at(rush(n, rng, lambda t: 420 + 0 * t, lambda t: hump(t, 0.2, 0.2, 0.8), 0.6), -18))


def passing(rng, v):
	"""It misses you by an arm's length."""
	n = secs(0.85)
	t = clock(n)
	bend = 1 / (1 + np.exp((t - 0.20) / 0.035))
	f = hz([-5, -9][v])
	tone = sum(a * np.sin(2 * np.pi * r * np.cumsum(f * (0.72 + 0.5 * bend)) / R) for r, a in [(1, 1), (2, 0.4), (3.02, 0.2)]) * hump(t, 0.20, 0.18, 0.4)
	gust = rush(n, rng, lambda t: 340 + 780 / (1 + np.exp((t - 0.20) / 0.04)), lambda t: hump(t, 0.19, 0.17, 0.42) ** 1.4, 0.5)
	return mix(n, at(gust, -5), at(tone, -14), (at(skin(n, rng, 62, 0.08), -13), 0.15))


def dash(rng, v):
	"""A cloak and one step."""
	n = secs(0.6)
	cloth = rush(n, rng, lambda t: 380 * 2 ** (1.3 * np.clip(t / 0.08, 0, 1) - 1.7 * np.clip((t - 0.08) / 0.3, 0, 1)), lambda t: hump(t, 0.055, 0.055, 0.30), 0.6)
	flap = 1 + 0.5 * np.sin(2 * np.pi * (21 + 4 * v) * clock(n))
	return mix(n, at(cloth * flap, -6), at(boom(n, 130, 62, 0.02, 0.05), -11), at(pluck(hz(-12 + 5 * v), n, rng, 0.2, 0.1), -20))


def land(rng, v):
	n = secs(0.25)
	return mix(n, at(boom(n, 110, 60, 0.02, 0.035), -8), at(air(n, rng, band(200, 900, -4)) * dying(clock(n), 0.004, 0.02), -16))


def planted(rng, v):
	"""It settles into the floor."""
	n = secs(0.95)
	return mix(n, at(boom(n, 120, 49, 0.03, 0.12), -5), at(modes(hz(-19), [(1, 1, 0.1), (1.83, 0.6, 0.06), (3.1, 0.3, 0.03)], n, rng, 0.002, 0.002), -9), at(gravel(n, rng, 70, 0.5, 0.16), -15),
		at(warm(pluck(hz(-24), n, rng, 0.3, 0.3), 1.8), -13))


def risen(rng, v):
	"""The floor opens and something stands up out of it."""
	n = secs(2.2)
	t = clock(n)
	grind = moving(rng.standard_normal(n), lambda t, f: (f / 150 + 0.2) ** -0.8 * (peak(f, 90 * 2 ** (1.4 * np.clip(t / 0.4, 0, 1)), 0.5) + 0.5 * peak(f, 480 * 2 ** (0.8 * np.clip(t / 0.4, 0, 1)), 0.4)), 2048)
	grind *= hump(t, 0.32, 0.32, 0.55) * (1 + 0.6 * np.tanh(wander(n, 30, rng) * 1.5))
	return mix(n, at(boom(n, 105, 38, 0.05, 0.3), -5), at(grind, -6), (at(boom(n, 150, 55, 0.03, 0.18), -7), 0.30), at(gravel(n, rng, 110, 1.3, 0.4), -14),
		at(warm(pluck(hz(-24), n, rng, 0.35, 0.5) + pluck(hz(-17), n, rng, 0.35, 0.5), 2.0), -14))


def shaken(rng, v):
	"""Thrown off: a flutter that opens."""
	n = secs(0.5)
	t = clock(n)
	flap = 0.4 + 0.6 * np.abs(np.sin(2 * np.pi * np.cumsum(26 - 22 * np.clip(t / 0.35, 0, 1)) / R))
	return mix(n, at(rush(n, rng, lambda t: 420 * 2 ** (1.8 * np.clip(t / 0.25, 0, 1)), lambda t: hump(t, 0.05, 0.05, 0.36), 0.45) * flap, -6), at(pluck(hz(7), n, rng, 0.5, 0.12), -14))


def swallowed(rng, v):
	"""Gone into something bigger."""
	n = secs(0.45)
	t = clock(n)
	gulp = np.sin(2 * np.pi * np.cumsum(hz(-5) * 2 ** (-1.5 * np.clip(t / 0.16, 0, 1) + 0.5 * np.clip((t - 0.16) / 0.1, 0, 1))) / R) * hump(t, 0.10, 0.10, 0.22)
	return mix(n, at(warm(gulp, 1.8), -7), at(rush(n, rng, lambda t: 1100 * 2 ** (-9 * np.minimum(t, 0.2)), lambda t: hump(t, 0.08, 0.08, 0.14), 0.35), -14))


# --- small changes ---------------------------------------------------------

def ignite(rng, v):
	n = secs(0.8)
	t = clock(n)
	return mix(n, at(roar(n, rng, lambda t: 0.2 + 0.7 * hump(t, 0.10, 0.10, 0.4), 0.5) * hump(t, 0.09, 0.09, 0.55), -5), at(embers(n, rng, 30, 0.6, 0.2), -24), at(boom(n, 110, 58, 0.03, 0.08), -11))


def quench(rng, v):
	"""Water on coals."""
	n = secs(0.9)
	t = clock(n)
	spit = np.exp(0.7 * wander(n, 40, rng))
	return mix(n, at(rush(n, rng, lambda t: 2100 * 2 ** (-2.1 * np.clip(t / 0.5, 0, 1)), lambda t: dying(t, 0.008, 0.16), 0.55, -5) * spit, -7), at(boom(n, 140, 70, 0.02, 0.05), -11), at(bubbles(n, rng, 30, 0.6, 0.25), -15))


def drip(rng, v):
	n = secs(0.8)
	return mix(n, at(bubbles(n, rng, 16, 0.4, 0.22, (420, 1300)), -7), at(air(n, rng, band(300, 1200, -4)) * dying(clock(n), 0.03, 0.08), -18))


def boil(rng, v):
	n = secs(0.9)
	t = clock(n)
	return mix(n, at(bubbles(n, rng, 45, 0.7, 0.5, (180, 700)) * hump(t, 0.25, 0.25, 0.6), -7), at(rush(n, rng, lambda t: 700 * 2 ** (1.2 * t), lambda t: hump(t, 0.3, 0.3, 0.5), 0.5), -14))


def freeze_over(rng, v):
	"""A skin of ice closes."""
	n = secs(1.2)
	return mix(n, at(scatter(n, [0.0, 0.05, 0.085, 0.16], lambda i: lake(rng, 2400 - 300 * i, 260 + 60 * i, 0.2) * [1, 0.6, 0.8, 0.45][i]), -8), at(glitter(n, rng, 40, 0.6, 0.2, [12, 15, 19, 22, 24]), -13),
		at(modes(hz(0), lasting(GLASS, 0.22, 0.5), n, rng, 0.003, 0.02), -13))


def shell_crack(rng, v):
	"""Porcelain."""
	n = secs(0.5)
	f = [830, 940, 740][v]
	plate = modes(f, [(r, a, 0.02 + 0.03 * rng.random()) for r, a in [(1, 1), (1.47, 0.8), (2.09, 0.6), (2.56, 0.45), (3.4, 0.25)]], n, rng, 0.002, 0.0008)
	return mix(n, at(plate, -8), at(snap(n, rng, 0.0025, 350, 3500), -6), at(shatter(n, rng, 45, 0.12), -13), at(boom(n, 150, 85, 0.015, 0.03), -12))


def shatter(n, rng, pieces, tau):
	"""Pieces of glass that fall on stone."""
	def grain(_i):
		f0 = 620 * 5.0 ** rng.random()
		d = rng.uniform(0.012, 0.06)
		return modes(f0, [(1, 1, d), (1.61, 0.6, d * 0.7), (2.4, 0.35, d * 0.5)], secs(d * 5 + 0.01), rng, 0.002, 0.0006) * rng.uniform(0.1, 1) ** 1.7 * (620 / f0) ** 0.6
	return scatter(n, rng.exponential(tau, pieces), grain)


def clash(rng, v):
	"""Two shells meet in the air."""
	n = secs(1.6)
	return mix(n, at(snap(n, rng, 0.003, 300, 4000), -4), at(boom(n, 170, 73.4, 0.03, 0.14), -5), at(modes(hz(-10), lasting(BOWL, 0.4, 0.9), n, rng, 0.003), -9), (at(modes(hz(-4), lasting(BOWL, 0.3, 0.9), n, rng, 0.003), -11), 0.018), at(shatter(n, rng, 50, 0.13), -11))


# --- shield ----------------------------------------------------------------

def shield_raise(rng, v):
	"""A bowl of glass turned over you: an open fifth."""
	n = secs(1.2)
	t = clock(n)
	dome = modes(hz(-12), lasting(BOWL, 0.34, 0.8), n, rng, 0.002, 0.014) + 0.8 * modes(hz(-5), lasting(BOWL, 0.30, 0.7), n, rng, 0.002, 0.03) + 0.35 * modes(hz(7), lasting(GLASS, 0.22, 0.6), n, rng, 0.002, 0.05)
	close = rush(n, rng, lambda t: 1300 * 2 ** (-1.9 * np.clip(t / 0.12, 0, 1)), lambda t: hump(t, 0.05, 0.05, 0.16), 0.4)
	return mix(n, at(dome, -7), at(close, -12), at(boom(n, 130, 73.4, 0.02, 0.09), -10))


def shield_draw(rng, v):
	"""Drawn together: tighter and higher. The game raises it once more for each Pull."""
	n = secs(0.95)
	t = clock(n)
	f = hz(-5) * 2 ** (0.42 * (1 - np.exp(-t / 0.035)) - 0.42)
	bowl = modes(f, lasting(BOWL, 0.26, 1.0), n, rng, 0.002, 0.006) + 0.5 * modes(f * 2, lasting(BOWL, 0.16, 0.7), n, rng, 0.002, 0.02)
	return mix(n, at(bowl, -7), at(rush(n, rng, lambda t: 480 * 2 ** (1.7 * np.clip(t / 0.09, 0, 1)), lambda t: hump(t, 0.07, 0.07, 0.05), 0.35), -13), (at(snap(n, rng, 0.0015, 700, 3500), -17), 0.07))


def shield_mend(rng, v):
	n = secs(0.9)
	return mix(n, at(modes(hz(-5), lasting(BOWL, 0.2, 0.7), n, rng, 0.002, 0.008), -10), (at(modes(hz(0), lasting(BOWL, 0.26, 0.7), n, rng, 0.002, 0.008), -8), 0.075))


def shield_lower(rng, v):
	n = secs(0.6)
	t = clock(n)
	return mix(n, at(np.sin(2 * np.pi * np.cumsum(hz(-5) * 2 ** (-0.42 * np.clip(t / 0.2, 0, 1))) / R) * dying(t, 0.03, 0.12), -9), at(rush(n, rng, lambda t: 700 * 2 ** (-2 * np.clip(t / 0.3, 0, 1)), lambda t: hump(t, 0.06, 0.06, 0.3), 0.4), -13))


def shield_hit(rng, v):
	"""A gong that takes the blow for you."""
	n = secs(1.3)
	f = hz(-12) * [1, 0.94, 1.06][v]
	return mix(n, at(modes(f, lasting(BOWL, 0.32, 0.9), n, rng, 0.004, 0.0015), -6), at(modes(f * 1.4983, lasting(BOWL, 0.2, 0.8), n, rng, 0.004), -12), at(boom(n, 180, 73.4, 0.022, 0.11), -4), at(snap(n, rng, 0.002, 400, 3800), -8))


def shield_break(rng, v):
	"""It is gone, and you hear that it is gone."""
	n = secs(2.3)
	t = clock(n)
	f = hz(-12) * 2 ** (-0.9 * np.clip(t / 0.6, 0, 1))
	return mix(n, at(snap(n, rng, 0.004, 300, 4500), -3), at(boom(n, 160, 49, 0.04, 0.28), -4), at(shatter(n, rng, 130, 0.26), -6), at(modes(f, lasting(BOWL, 0.3, 0.8), n, rng, 0.006), -10), (at(shatter(n, rng, 40, 0.3), -13), 0.35))


# --- being hit -------------------------------------------------------------

def hurt(rng, f, long, dull):
	"""Heard from inside: no highs at all."""
	n = secs(0.25 + long * 5)
	t = clock(n)
	thud = air(n, rng, band(70, dull, -5)) * dying(t, 0.002, long * 0.5)
	return mix(n, at(boom(n, f * 2.4, f, 0.022, long, 0.002, 2.2), -4), at(thud, -8), at(modes(f * 2.9, [(1, 1, 0.05), (1.6, 0.6, 0.03)], n, rng, 0.002, 0.002), -13))


def hurt_small(rng, v):
	return hurt(rng, [78, 84][v], 0.07, 900)


def hurt_mid(rng, v):
	return hurt(rng, [62, 66][v], 0.13, 1100)


def hurt_great(rng, v):
	x = hurt(rng, 46, 0.3, 1300)
	n = secs(2.0)
	t = clock(n)
	return mix(n, x, at(low(choir([hz(-24), hz(-23)], n, rng, "oh", 2), 500) * dying(t, 0.05, 0.4), -15))


def sear(rng, v):
	n = secs(0.45)
	return mix(n, at(embers(n, rng, 90, 0.3, 0.2, (400, 1500)), -8), at(air(n, rng, band(250, 1400, -4)) * hump(clock(n), 0.08, 0.08, 0.3), -13))


def strike(rng, v):
	"""Your spell bites. Wood and bone, on A."""
	n = secs(0.5)
	return mix(n, at(modes(hz(-5) * [1, 1.02, 0.98][v], lasting(WOOD, 0.07, 1.1), n, rng, 0.002, 0.001), -7), at(boom(n, 160, 82, 0.018, 0.05), -7), at(snap(n, rng, 0.0018, 500, 3600), -12))


# --- blasts ----------------------------------------------------------------

def raw(rng, v):
	"""Mana that was never made into anything: a soft lung of air and a chord with no edge."""
	n = secs(1.1)
	t = clock(n)
	chord = sum(np.sin(2 * np.pi * np.cumsum(hz(s) * 2 ** (-0.15 * np.clip(t / 0.5, 0, 1))) / R) for s in [[-12, -5, 3], [-12, -7, 5]][v]) * dying(t, 0.012, 0.13)
	return mix(n, at(boom(n, 140, 73.4, 0.03, 0.09), -6), at(rush(n, rng, lambda t: 600 * 2 ** (-1.8 * np.clip(t / 0.5, 0, 1)), lambda t: dying(t, 0.012, 0.14), 0.7), -6), at(chord, -12))


def fire_small(rng, v):
	n = secs(1.0)
	t = clock(n)
	return mix(n, at(snap(n, rng, 0.003, 200, 3800), -6), at(boom(n, 170, [73.4, 78, 69][v], 0.022, 0.10), -3), at(roar(n, rng, lambda t: 0.85 * np.exp(-t / 0.13)) * dying(t, 0.004, 0.10), -5), at(embers(n, rng, 85, 0.8, 0.22), -13))


def fire_mid(rng, v):
	n = secs(2.2)
	t = clock(n)
	low_note = [49.0, 55.0, 46.25][v]
	return mix(n, at(snap(n, rng, 0.004, 180, 4200), -4), at(boom(n, 165, low_note, 0.032, 0.24, 0.0025, 1.9), -2), at(boom(n, 240, 98, 0.018, 0.07), -6),
		at(roar(n, rng, lambda t: 0.25 + 0.75 * hump(t, 0.07, 0.07, 0.65)) * dying(t, 0.005, 0.27), -4), at(embers(n, rng, 120, 1.6, 0.45), -13), at(warm(pluck(hz(-24), n, rng, 0.3, 0.5), 2.0), -16))


def fire_great(rng, v):
	"""A crack, a breath in, and then all of it."""
	n = secs(4.4)
	t = clock(n)
	gap = 0.075
	breath = rush(secs(gap), rng, lambda t: 400 * 2 ** (20 * t), lambda t: (t / gap) ** 2, 0.5)
	u = np.maximum(0, t - gap)
	roaring = roar(n, rng, lambda t: 0.15 + 0.85 * hump(t, gap + 0.20, 0.20, 1.7), 0.5) * dying(u, 0.012, 0.62) * (t > gap)
	voices = choir([hz(-24), hz(-12), hz(-5), hz(0), hz(3)], n, rng, "ah", 3) * hump(t, 0.75, 0.6, 3.2) ** 1.5
	return mix(n, at(snap(n, rng, 0.003, 250, 5200), -7), at(breath, -17), (at(snap(n, rng, 0.006, 90, 2600, -4), -2), gap),
		(at(boom(n, 125, 36.7, 0.050, 0.60, 0.004, 2.3), 0), gap), (at(boom(n, 210, 73.4, 0.025, 0.13, 0.002, 2.0), -3), gap),
		at(roaring, -3), (at(embers(n, rng, 170, 3.2, 0.8), -13), gap), at(voices, -14), (at(modes(hz(-24), lasting(BELL, 1.1, 0.8), n, rng, 0.002, 0.01), -18), gap))


ICE_NOTES = [12, 15, 17, 19, 22, 24, 27, 31]


def ice_small(rng, v):
	n = secs(0.85)
	return mix(n, at(snap(n, rng, 0.0022, 400, 4500), -7), at(boom(n, 190, 98, 0.018, 0.05), -7), at(shatter(n, rng, 34, 0.05), -6), (at(lake(rng, 3000, 300, 0.2), -10), 0.006), at(glitter(n, rng, 45, 0.5, 0.12, ICE_NOTES, (0.04, 0.16)), -12))


def ice_mid(rng, v):
	n = secs(2.1)
	cracks = scatter(n, [0.0, 0.03, 0.075, 0.16, 0.29], lambda i: lake(rng, 3400 - 260 * i, 170 + 40 * i, 0.42) * [1, 0.55, 0.7, 0.4, 0.3][i])
	return mix(n, at(snap(n, rng, 0.003, 300, 5000), -5), at(boom(n, 175, 61.7 if v else 55, 0.028, 0.16), -4), at(cracks, -5), at(shatter(n, rng, 95, 0.13), -6), at(glitter(n, rng, 60, 1.6, 0.42, ICE_NOTES), -11),
		at(modes(hz(0), lasting(GLASS, 0.5, 0.5), n, rng, 0.003, 0.004), -15))


def ice_great(rng, v):
	"""A lake gives way."""
	n = secs(4.0)
	t = clock(n)
	gap = 0.06
	cracks = scatter(n, [0.0, gap, gap + 0.02, gap + 0.09, gap + 0.2, gap + 0.34, gap + 0.62], lambda i: lake(rng, 3800 - 300 * i, 95 + 30 * i, 0.75) * [0.5, 1, 0.8, 0.7, 0.55, 0.4, 0.3][i])
	voices = choir([hz(-12), hz(0), hz(7), hz(10)], n, rng, "oo", 3) * hump(t, 0.8, 0.65, 2.8) ** 1.5
	return mix(n, at(snap(n, rng, 0.0025, 400, 5200), -7), (at(snap(n, rng, 0.006, 120, 3000, -4), -3), gap), (at(boom(n, 135, 41.2, 0.045, 0.42, 0.004, 2.2), -1), gap), (at(boom(n, 220, 82.4, 0.02, 0.10), -5), gap), at(cracks, -4),
		(at(shatter(n, rng, 210, 0.24), -5), gap), (at(glitter(n, rng, 90, 3.0, 0.8, ICE_NOTES, (0.12, 0.6)), -9), gap), at(voices, -14), (at(modes(hz(0), lasting(GLASS, 1.2, 0.5), n, rng, 0.003, 0.01), -16), gap))


def bolt_tiny(rng, v):
	"""Between two charged things, again and again: hardly more than a tick."""
	n = secs(0.25)
	return mix(n, at(snap(n, rng, 0.0015, 500, 3200), -10), at(tearing(n, rng, 0.03, 380, (400, 2600)), -8), at(buzz(n, rng, hz(-12 + [0, 7, 3][v]), 0.03, 3), -12))


def bolt_small(rng, v):
	n = secs(0.6)
	t = clock(n)
	return mix(n, at(snap(n, rng, 0.0016, 400, 6000, -2), -4), (at(snap(n, rng, 0.002, 400, 4500), -8), 0.011), at(tearing(n, rng, 0.055, 800), -8), at(low(buzz(n, rng, hz(-12 + [0, 3, -5][v]), 0.07, 6), 3000), -10), at(boom(n, 260, 82, 0.014, 0.045), -7))


def bolt_mid(rng, v):
	n = secs(1.7)
	t = clock(n)
	hits = scatter(n, np.sort(np.concatenate([[0], rng.uniform(0.004, 0.05, 5)])), lambda i: snap(secs(0.03), rng, 0.0018, 250, 6500, -2) * (1 if i == 0 else rng.uniform(0.25, 0.6)))
	return mix(n, at(hits, -3), at(tearing(n, rng, 0.10, 1300), -8), at(low(buzz(n, rng, hz(-24 + [0, 7, 3][v]), 0.13, 7), 2600), -12), at(boom(n, 230, 58, 0.02, 0.11), -4), (at(thunder(n, rng, 0.03, 0.45, 6), -6), 0.0))


def bolt_great(rng, v):
	"""First dry and near, then the whole sky after it."""
	n = secs(4.6)
	t = clock(n)
	hits = scatter(n, np.sort(np.concatenate([[0], rng.uniform(0.003, 0.09, 11)])), lambda i: snap(secs(0.04), rng, 0.0022, 200, 7000, -2) * (1 if i == 0 else rng.uniform(0.25, 0.8)))
	voices = choir([hz(-24), hz(-12), hz(-5), hz(2)], n, rng, "oh", 2) * hump(t, 1.0, 0.8, 3.0) ** 1.5
	return mix(n, at(hits, -2), at(tearing(n, rng, 0.16, 1700), -8), at(low(buzz(n, rng, hz(-24), 0.2, 8), 2400), -13), (at(boom(n, 180, 36.7, 0.035, 0.36, 0.003, 2.3), -1), 0.012), (at(thunder(n, rng, 0.0, 1.5, 15), -2), 0.07), at(voices, -17))


def steam_small(rng, v):
	n = secs(0.9)
	return mix(n, at(boom(n, 120, 66, 0.025, 0.07), -7), at(rush(n, rng, lambda t: 1500 * 2 ** (-1.7 * np.clip(t / 0.5, 0, 1)), lambda t: dying(t, 0.014, 0.13), 0.6, -4), -5))


def steam_mid(rng, v):
	"""A lid that flies off."""
	n = secs(1.9)
	t = clock(n)
	valve = moving(rng.standard_normal(n), lambda t, f: (peak(f, 1700 * 2 ** (-2.0 * np.clip(t / 1.0, 0, 1)), 0.5) + 0.7 * peak(f, 420 * 2 ** (-0.8 * t), 0.5) + 0.5 * peak(f, hz(12) * 2 ** (-0.5 * t), 0.05)) * (f / 500 + 0.1) ** -0.7)
	return mix(n, at(snap(n, rng, 0.004, 150, 2600), -7), at(boom(n, 130, 49 + 6 * v, 0.035, 0.17), -3), at(valve * dying(t, 0.02, 0.30) * np.exp(0.25 * wander(n, 24, rng)), -4), at(bubbles(n, rng, 40, 1.0, 0.3, (200, 800)), -15))


def steam_great(rng, v):
	n = secs(3.8)
	t = clock(n)
	gap = 0.06
	u = np.maximum(0, t - gap)
	valve = moving(rng.standard_normal(n), lambda t, f: (peak(f, 1500 * 2 ** (-2.6 * np.clip(t / 2.0, 0, 1)), 0.6) + 0.9 * peak(f, 330 * 2 ** (-0.6 * t), 0.6)) * (f / 400 + 0.1) ** -0.8) * dying(u, 0.03, 0.62) * (t > gap) * np.exp(0.3 * wander(n, 18, rng))
	voices = choir([hz(-24), hz(-12), hz(-5), hz(-2)], n, rng, "oh", 3) * hump(t, 0.8, 0.65, 2.6) ** 1.5
	return mix(n, at(snap(n, rng, 0.003, 250, 4200), -8), (at(boom(n, 118, 36.7, 0.05, 0.5, 0.005, 2.2), -1), gap), at(valve, -3), at(voices, -14), at(bubbles(n, rng, 50, 2.0, 0.6, (150, 600)), -16))


def water_small(rng, v):
	n = secs(0.95)
	t = clock(n)
	return mix(n, at(boom(n, 150, 78, 0.02, 0.05), -8), at(rush(n, rng, lambda t: 1300 * 2 ** (-1.8 * np.clip(t / 0.3, 0, 1)), lambda t: dying(t, 0.008, 0.07), 0.6), -6), at(bubbles(n, rng, 55, 0.7, 0.2), -8))


def splash(n, rng, tau):
	t = clock(n)
	sheet = moving(rng.standard_normal(n), lambda t, f: (peak(f, 1350 * 2 ** (-1.9 * np.clip(t / (tau * 4), 0, 1)), 0.6) + 0.8 * peak(f, 360, 0.6)) * (f / 400 + 0.1) ** -0.7)
	return sheet * dying(t, 0.012, tau) * np.exp(0.45 * wander(n, 28, rng))


def water_mid(rng, v):
	n = secs(2.0)
	return mix(n, at(snap(n, rng, 0.005, 150, 2400), -6), at(boom(n, 140, 55 + 7 * v, 0.03, 0.16), -3), at(splash(n, rng, 0.20), -4), at(bubbles(n, rng, 90, 1.6, 0.4), -9))


def water_great(rng, v):
	"""The sea comes in."""
	n = secs(4.0)
	t = clock(n)
	gap = 0.06
	back = moving(rng.standard_normal(n), lambda t, f: (peak(f, 260, 0.7) + 0.5 * peak(f, 900 * 2 ** (-0.5 * t), 0.5)) * (f / 300 + 0.1) ** -0.7) * hump(t, 0.95, 0.75, 2.4)
	voices = choir([hz(-24), hz(-12), hz(-9), hz(-5)], n, rng, "oo", 3) * hump(t, 0.9, 0.75, 2.6) ** 1.5
	return mix(n, at(snap(n, rng, 0.004, 250, 3600), -8), (at(boom(n, 112, 36.7, 0.055, 0.5, 0.005, 2.2), -1), gap), (at(splash(n, rng, 0.42), -3), gap), at(back, -9), (at(bubbles(n, rng, 120, 3.0, 0.8, (180, 1100)), -10), gap), at(voices, -14))


def plasma_mid(rng, v):
	"""Fire with a live wire in it."""
	n = secs(2.1)
	t = clock(n)
	core = low(buzz(n, rng, hz(-24 + 7 * v), 0.24, 7), 2600) + 0.6 * low(buzz(n, rng, hz(-12), 0.18, 5), 2600)
	return mix(n, at(snap(n, rng, 0.003, 250, 6000, -2), -4), at(boom(n, 190, 46.2 + 5 * v, 0.03, 0.24, 0.002, 2.4), -2), at(core * rise(t, 0.003), -8), at(roar(n, rng, lambda t: 0.3 + 0.7 * hump(t, 0.05, 0.05, 0.6)) * dying(t, 0.004, 0.22), -5), at(tearing(n, rng, 0.2, 700), -11), at(embers(n, rng, 90, 1.4, 0.4), -15))


def plasma_great(rng, v):
	"""A small sun."""
	n = secs(4.5)
	t = clock(n)
	gap = 0.075
	u = np.maximum(0, t - gap)
	core = low(buzz(n, rng, hz(-24), 0.6, 8), 2200) + 0.7 * low(buzz(n, rng, hz(-17), 0.5, 6), 2200) + 0.5 * low(buzz(n, rng, hz(-12), 0.4, 5), 2200)
	voices = choir([hz(-24), hz(-12), hz(-5), hz(2), hz(7)], n, rng, "ah", 3) * hump(t, 0.7, 0.55, 3.4) ** 1.4
	return mix(n, at(snap(n, rng, 0.003, 300, 6500, -2), -5), at(rush(secs(gap), rng, lambda t: 500 * 2 ** (20 * t), lambda t: (t / gap) ** 2, 0.4), -16), (at(snap(n, rng, 0.006, 100, 3000, -4), -2), gap),
		(at(boom(n, 140, 36.7, 0.05, 0.62, 0.004, 2.6), 0), gap), (at(core * rise(t, 0.004), -9), gap), at(roar(n, rng, lambda t: 0.2 + 0.8 * hump(t, gap + 0.15, 0.15, 1.5)) * dying(u, 0.01, 0.55) * (t > gap), -4),
		(at(tearing(n, rng, 0.5, 700), -12), gap), (at(thunder(n, rng, 0.2, 1.3, 9), -9), gap), at(voices, -13))


# --- the course of a duel --------------------------------------------------

def count(rng, v):
	n = secs(1.7)
	return mix(n, at(modes(hz(-12), lasting(BELL, 0.42, 0.75), n, rng, 0.0015, 0.003), -7), at(boom(n, 120, 73.4, 0.02, 0.08), -11), at(snap(n, rng, 0.0015, 400, 2500), -18))


def fight(rng, v):
	n = secs(3.2)
	t = clock(n)
	return mix(n, at(modes(hz(-24), lasting(BELL, 0.9, 0.9), n, rng, 0.0015, 0.003), -7), at(boom(n, 110, 36.7, 0.05, 0.42, 0.004, 2.2), -2), at(warm(skin(n, rng, hz(-31), 0.25), 2.0), -5), at(choir([hz(-24), hz(-12), hz(-5), hz(0)], n, rng, "ah", 3) * hump(t, 0.35, 0.33, 2.6) ** 1.4, -11), at(snap(n, rng, 0.004, 200, 2800), -9))


def round_won(rng, v):
	"""The minor third becomes a major one, once, because you earned it."""
	n = secs(3.6)
	t = clock(n)
	rings = [at(modes(hz(s), lasting(BOWL, 0.7, 0.7), n, rng, 0.002, 0.004), -12 + i) for i, s in enumerate([-12, -5, 0, 4])]
	voices = choir([hz(-24), hz(-12), hz(-8), hz(-5), hz(0)], n, rng, "ah", 3) * hump(t, 0.65, 0.6, 2.9) ** 1.3
	return mix(n, at(boom(n, 105, 36.7, 0.05, 0.4), -5), *[(x, 0.12 * i) for i, x in enumerate(rings)], at(voices, -7))


def round_lost(rng, v):
	n = secs(3.6)
	t = clock(n)
	falls = [at(warm(pluck(hz(s), n, rng, 0.35, 0.8), 1.6), -10) for s in [-5, -9, -12, -24]]
	voices = choir([hz(-24), hz(-17), hz(-12), hz(-9)], n, rng, "oo", 3) * hump(t, 0.9, 0.85, 2.6) ** 1.3
	return mix(n, at(boom(n, 95, 36.7, 0.06, 0.5), -4), *[(x, 0.17 * i) for i, x in enumerate(falls)], at(voices, -8))


def start_word(rng, v):
	n = secs(0.9)
	return mix(n, at(pluck(hz(0), n, rng, 0.5, 0.25), -9), (at(pluck(hz(7), n, rng, 0.5, 0.28), -8), 0.09))


def word_made(rng, v):
	n = secs(1.8)
	return mix(n, *[(at(pluck(hz(s), n, rng, 0.55, 0.4) + 0.4 * modes(hz(s + 12), lasting(GLASS, 0.3, 0.6), n, rng), -9 + 0.5 * i), 0.085 * i) for i, s in enumerate([0, 7, 12, 15, 19])])


# --- loops -----------------------------------------------------------------
# Everything in them comes round after a whole number of turns, so there is no seam.

def around(d, rng, turns, depth, start=None):
	"""A slow wave that fits into the loop."""
	n = secs(d)
	return depth * np.sin(2 * np.pi * turns * clock(n) / d + (rng.uniform(0, 6.28) if start is None else start))


def bed_fire(rng, v):
	n = secs(4.0)
	x = roar(n, rng, lambda t: 0.42 + 0.12 * np.sin(2 * np.pi * t / 4.0 * 3), 0.4, True)
	return at(x, -8) + at(embers(n, rng, 4, 4.0, 0, (400, 1200), True), -29)


def bed_ice(rng, v):
	n = secs(5.0)
	cold = moving(rng.standard_normal(n), lambda t, f: (peak(f, 880 * 2 ** (0.35 * np.sin(2 * np.pi * t / 5 * 2)), 0.22) + 0.6 * peak(f, 320, 0.4)) * (f / 500 + 0.1) ** -0.6, 2048, True)
	return at(cold, -13) + at(glitter(n, rng, 5, 5.0, 0, [12, 15, 19, 22, 24], (0.1, 0.4), True), -9)


def bed_bolt(rng, v):
	n = secs(3.0)
	t = clock(n)
	f = round(hz(-24) * 3) / 3
	saw = sum(np.sin(2 * np.pi * h * f * t + h) / h ** 0.8 * np.exp(-(h / 9) ** 2) for h in range(1, 24))
	alive = np.exp(0.8 * wander(n, 13, rng))
	def spark(_i):
		m = secs(0.05)
		return tearing(m, rng, 0.012, 1500, (350, 2400)) * rng.uniform(0.2, 1)
	return at(saw * alive, -9) + at(scatter(n, moments(rng, 9, 3.0), spark, True), -13)


def bed_water(rng, v):
	n = secs(4.0)
	wash = moving(rng.standard_normal(n), lambda t, f: (peak(f, 420 * 2 ** (0.4 * np.sin(2 * np.pi * t / 4 * 3)), 0.5) + 0.4 * peak(f, 1100, 0.4)) * (f / 400 + 0.1) ** -0.7, 2048, True) * np.exp(0.25 * wander(n, 6, rng))
	return at(wash, -10) + at(bubbles(n, rng, 13, 4.0, 0, (240, 900), True), -11)


def hum(rng, v):
	"""Mana in your hands: D and A, sung with closed lips."""
	n = secs(4.0)
	t = clock(n)
	x = choir([hz(-12), hz(-5), hz(0)], n, rng, "oo", 2, True, 0.05)
	bowl = sum(a * np.sin(2 * np.pi * (round(f * 4) / 4) * t + p) for f, a, p in [(hz(-12), 1, 0), (hz(-12) + 0.5, 0.8, 1), (hz(0), 0.4, 2), (hz(0) + 0.75, 0.3, 3), (hz(7), 0.12, 4)])
	return (at(x, -11) + at(bowl, -9)) * (1 + 0.12 * np.sin(2 * np.pi * 3 * t / 4.0))


def tense(rng, v):
	"""Bows trembling on D and the note beside it. Quiet, but you want it to stop."""
	n = secs(3.0)
	t = clock(n)
	out = np.zeros(n)
	for f, shake, level in [(hz(-12), 9, 0.7), (hz(-11), 10, 0.5), (hz(0), 11, 0.7), (hz(1), 9, 0.5), (hz(7), 12, 0.35)]:
		for off in [-0.33, 0.0, 0.33]:
			g = round((f + off) * 3) / 3
			string = sum(np.sin(2 * np.pi * h * g * t + rng.uniform(0, 6.28)) / h * throat(np.array(h * g), "oh") for h in range(1, int(2400 / g) + 1))
			out += level * string * (0.45 + 0.55 * np.abs(np.sin(np.pi * shake * t + rng.uniform(0, 3.14))))
	bow = tint(rng.standard_normal(n), band(350, 1500, -4), True) * (0.5 + 0.5 * np.abs(np.sin(np.pi * 10 * t)))
	return at(out, -8) + at(bow, -20)


def howl(rng, v):
	"""The inside of a whirlwind: three pipes that lean up and down, and a low wheel."""
	d = 6.0
	n = secs(d)
	t = clock(n)
	turn = 2 * np.pi / d
	def gain(t, f):
		return (1.0 * peak(f, hz(-14) * 2 ** (0.22 * np.sin(turn * t)), 0.13) + 0.75 * peak(f, hz(-6) * 2 ** (0.26 * np.sin(turn * 2 * t + 1.3)), 0.11) + 0.4 * peak(f, hz(2) * 2 ** (0.30 * np.sin(turn * 3 * t + 2.6)), 0.12)
			+ 0.5 * peak(f, 95, 0.6) + 0.10 * peak(f, 700, 0.8)) * (f / 200 + 0.1) ** -0.3
	x = moving(rng.standard_normal(n), gain, 4096, True)
	wheel = 1 + 0.30 * np.sin(2 * np.pi * 11 / d * t) + 0.12 * np.sin(2 * np.pi * 23 / d * t + 1)
	return x * wheel * np.exp(0.16 * wander(n, 2.0, rng))


def beam(rng, v):
	"""Magic under pressure, on an open fifth."""
	d = 3.0
	n = secs(d)
	t = clock(n)
	jet = moving(rng.standard_normal(n), lambda t, f: (peak(f, hz(0), 0.06) + 0.8 * peak(f, hz(7), 0.06) + 0.5 * peak(f, hz(12), 0.07) + 0.35 * peak(f, 800, 0.9) + 0.6 * peak(f, 150, 0.5)) * (f / 400 + 0.1) ** -0.4, 4096, True)
	drone = sum(a * np.sin(2 * np.pi * (round(f * 3) / 3) * t + p) for f, a, p in [(hz(-24), 1, 0), (hz(-24) + 0.67, 0.7, 1), (hz(-12), 0.6, 2), (hz(-5), 0.35, 3)])
	return at(jet * np.exp(0.3 * wander(n, 18, rng)), -8) + at(warm(drone, 1.5) * (1 + 0.25 * np.sin(2 * np.pi * 24 * t)), -10)


def spirit(rng, v):
	"""Somebody hums, not quite in the room."""
	d = 6.0
	n = secs(d)
	t = clock(n)
	a = choir([hz(0)], n, rng, "oo", 2, True, 0.25) * (0.5 + 0.5 * np.sin(2 * np.pi * t / d * 2)) ** 1.5
	b = choir([hz(3)], n, rng, "oo", 2, True, 0.25) * (0.5 - 0.5 * np.sin(2 * np.pi * t / d * 2)) ** 1.5
	return at(a + 0.8 * b, -8)


def hall(rng, v):
	"""The room itself at night: air far up, and a pipe somewhere that the draught finds."""
	d = 12.0
	n = secs(d)
	t = clock(n)
	turn = 2 * np.pi / d
	middle = rng.standard_normal(n)
	def side(p):
		x = 0.75 * middle + 0.66 * rng.standard_normal(n)
		def gain(t, f):
			draught = 0.5 + 0.5 * np.sin(turn * t + p)
			return (f / 90 + 0.35) ** -1.35 * (1 - np.exp(-(f / 45) ** 2)) + (0.05 + 0.16 * draught ** 2) * peak(f, hz(-24), 0.035) + (0.03 + 0.08 * (1 - draught) ** 2) * peak(f, hz(-17), 0.03) + 0.022 * peak(f, hz(-5), 0.03)
		return moving(x, gain, 8192, True) * (1 + 0.22 * np.sin(turn * 2 * t + p * 2) + 0.12 * np.sin(turn * 5 * t + p))
	return np.stack([side(0.0), side(1.4)], axis=1)


# --- the list --------------------------------------------------------------
# name: (what makes it, how many, how much hall, longest in seconds, most of its
# energy that may lie between 2.5 and 5 kHz)

ONCE = {
	"word_gather": (word_gather, 3, 0.10, 0.7, 0.05), "word_kindle": (word_kindle, 3, 0.12, 0.8, 0.05), "word_freeze": (word_freeze, 3, 0.16, 1.0, 0.10),
	"word_charge": (word_charge, 3, 0.10, 0.6, 0.07), "word_chill": (word_chill, 3, 0.0, 0.22, 0.05), "word_shell": (word_shell, 3, 0.10, 0.6, 0.05),
	"word_pierce": (word_pierce, 3, 0.12, 0.5, 0.08), "word_split": (word_split, 3, 0.12, 0.75, 0.05), "word_push": (word_push, 3, 0.10, 0.6, 0.05),
	"word_pull": (word_pull, 3, 0.10, 0.6, 0.05), "word_spin": (word_spin, 3, 0.12, 0.75, 0.05), "word_root": (word_root, 3, 0.12, 0.8, 0.05),
	"gather_thin": (gather_thin, 2, 0.08, 0.5, 0.05), "gather_none": (gather_none, 1, 0.05, 0.5, 0.05),
	"chill_done": (chill_done, 1, 0.15, 0.4, 0.1), "hands_cool": (hands_cool, 1, 0.2, 1.0, 0.05), "burst": (burst, 1, 0.3, 1.9, 0.08), "too_small": (too_small, 1, 0.05, 0.25, 0.05), "fizzle": (fizzle, 2, 0.12, 0.7, 0.05),
	"release_small": (release_small, 3, 0.18, 0.9, 0.05), "release_mid": (release_mid, 2, 0.25, 1.4, 0.05), "release_great": (release_great, 1, 0.4, 2.6, 0.05), "foe_great": (foe_great, 1, 0.35, 2.0, 0.05),
	"pass": (passing, 2, 0.12, 0.8, 0.05), "dash": (dash, 2, 0.12, 0.55, 0.05), "land": (land, 1, 0.1, 0.3, 0.05), "planted": (planted, 1, 0.3, 1.1, 0.05), "risen": (risen, 1, 0.35, 2.4, 0.05), "shaken": (shaken, 1, 0.15, 0.55, 0.06), "swallowed": (swallowed, 1, 0.12, 0.5, 0.05),
	"ignite": (ignite, 2, 0.15, 0.8, 0.05), "quench": (quench, 2, 0.15, 0.8, 0.10), "drip": (drip, 1, 0.25, 0.9, 0.05), "boil": (boil, 1, 0.12, 0.9, 0.05), "freeze_over": (freeze_over, 1, 0.3, 1.3, 0.10),
	"shell_crack": (shell_crack, 3, 0.18, 0.55, 0.10), "clash": (clash, 1, 0.35, 1.7, 0.10),
	"shield_raise": (shield_raise, 1, 0.22, 1.2, 0.06), "shield_draw": (shield_draw, 1, 0.18, 0.9, 0.06), "shield_mend": (shield_mend, 1, 0.18, 0.9, 0.06), "shield_lower": (shield_lower, 1, 0.15, 0.6, 0.05),
	"shield_hit": (shield_hit, 3, 0.3, 1.2, 0.08), "shield_break": (shield_break, 1, 0.4, 2.3, 0.12),
	"hurt_small": (hurt_small, 2, 0.05, 0.5, 0.03), "hurt_mid": (hurt_mid, 2, 0.1, 0.8, 0.03), "hurt_great": (hurt_great, 1, 0.25, 1.9, 0.03), "sear": (sear, 2, 0.05, 0.4, 0.05), "strike": (strike, 3, 0.12, 0.45, 0.06),
	"raw": (raw, 2, 0.25, 1.1, 0.05),
	"fire_small": (fire_small, 3, 0.22, 1.1, 0.05), "fire_mid": (fire_mid, 3, 0.35, 2.2, 0.05), "fire_great": (fire_great, 1, 0.6, 4.6, 0.05),
	"ice_small": (ice_small, 3, 0.22, 0.9, 0.14), "ice_mid": (ice_mid, 2, 0.4, 2.2, 0.14), "ice_great": (ice_great, 1, 0.6, 4.2, 0.12),
	"bolt_tiny": (bolt_tiny, 3, 0.08, 0.25, 0.10), "bolt_small": (bolt_small, 3, 0.2, 0.7, 0.12), "bolt_mid": (bolt_mid, 3, 0.4, 1.9, 0.10), "bolt_great": (bolt_great, 1, 0.6, 4.8, 0.08),
	"steam_small": (steam_small, 2, 0.15, 0.8, 0.07), "steam_mid": (steam_mid, 2, 0.3, 1.8, 0.07), "steam_great": (steam_great, 1, 0.5, 3.6, 0.06),
	"water_small": (water_small, 2, 0.2, 0.9, 0.06), "water_mid": (water_mid, 2, 0.35, 2.0, 0.06), "water_great": (water_great, 1, 0.5, 3.8, 0.05),
	"plasma_mid": (plasma_mid, 2, 0.4, 2.1, 0.08), "plasma_great": (plasma_great, 1, 0.6, 4.6, 0.06),
	"count": (count, 1, 0.35, 1.6, 0.05), "fight": (fight, 1, 0.5, 3.2, 0.05), "round_won": (round_won, 1, 0.5, 3.6, 0.05), "round_lost": (round_lost, 1, 0.5, 3.4, 0.05),
	"start_word": (start_word, 1, 0.25, 1.0, 0.05), "word_made": (word_made, 1, 0.35, 1.8, 0.08),
}

# Samples a second. Hardly anything here has much above 12 kHz, and what has no highs
# at all needs half as many.
PLAIN = 32000

# name: (what makes it, samples a second)
LOOPS = {
	"bed_fire": (bed_fire, 22050), "bed_ice": (bed_ice, 32000), "bed_bolt": (bed_bolt, 22050), "bed_water": (bed_water, 22050),
	"hum": (hum, 22050), "tense": (tense, 22050), "howl": (howl, 22050), "beam": (beam, 22050), "spirit": (spirit, 16000), "hall": (hall, 16000),
}


def build(job):
	name, v = job
	rng = np.random.default_rng([zlib.crc32(name.encode()), v])
	if name in LOOPS:
		make, rate = LOOPS[name]
		save(name, make(rng, v), LOUD[name], rate, True)
		return name
	make, many, wet, longest, sharp = ONCE[name]
	x = mellow(in_hall(make(rng, v), wet, longest), sharp)
	x = tint(x, lambda f: 1 - 0.45 / (1 + (f / 58) ** 4))      # the lowest octave eats loudness and hardly anybody hears it
	file = name if many == 1 else "%s_%d" % (name, v + 1)
	save(file, x, LOUD[name], PLAIN)
	return file


def main():
	wanted = sys.argv[1:]
	jobs = [(n, 0) for n in LOOPS] + [(n, v) for n in ONCE for v in range(ONCE[n][1])]
	jobs = [j for j in jobs if not wanted or any(j[0].startswith(w) for w in wanted)]
	os.makedirs(OUT, exist_ok=True)
	with Pool(2) as pool:
		for i, file in enumerate(pool.imap_unordered(build, jobs), 1):
			print("%3d/%d  %s" % (i, len(jobs), file), flush=True)


if __name__ == "__main__":
	main()
