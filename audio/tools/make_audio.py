"""Makes every sound in Illustro: the effects, the text blip, the title song,
the four music layers in a version for each room, and the rain loop. Run from the repository root:

    uv run --with numpy python audio/tools/make_audio.py RAIN_SOURCE.ogg

Effects and the blip come from a small sfxr-style retro sound generator (wave
type, envelope with punch, frequency slide, vibrato, low- and high-pass filter),
defined in the "Generator" section. The theme is written note by note in the
"Theme" section and rendered as four stems that play in sync and build with the
light: dark (a quiet, muffled lo-fi tune), candle (+ the melody on one lead),
lamp (+ bass and broken chords), lit (+ harmony, sparkle, and drums). VERSIONS
gives each room its own key, tempo, and lead instrument.

Rain source: "Rain" by ezwa, pdsounds.org record 682, released into the public
domain (no credit needed): https://commons.wikimedia.org/wiki/File:Rain_(1).ogg
Download: https://upload.wikimedia.org/wikipedia/commons/0/0e/Rain_%281%29.ogg

Needs numpy and ffmpeg (for the .ogg files).
"""

import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
ROOT = Path(__file__).resolve().parents[1]
rng = np.random.default_rng(1926)


# ---------------------------------------------------------------- Generator

def secs(d):
	return int(SR * d)


def osc(wave_type, freq, n, duty=0.5):
	"""Oscillator. freq is Hz, a number or an array of n per-sample values."""
	freq = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
	phase = np.cumsum(freq) / SR
	frac = phase % 1.0
	if wave_type == "square":
		return np.where(frac < duty, 1.0, -1.0)
	if wave_type == "saw":
		return 2.0 * frac - 1.0
	if wave_type == "tri":
		return 4.0 * np.abs(frac - 0.5) - 1.0
	if wave_type == "sine":
		return np.sin(2 * np.pi * phase)
	if wave_type == "noise":
		# sfxr noise: a new random value 32 times per period, so pitch colors it.
		steps = np.floor(phase * 32).astype(np.int64)
		values = rng.uniform(-1, 1, steps[-1] + 2)
		return values[steps]
	raise ValueError(wave_type)


def envelope(attack, sustain, decay, punch=0.0):
	"""sfxr envelope: linear attack, sustain (with an optional punch that fades), linear decay."""
	a = np.linspace(0, 1, secs(attack), endpoint=False)
	s = 1 + punch * np.linspace(1, 0, secs(sustain))
	d = np.linspace(1, 0, secs(decay))
	return np.concatenate([a, s, d])


def slide(f0, f1, n, curve=1.0):
	"""Frequency slide from f0 to f1 over n samples; curve > 1 slides late, < 1 early."""
	x = np.linspace(0, 1, n) ** curve
	return f0 * (f1 / f0) ** x


def vibrato(freq, depth, speed):
	n = len(freq)
	return freq * (1 + depth * np.sin(2 * np.pi * speed * np.arange(n) / SR))


def lowpass(x, cutoff):
	a = np.exp(-2 * np.pi * cutoff / SR)
	y = np.empty_like(x)
	acc = 0.0
	for i, v in enumerate(x):
		acc = (1 - a) * v + a * acc
		y[i] = acc
	return y


def highpass(x, cutoff):
	return x - lowpass(x, cutoff)


def voice(wave_type, freq, env, duty=0.5, vol=1.0):
	"""One sfxr voice: an oscillator shaped by an envelope."""
	n = len(env)
	if np.ndim(freq) and len(freq) != n:
		freq = np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(freq)), freq)
	return osc(wave_type, freq, n, duty) * env * vol


def mix(*parts):
	"""Mixes (offset_seconds, samples) pairs."""
	end = max(secs(off) + len(x) for off, x in parts)
	out = np.zeros(end)
	for off, x in parts:
		out[secs(off):secs(off) + len(x)] += x
	return out


def ding(freq, dur, vol, partials=((1, 1.0),), wave_type="sine"):
	"""A struck note with an exponential decay, for chimes and bells."""
	n = secs(dur)
	t = np.arange(n) / SR
	out = np.zeros(n)
	for ratio, amp in partials:
		out += osc(wave_type, freq * ratio, n) * amp * np.exp(-t * 4.5 * ratio ** 0.5 / dur)
	attack = np.minimum(1, t / 0.003)
	return out * attack * vol


def normalize(x, peak_db):
	x = x - np.mean(x)
	fade = min(secs(0.004), len(x) // 4)
	x[-fade:] *= np.linspace(1, 0, fade)
	return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)


def write_wav(path, x):
	path.parent.mkdir(parents=True, exist_ok=True)
	data = (np.clip(x, -1, 1) * 32767).astype("<i2")
	with wave.open(str(path), "wb") as w:
		w.setnchannels(1)
		w.setsampwidth(2)
		w.setframerate(SR)
		w.writeframes(data.tobytes())
	print("wrote", path.relative_to(ROOT.parent), "%.2fs" % (len(x) / SR))


def write_ogg(path, x):
	path.parent.mkdir(parents=True, exist_ok=True)
	data = (np.clip(x, -1, 1) * 32767).astype("<i2")
	subprocess.run(
		["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-",
		 "-ar", "22050", "-c:a", "libvorbis", "-q:a", "1", str(path)],
		input=data.tobytes(), check=True)
	print("wrote", path.relative_to(ROOT.parent), "%.2fs" % (len(x) / SR))


# ---------------------------------------------------------------- Effects

def match_strike():
	# A rough scratch along the box, then the flame catching with a soft whoosh.
	scratch = voice("noise", slide(2600, 1400, 100), envelope(0.005, 0.07, 0.06, punch=0.6))
	scratch = highpass(scratch, 1200)
	flare = voice("noise", slide(500, 900, 100, 0.5), envelope(0.08, 0.15, 0.35), vol=0.7)
	flare = lowpass(flare, 1800)
	pop = voice("square", slide(900, 300, 100), envelope(0.0, 0.01, 0.03), duty=0.3, vol=0.25)
	return normalize(mix((0, scratch), (0.1, pop), (0.1, flare)), -3)


def candle_tick():
	# A tiny soft tick, like wax giving way.
	tick = voice("square", slide(1500, 1100, 100), envelope(0.0, 0.006, 0.03), duty=0.25)
	snap = highpass(voice("noise", 4000, envelope(0.0, 0.003, 0.012), vol=0.6), 2000)
	return normalize(lowpass(mix((0, tick), (0, snap)), 5000), -9)


def book_open():
	# The cover thumps and the pages flap open, then a chime as someone steps out.
	thump = lowpass(voice("noise", 300, envelope(0.002, 0.03, 0.09, punch=0.8)), 600)
	flap = highpass(voice("noise", slide(1800, 900, 100), envelope(0.04, 0.06, 0.12), vol=0.45), 900)
	notes = [(0.18, 76), (0.27, 83), (0.36, 88)]  # E5, B5, E6
	chime = [(t, ding(440 * 2 ** ((m - 69) / 12), 1.2, 0.33, ((1, 1.0), (2, 0.25)), "tri"))
		for t, m in notes]
	return normalize(mix((0, thump), (0.03, flap), *chime), -3)


def page_rustle():
	# Paper turning: a few soft brushes of filtered noise.
	parts = []
	for off, dur, vol in [(0.0, 0.10, 0.6), (0.08, 0.16, 1.0), (0.24, 0.12, 0.7), (0.34, 0.2, 0.45)]:
		brush = voice("noise", slide(2600, 1500, 100), envelope(dur * 0.3, dur * 0.2, dur * 0.5), vol=vol)
		parts.append((off, highpass(lowpass(brush, 4500), 700)))
	return normalize(mix(*parts), -6)


def screen_on():
	# An old monitor waking: a click, a rising hum, and a faint high whine.
	click = highpass(voice("noise", 5000, envelope(0.0, 0.004, 0.02)), 1500)
	rise = voice("square", slide(60, 520, 100, 0.6), envelope(0.02, 0.35, 0.25), duty=0.25, vol=0.35)
	rise = lowpass(rise, 2200)
	whine = voice("sine", vibrato(np.full(secs(0.6), 3900.0), 0.004, 9), envelope(0.15, 0.25, 0.2), vol=0.08)
	return normalize(mix((0, click), (0.02, rise), (0.12, whine)), -4)


def wrong():
	# A soft, low thud: nothing harsh, just no.
	body = voice("sine", slide(150, 55, 100, 0.7), envelope(0.002, 0.04, 0.22, punch=0.5))
	knock = voice("tri", slide(110, 70, 100), envelope(0.0, 0.03, 0.12), vol=0.5)
	dust = lowpass(voice("noise", 400, envelope(0.0, 0.02, 0.08), vol=0.25), 500)
	return normalize(mix((0, body), (0, knock), (0, dust)), -3)


def lock_click():
	# The bolt: a small click, then a heavier clack as it turns.
	def click(freq, vol):
		metal = voice("square", slide(freq, freq * 0.7, 100), envelope(0.0, 0.004, 0.03), duty=0.2, vol=0.5)
		snap = highpass(voice("noise", 6000, envelope(0.0, 0.003, 0.02)), 2500)
		return mix((0, metal), (0, snap)) * vol
	clunk = lowpass(voice("noise", 300, envelope(0.0, 0.01, 0.06)), 700) * 0.6
	return normalize(mix((0, click(2400, 0.6)), (0.09, click(1500, 1.0)), (0.09, clunk)), -3)


def desk_bell():
	# A brass service bell: inharmonic partials ringing out.
	bell = ding(1318.5, 1.8, 1.0, ((1, 1.0), (2.76, 0.45), (5.4, 0.2), (8.9, 0.08)))
	strike = highpass(voice("noise", 8000, envelope(0.0, 0.002, 0.01), vol=0.4), 3000)
	return normalize(mix((0, bell), (0, strike)), -3)


def wind_gust():
	# A gust through the open window: a swell of low wind, and loose papers
	# fluttering in it.
	n = secs(0.9)
	swell = np.sin(np.linspace(0, np.pi, n)) ** 1.5
	wind = lowpass(lowpass(osc("noise", 600, n), 700), 900) * swell
	parts = [(0, wind * 1.4)]
	for off in [0.18, 0.26, 0.31, 0.38, 0.47, 0.55, 0.62]:
		flap = voice("noise", slide(2200, 1300, 100), envelope(0.005, 0.02, 0.05), vol=rng.uniform(0.25, 0.5))
		parts.append((off, highpass(lowpass(flap, 4000), 900)))
	return normalize(mix(*parts), -4)


def window_close():
	# A heavy old sash slides down and thuds shut, and the rain behind it goes muffled.
	slide_down = lowpass(voice("noise", 500, envelope(0.05, 0.18, 0.05), vol=0.35), 1200)
	thud = voice("sine", slide(120, 48, 100, 0.6), envelope(0.0, 0.05, 0.3, punch=0.6))
	knock = lowpass(voice("noise", 800, envelope(0.0, 0.015, 0.08), vol=0.6), 1500)
	rattle = voice("square", slide(700, 500, 100), envelope(0.0, 0.01, 0.06), duty=0.3, vol=0.12)
	# Rain loud through the open window, then cut to a dull patter at the thud.
	n = secs(1.1)
	hit = secs(0.28)
	rain_open = highpass(osc("noise", 3000, n), 500) * 0.12
	rain_shut = lowpass(lowpass(osc("noise", 800, n), 500), 600) * 0.25
	gate = np.ones(n)
	gate[hit:] = 0
	tail = np.linspace(1, 0, n - hit) ** 2
	rain = rain_open * gate + np.concatenate([np.zeros(hit), rain_shut[hit:] * tail])
	return normalize(mix((0, rain), (0, slide_down), (0.28, thud), (0.28, knock), (0.3, rattle)), -3)


# Story overlay moments.

def librarian_steps():
	# Three soft footsteps on a wooden floor as she appears.
	parts = []
	for i, off in enumerate([0.0, 0.36, 0.72]):
		step = lowpass(voice("noise", 300, envelope(0.004, 0.03, 0.12), vol=0.8 - i * 0.1), 500)
		heel = lowpass(voice("noise", 1500, envelope(0.0, 0.006, 0.03), vol=0.2), 2500)
		parts += [(off, step), (off + 0.05, heel)]
	return normalize(mix(*parts), -8)


def lights_up():
	# A warm swell as the lamps come on: a slow major chord with a rising hum.
	n = secs(1.8)
	env = envelope(0.9, 0.3, 0.6)
	chord = sum(voice("sine", hz(m), env, vol=v) for m, v in [(57, 0.5), (61, 0.35), (64, 0.35), (69, 0.25)])
	glow = voice("tri", vibrato(np.full(n, hz(81)), 0.003, 5), env, vol=0.06)
	hum = lowpass(voice("square", slide(60, 120, 100, 0.5), envelope(0.6, 0.6, 0.6), duty=0.5, vol=0.06), 600)
	return normalize(mix((0, chord), (0, glow), (0, hum)), -5)


def book_fall():
	# A book drops and thumps open on the floor, its pages flapping.
	thump = lowpass(voice("noise", 250, envelope(0.002, 0.04, 0.14, punch=0.8)), 450)
	body = voice("sine", slide(110, 60, 100), envelope(0.0, 0.03, 0.1), vol=0.5)
	flap = highpass(voice("noise", slide(1800, 900, 100), envelope(0.02, 0.05, 0.12), vol=0.4), 900)
	return normalize(mix((0, thump), (0, body), (0.06, flap)), -3)


def crumbs():
	# A tiny crunch.
	parts = [(off, highpass(voice("noise", 5000, envelope(0.0, 0.004, 0.02), vol=rng.uniform(0.4, 1)), 2000))
		for off in [0.0, 0.025, 0.045, 0.08, 0.11]]
	return normalize(mix(*parts), -10)


def door_unlock():
	# A big old lock: the key grinds round, then a heavy bolt clunks back.
	grind = lowpass(highpass(voice("noise", 1200, envelope(0.02, 0.15, 0.05), vol=0.3), 500), 2500)
	click = mix((0, voice("square", slide(1400, 900, 100), envelope(0.0, 0.004, 0.03), duty=0.2, vol=0.5)),
		(0, highpass(voice("noise", 5000, envelope(0.0, 0.003, 0.02)), 2500)))
	clunk = lowpass(voice("noise", 250, envelope(0.0, 0.02, 0.12)), 500)
	thud = voice("sine", slide(140, 70, 100), envelope(0.0, 0.03, 0.12), vol=0.6)
	return normalize(mix((0, grind), (0.2, click), (0.24, clunk), (0.24, thud)), -3)


def box_open():
	# Two cardboard flaps folded back.
	parts = []
	for off in [0.0, 0.22]:
		flap = lowpass(highpass(voice("noise", 900, envelope(0.01, 0.04, 0.1)), 250), 1600)
		parts += [(off, flap), (off, voice("sine", slide(160, 100, 100), envelope(0.0, 0.02, 0.06), vol=0.3))]
	return normalize(mix(*parts), -5)


def bucket():
	# A tin bucket scraped across the floor and set upright with a clank.
	scrape = highpass(lowpass(voice("noise", 1500, envelope(0.03, 0.1, 0.04), vol=0.3), 3000), 600)
	clank = ding(430, 0.6, 0.6, ((1, 1.0), (2.32, 0.6), (3.9, 0.35), (5.6, 0.15)), "sine")
	thud = lowpass(voice("noise", 300, envelope(0.0, 0.015, 0.06), vol=0.5), 500)
	return normalize(mix((0, scrape), (0.16, clank), (0.16, thud)), -5)


def straw_rustle():
	# Dry straw crackling as something moves through it.
	parts = [(rng.uniform(0, 0.5), highpass(lowpass(
		voice("noise", 3000, envelope(0.003, 0.01, rng.uniform(0.02, 0.06)), vol=rng.uniform(0.3, 1)), 6000), 1200))
		for _ in range(18)]
	bed = highpass(lowpass(voice("noise", 2000, envelope(0.1, 0.25, 0.2), vol=0.12), 4000), 800)
	return normalize(mix((0, bed), *parts), -7)


def key_toss():
	# A key lands on the floor and clinks to rest.
	parts = [(off, ding(2900, 0.25, vol, ((1, 1.0), (2.7, 0.4), (5.1, 0.2)), "sine"))
		for off, vol in [(0.0, 1.0), (0.13, 0.6), (0.22, 0.4), (0.28, 0.25)]]
	return normalize(mix(*parts), -8)


def cabinet_open():
	# A metal drawer rolls out on its runners and stops with a clank.
	roll = lowpass(voice("noise", 400, envelope(0.03, 0.35, 0.05), vol=0.5), 900)
	ticks = [(0.03 + i * 0.045, highpass(voice("noise", 4000, envelope(0.0, 0.003, 0.01), vol=0.25), 2000))
		for i in range(8)]
	clank = ding(620, 0.35, 0.5, ((1, 1.0), (2.6, 0.5), (4.3, 0.2)), "sine")
	return normalize(mix((0, roll), *ticks, (0.42, clank)), -5)


def keypad_beep():
	# A cheerful two-tone accept beep.
	beep = lambda f: voice("square", f, envelope(0.002, 0.07, 0.03), duty=0.5, vol=0.5)
	return normalize(lowpass(mix((0, beep(hz(84))), (0.11, beep(hz(91)))), 5000), -9)


def dial_lock():
	# Tumblers clicking into place, then the shackle springs open.
	tick = lambda f: mix((0, voice("square", f, envelope(0.0, 0.003, 0.015), duty=0.2, vol=0.5)),
		(0, highpass(voice("noise", 6000, envelope(0.0, 0.002, 0.01), vol=0.4), 3000)))
	parts = [(i * 0.08, tick(1800 + i * 150)) for i in range(4)]
	spring = ding(1500, 0.25, 0.3, ((1, 1.0), (2.4, 0.4)), "sine")
	clack = lowpass(voice("noise", 600, envelope(0.0, 0.01, 0.05), vol=0.6), 1200)
	return normalize(mix(*parts, (0.38, clack), (0.38, spring)), -5)


def folio_open():
	# A heavy folio: the old spine creaks, the cover turns over softly, and it lands flat.
	n = secs(0.4)
	creak_freq = slide(170, 120, n) * (1 + 0.25 * (np.sin(2 * np.pi * 31 * np.arange(n) / SR) > 0))
	creak = lowpass(voice("square", creak_freq, envelope(0.04, 0.26, 0.1), duty=0.15, vol=0.35), 900)
	turn = lowpass(highpass(voice("noise", 800, envelope(0.12, 0.08, 0.12), vol=0.18), 300), 1200)
	land = lowpass(voice("noise", 200, envelope(0.0, 0.05, 0.2, punch=0.6)), 400)
	body = voice("sine", slide(90, 50, 100), envelope(0.0, 0.05, 0.15), vol=0.5)
	return normalize(mix((0, creak), (0.3, turn), (0.6, land), (0.6, body)), -3)


def door_buzz():
	# A short, flat denial buzz.
	n = secs(0.35)
	buzz = voice("square", 110, envelope(0.003, 0.3, 0.04), duty=0.5) + voice("saw", 116, envelope(0.003, 0.3, 0.04), vol=0.5)
	return normalize(lowpass(buzz, 1800), -10)


def plug_in():
	# A plug pushed home: a short rub of prongs, a solid click, and a faint low hum.
	rub = lowpass(highpass(voice("noise", 1200, envelope(0.03, 0.06, 0.02), vol=0.35), 600), 2000)
	click = mix((0, lowpass(voice("square", slide(900, 600, 100), envelope(0.0, 0.004, 0.03), duty=0.3, vol=0.5), 2500)),
		(0, lowpass(voice("noise", 500, envelope(0.0, 0.01, 0.04), vol=0.6), 900)))
	hum = lowpass(voice("square", 60, envelope(0.03, 0.3, 0.2), vol=0.25), 400)
	return normalize(mix((0, rub), (0.11, click), (0.13, hum)), -6)


def books_shelve():
	# Two books eased onto a shelf: a soft slide of paper on wood, then a gentle knock.
	parts = []
	for off in [0.0, 0.5]:
		slide_in = lowpass(lowpass(highpass(voice("noise", 600, envelope(0.12, 0.16, 0.06), vol=0.5), 200), 900), 1200)
		knock = lowpass(voice("noise", 200, envelope(0.003, 0.012, 0.06), vol=0.6), 400)
		parts += [(off, slide_in), (off + 0.32, knock)]
	return normalize(mix(*parts), -7)


def mouse_squeak():
	# A startled squeak, a second smaller one, and claws skittering away across wood.
	def squeak(dur, vol):
		n = secs(dur)
		freq = vibrato(np.interp(np.linspace(0, 1, n), [0, 0.3, 1], [2600, 3900, 3100]), 0.02, 38)
		return lowpass(voice("square", freq, envelope(0.005, dur * 0.5, dur * 0.5 - 0.005), duty=0.25, vol=vol), 6000)
	parts = [(0, squeak(0.13, 1.0)), (0.16, squeak(0.08, 0.6))]
	for i in range(14):
		off = 0.22 + i * 0.035 + rng.uniform(0, 0.01)
		tick = highpass(voice("noise", 5000, envelope(0.0, 0.002, 0.012), vol=0.5 * (1 - i / 16)), 2500)
		parts.append((off, tick))
	return normalize(mix(*parts), -7)


def shelf_rattle():
	# An angry stomp on the floorboards, then the wooden shelves and their books
	# knocking against each other as they rattle and settle.
	stomp = voice("sine", slide(110, 42, 100, 0.6), envelope(0.006, 0.05, 0.22))
	boom = lowpass(lowpass(voice("noise", 200, envelope(0.004, 0.03, 0.1), vol=0.6), 350), 350)
	heel = ding(210, 0.12, 0.6, ((1, 1.0), (2.3, 0.4), (3.7, 0.2)), "tri")
	scuff = highpass(lowpass(voice("noise", 1500, envelope(0.002, 0.01, 0.04), vol=0.35), 2500), 700)
	parts = [(0, stomp), (0, boom), (0, heel), (0, scuff)]
	t = 0.09
	for i in range(14):
		fade = 1 - i / 15
		wood = ding(rng.uniform(380, 720), 0.07, 0.5 * fade, ((1, 1.0), (2.4, 0.35)), "tri")
		parts.append((t, lowpass(wood, 2000)))
		if i % 4 == 1:
			parts.append((t + 0.012, lowpass(voice("noise", 600, envelope(0.0, 0.01, 0.04), vol=0.25 * fade), 900)))
		t += rng.uniform(0.03, 0.05)
	return normalize(mix(*parts), -3)


# Supply closet close-ups and search reactions: short and quiet, to sit under
# the closet's lo-fi dark layer.

def match_scratch():
	# A dry scratch of the head along the striker that doesn't catch.
	grit = [(i * 0.012 + rng.uniform(0, 0.004), highpass(voice("noise", 4000, envelope(0.0, 0.002, 0.008),
		vol=rng.uniform(0.3, 0.8)), 1800)) for i in range(12)]
	rasp = highpass(lowpass(voice("noise", slide(2400, 1600, 100), envelope(0.01, 0.1, 0.04), vol=0.4), 4500), 900)
	return normalize(mix((0, rasp), *grit), -12)


def match_fizzle():
	# A lit match dying: a soft hiss that sputters out, with a last wisp.
	n = secs(0.6)
	hiss = lowpass(highpass(osc("noise", 3000, n), 1200), 4000) * np.linspace(1, 0, n) ** 2 * 0.4
	pops = [(rng.uniform(0.05, 0.4), lowpass(voice("noise", 1500, envelope(0.0, 0.003, 0.015), vol=0.5), 2500))
		for _ in range(4)]
	return normalize(mix((0, hiss), *pops), -14)


def matchbox_slide():
	# A fresh matchbox slides into view and its tray rattles once.
	glide = lowpass(highpass(voice("noise", 900, envelope(0.04, 0.16, 0.06), vol=0.4), 300), 1800)
	rattle = [(0.24 + i * 0.03, lowpass(voice("noise", 1200, envelope(0.0, 0.003, 0.02), vol=0.5 - i * 0.1), 2500))
		for i in range(4)]
	stop = lowpass(voice("noise", 300, envelope(0.0, 0.01, 0.05), vol=0.5), 600)
	return normalize(mix((0, glide), (0.25, stop), *rattle), -8)


def wick_catch():
	# A soft whoomp as the wick takes the flame, then a warm flutter.
	whoomp = lowpass(voice("noise", slide(300, 700, 100, 0.5), envelope(0.04, 0.08, 0.3), vol=0.8), 900)
	body = voice("sine", slide(80, 120, 100), envelope(0.03, 0.06, 0.2), vol=0.35)
	return normalize(mix((0, whoomp), (0, body)), -9)


def clips_scatter():
	# Paper clips skittering under a fingertip: tiny metal ticks spreading out.
	parts = [(rng.uniform(0, 0.3) ** 1.3, ding(rng.uniform(3200, 4800), 0.06, rng.uniform(0.3, 0.8),
		((1, 1.0), (2.7, 0.3)), "sine")) for _ in range(12)]
	return normalize(mix(*parts), -14)


def clips_snap():
	# Clips jumping onto the magnet: a quick run of tinkling snaps.
	parts = []
	for i in range(5):
		off = i * 0.035 + rng.uniform(0, 0.01)
		parts.append((off, ding(rng.uniform(2800, 3600), 0.12, 0.7, ((1, 1.0), (2.4, 0.4)), "sine")))
		parts.append((off, highpass(voice("noise", 6000, envelope(0.0, 0.002, 0.008), vol=0.4), 3000)))
	return normalize(mix(*parts), -12)


def spray_mist():
	# One squeeze of a spray bottle: a trigger click and a short soft hiss.
	click = lowpass(voice("square", 900, envelope(0.0, 0.003, 0.015), duty=0.3, vol=0.4), 2500)
	hiss = lowpass(highpass(voice("noise", 6000, envelope(0.02, 0.1, 0.18), vol=0.6), 2500), 4500)
	return normalize(mix((0, click), (0.02, hiss)), -17)


def candles_knock():
	# Wax sticks knocking together: dull, soft taps.
	parts = [(off, lowpass(ding(rng.uniform(700, 1000), 0.05, vol, ((1, 1.0), (2.2, 0.3)), "tri"), 1800))
		for off, vol in [(0.0, 1.0), (0.07, 0.7), (0.11, 0.5), (0.2, 0.6)]]
	return normalize(mix(*parts), -12)


def bucket_tip():
	# The tin bucket tipped onto its side with a hollow clunk and a short roll,
	# then set back upright with a lighter clank.
	tip = ding(380, 0.4, 0.6, ((1, 1.0), (2.32, 0.5), (3.9, 0.25)), "sine")
	roll = lowpass(voice("noise", 600, envelope(0.02, 0.12, 0.06), vol=0.25), 1200)
	upright = ding(430, 0.3, 0.4, ((1, 1.0), (2.32, 0.5), (3.9, 0.2)), "sine")
	thud = lowpass(voice("noise", 250, envelope(0.0, 0.01, 0.05), vol=0.5), 500)
	return normalize(lowpass(mix((0, tip), (0, thud), (0.05, roll), (0.55, upright), (0.55, thud * 0.6)), 4000), -11)


def flashlight_click():
	# A dead flashlight: a switch click, a weak buzz that flickers, then nothing.
	click = mix((0, lowpass(voice("square", slide(1600, 1100, 100), envelope(0.0, 0.003, 0.02), duty=0.25, vol=0.6), 2000)),
		(0, highpass(voice("noise", 5000, envelope(0.0, 0.002, 0.01), vol=0.3), 2500)))
	n = secs(0.45)
	flicker = (np.sin(2 * np.pi * 9 * np.arange(n) / SR) > -0.3) * np.linspace(1, 0, n) ** 1.5
	buzz = lowpass(osc("square", 120, n, 0.3) * flicker * 0.12, 900)
	return normalize(mix((0, click), (0.04, buzz)), -15)


def papers_fan():
	# A thumb riffling through a stack of damp papers.
	parts = [(i * 0.028, highpass(lowpass(voice("noise", 1800, envelope(0.002, 0.008, 0.03),
		vol=0.4 + 0.5 * np.sin(np.pi * i / 13)), 3000), 500)) for i in range(14)]
	return normalize(mix(*parts), -12)


def drawer_slide():
	# A small wooden catalog drawer sliding out on its runners, with a soft stop.
	glide = lowpass(highpass(voice("noise", 500, envelope(0.02, 0.12, 0.04), vol=0.4), 200), 1200)
	stop = lowpass(ding(320, 0.08, 0.6, ((1, 1.0), (2.3, 0.3)), "tri"), 1500)
	return normalize(mix((0, glide), (0.17, stop)), -11)


def magnet_tick():
	# The magnet catching the steel ring through the glass: one bright metal tick.
	tick = ding(2600, 0.15, 1.0, ((1, 1.0), (2.76, 0.35), (5.4, 0.1)), "sine")
	tap = highpass(voice("noise", 6000, envelope(0.0, 0.002, 0.006), vol=0.4), 3000)
	return normalize(lowpass(mix((0, tick), (0, tap)), 4500), -16)


def ring_stop():
	# The ring stopping against a wooden divider: a dull knock.
	knock = lowpass(ding(260, 0.07, 1.0, ((1, 1.0), (2.1, 0.3)), "tri"), 1200)
	return normalize(knock, -12)


def key_slide():
	# The brass key sliding out through the slot: a metal scrape ending in a ring.
	scrape = highpass(lowpass(voice("noise", 2500, envelope(0.03, 0.2, 0.04), vol=0.35), 4000), 1200)
	ring = ding(2200, 0.25, 0.4, ((1, 1.0), (2.7, 0.3)), "sine")
	return normalize(mix((0, scrape), (0.26, ring)), -12)


def false_bottom():
	# The false bottom of the tray clicking open: a small latch and a hollow knock.
	latch = mix((0, lowpass(voice("square", slide(1300, 900, 100), envelope(0.0, 0.003, 0.02), duty=0.25, vol=0.5), 2500)),
		(0, highpass(voice("noise", 5000, envelope(0.0, 0.002, 0.01), vol=0.3), 2500)))
	knock = lowpass(ding(220, 0.12, 0.7, ((1, 1.0), (1.9, 0.4)), "tri"), 1000)
	return normalize(mix((0, latch), (0.06, knock)), -11)


def page_unfold():
	# A folded page lifted out and opened: two soft creases of paper.
	parts = [(off, highpass(lowpass(voice("noise", slide(2200, 1400, 100), envelope(0.02, 0.04, 0.08), vol=vol), 3500), 600))
		for off, vol in [(0.0, 0.7), (0.16, 1.0)]]
	return normalize(mix(*parts), -13)


# Whitmore Collection sorting puzzle (place_items).

def specimen_tick():
	# A specimen settling into a velvet-lined hole: a soft, muted tick.
	tick = lowpass(ding(1400, 0.06, 1.0, ((1, 1.0), (2.3, 0.3)), "tri"), 2500)
	pad = lowpass(voice("noise", 300, envelope(0.002, 0.01, 0.04), vol=0.4), 600)
	return normalize(mix((0, tick), (0, pad)), -15)


def lid_latch():
	# The glass lid swings down, meets the case with a glassy knock, and latches.
	swing = lowpass(highpass(voice("noise", 800, envelope(0.06, 0.08, 0.04), vol=0.25), 300), 1500)
	glass = ding(1750, 0.35, 0.5, ((1, 1.0), (2.76, 0.3), (5.1, 0.1)), "sine")
	knock = lowpass(ding(240, 0.1, 0.7, ((1, 1.0), (2.1, 0.3)), "tri"), 1200)
	latch = mix((0, lowpass(voice("square", slide(1300, 900, 100), envelope(0.0, 0.003, 0.02), duty=0.25, vol=0.5), 2500)),
		(0, highpass(voice("noise", 5000, envelope(0.0, 0.002, 0.01), vol=0.3), 2500)))
	pins = [(0.42 + i * 0.06, ding(3000 + i * 250, 0.05, 0.3, ((1, 1.0), (2.6, 0.3)), "sine")) for i in range(2)]
	return normalize(lowpass(mix((0, swing), (0.18, knock), (0.18, glass), (0.3, latch), *pins), 5000), -10)


def lid_spring():
	# The lid touches down, then springs back open with a soft boing and a rattle of glass.
	knock = lowpass(ding(240, 0.08, 0.6, ((1, 1.0), (2.1, 0.3)), "tri"), 1200)
	boing = lowpass(voice("tri", vibrato(slide(220, 330, secs(0.3), 0.5), 0.06, 14), envelope(0.005, 0.12, 0.18), vol=0.5), 1800)
	rattle = [(0.08 + i * 0.05, ding(1750, 0.08, 0.25 - i * 0.06, ((1, 1.0), (2.76, 0.3)), "sine")) for i in range(3)]
	return normalize(mix((0, knock), (0.03, boing), *rattle), -12)


# Children's section: Follow the Crumbs spots.

def chest_creak():
	# A wooden toy-chest hinge creaking as the lid rises.
	n = secs(0.5)
	freq = slide(180, 260, n, 0.7) * (1 + 0.3 * (np.sin(2 * np.pi * 26 * np.arange(n) / SR) > 0.2))
	creak = lowpass(voice("square", freq, envelope(0.05, 0.3, 0.15), duty=0.15, vol=0.5), 1400)
	return normalize(creak, -11)


def duck_squeak():
	# A rubber duck squeezed (squeak up) and released (squeak down), with a short echo.
	def squeak(f0, f1, dur):
		return lowpass(voice("square", vibrato(slide(f0, f1, secs(dur), 0.6), 0.03, 30), envelope(0.01, dur * 0.6, dur * 0.4 - 0.01),
			duty=0.35, vol=1.0), 3500)
	dry = mix((0, squeak(900, 1500, 0.16)), (0.2, squeak(1400, 800, 0.14)))
	return normalize(mix((0, dry), (0.12, dry * 0.35), (0.24, dry * 0.12)), -9)


def sawdust_patter():
	# A soft, dry patter of sawdust falling from the bear.
	parts = [(rng.uniform(0, 0.35) ** 1.2, lowpass(voice("noise", 2500, envelope(0.0, 0.003, 0.015),
		vol=rng.uniform(0.3, 0.8)), 3500)) for _ in range(22)]
	return normalize(mix(*parts), -15)


def curtain_swish():
	# The puppet-theater curtains swishing apart.
	swish = lowpass(highpass(voice("noise", slide(700, 1500, 100, 0.6), envelope(0.08, 0.1, 0.18), vol=0.6), 300), 2500)
	return normalize(swish, -12)


def puppet_clack(freq):
	# A wooden puppet clacking on its string.
	return normalize(mix((0, lowpass(ding(freq, 0.08, 1.0, ((1, 1.0), (2.4, 0.35)), "tri"), 2500)),
		(0.045, lowpass(ding(freq * 1.12, 0.06, 0.5, ((1, 1.0), (2.4, 0.3)), "tri"), 2500))), -11)


def puppet_clack_wolf():
	return puppet_clack(330)


def puppet_clack_red():
	return puppet_clack(880)


def puppet_clack_grandma():
	return puppet_clack(560)


def gingerbread_plink():
	# A crumb of gingerbread landing: one tiny plink.
	return normalize(ding(2400, 0.12, 1.0, ((1, 1.0), (2.7, 0.2)), "sine"), -15)


def beanbag_whump():
	# Sinking into the beanbag: a soft whump, then beads trickling and settling.
	whump = lowpass(voice("noise", 200, envelope(0.02, 0.06, 0.25), vol=1.0), 350)
	body = voice("sine", slide(90, 50, 100), envelope(0.01, 0.05, 0.2), vol=0.5)
	beads = [(0.15 + rng.uniform(0, 0.6) ** 1.5, lowpass(voice("noise", 3000, envelope(0.0, 0.002, 0.01),
		vol=rng.uniform(0.15, 0.4)), 3000)) for _ in range(40)]
	return normalize(mix((0, whump), (0, body), *beads), -9)


def beanbag_settle():
	# A small rustle of beads settling around you.
	beads = [(rng.uniform(0, 0.4) ** 1.3, lowpass(voice("noise", 3000, envelope(0.0, 0.002, 0.01),
		vol=rng.uniform(0.2, 0.5)), 3000)) for _ in range(18)]
	return normalize(mix(*beads), -16)


def rug_scrape():
	# A heavy rug corner dragged and folded back.
	scrape = lowpass(highpass(voice("noise", 900, envelope(0.05, 0.2, 0.12), vol=0.7), 200), 1400)
	flop = lowpass(voice("noise", 250, envelope(0.0, 0.02, 0.08), vol=0.5), 500)
	return normalize(mix((0, scrape), (0.33, flop)), -11)


def lens_glint():
	# The magnifying glass catching the light: two bright notes.
	glint = lambda m: ding(hz(m), 0.3, 0.6, ((1, 1.0), (2, 0.2)), "sine")
	return normalize(mix((0, glint(88)), (0.09, glint(95))), -14)


CRUMBS_EFFECTS = [
	"chest_creak", "duck_squeak", "sawdust_patter", "curtain_swish", "puppet_clack_wolf", "puppet_clack_red",
	"puppet_clack_grandma", "gingerbread_plink", "beanbag_whump", "beanbag_settle", "rug_scrape", "lens_glint",
]


# Computer bank power panel (balance_power).

def selector_click():
	# A chunky rotary selector snapping into its detent.
	snap = lowpass(voice("square", slide(700, 400, 100), envelope(0.0, 0.006, 0.04), duty=0.3, vol=0.6), 2200)
	body = lowpass(ding(180, 0.08, 0.7, ((1, 1.0), (2.2, 0.3)), "tri"), 1000)
	detent = highpass(voice("noise", 4000, envelope(0.0, 0.002, 0.008), vol=0.3), 2000)
	return normalize(mix((0, detent), (0, snap), (0.004, body)), -11)


def contact_dry():
	# A dry, dead click on a broken contact: no spark, no hum.
	click = lowpass(voice("noise", 1500, envelope(0.0, 0.003, 0.02), vol=0.7), 2000)
	tick = lowpass(voice("square", 500, envelope(0.0, 0.003, 0.015), duty=0.2, vol=0.3), 1500)
	return normalize(mix((0, click), (0, tick)), -14)


def breaker_trip():
	# The breaker kicking back on an overload: a firm clack and a low clunk, then a short power-down sag.
	clack = mix((0, lowpass(voice("square", slide(900, 500, 100), envelope(0.0, 0.005, 0.03), duty=0.25, vol=0.6), 2000)),
		(0, highpass(voice("noise", 4000, envelope(0.0, 0.002, 0.01), vol=0.3), 2000)))
	clunk = mix((0, lowpass(voice("noise", 250, envelope(0.0, 0.02, 0.12), vol=0.9), 450)),
		(0, voice("sine", slide(120, 60, 100), envelope(0.0, 0.03, 0.15), vol=0.6)))
	sag = lowpass(voice("square", slide(100, 50, 100, 0.6), envelope(0.0, 0.05, 0.25), duty=0.5, vol=0.12), 400)
	return normalize(mix((0, clack), (0.01, clunk), (0.03, sag)), -9)


def panel_hum():
	# The panel settling into balance: a low, steady mains hum that swells and fades.
	n = secs(0.9)
	env = envelope(0.2, 0.4, 0.3)
	hum = voice("square", np.full(n, 60.0), env, duty=0.5, vol=0.5) + voice("sine", np.full(n, 120.0), env, vol=0.4)
	return normalize(lowpass(hum, 500), -12)


POWER_EFFECTS = ["selector_click", "contact_dry", "breaker_trip", "panel_hum"]


def clips_rummage():
	# Fingers digging through a heap of paper clips: a soft shuffle with clusters of tiny metal ticks.
	bed = lowpass(highpass(voice("noise", 1500, envelope(0.05, 0.35, 0.15), vol=0.18), 600), 2500)
	parts = [(0, bed)]
	for burst in [0.0, 0.18, 0.36]:
		for _ in range(6):
			parts.append((burst + rng.uniform(0, 0.12), ding(rng.uniform(2800, 4200), 0.05, rng.uniform(0.2, 0.6),
				((1, 1.0), (2.6, 0.3)), "sine")))
	return normalize(lowpass(mix(*parts), 4500), -15)


def magnet_pull():
	# The magnet straining at the stuck ring: a jittery metal rattle for about
	# 0.36 s (the on-screen shudder), then a small clink as it pulls free.
	n = secs(0.36)
	jitter = (np.sin(2 * np.pi * 38 * np.arange(n) / SR) > 0.3) * np.linspace(0.5, 1, n)
	rattle = highpass(lowpass(osc("noise", 2500, n), 3500), 1000) * jitter * 0.25
	strain = lowpass(voice("square", slide(90, 140, n, 0.7), envelope(0.04, 0.26, 0.06), duty=0.3, vol=0.15), 500)
	free = ding(2300, 0.2, 0.7, ((1, 1.0), (2.7, 0.3)), "sine")
	return normalize(lowpass(mix((0, rattle), (0, strain), (0.36, free)), 4500), -14)


def tray_tilt():
	# The wooden tray tipping in its frame: a short, low creak.
	n = secs(0.22)
	freq = slide(150, 110, n) * (1 + 0.25 * (np.sin(2 * np.pi * 34 * np.arange(n) / SR) > 0))
	return normalize(lowpass(voice("square", freq, envelope(0.02, 0.12, 0.08), duty=0.15, vol=0.5), 1000), -15)


def ring_roll():
	# The steel ring and key sliding along a groove, front-loaded so a short
	# 1-cell slide still reads, with a natural tail for 4 cells.
	glide = lowpass(highpass(voice("noise", 1500, envelope(0.01, 0.2, 0.3), vol=0.5), 500), 2200)
	jingle = [(off, ding(rng.uniform(2600, 3400), 0.08, v, ((1, 1.0), (2.6, 0.3)), "sine"))
		for off, v in [(0.02, 0.3), (0.14, 0.2), (0.27, 0.12)]]
	return normalize(lowpass(mix((0, glide), *jingle), 4000), -15)


# Fiction: Dewey, the library cat, and the rolling ladder.

def sweep_lowpass(x, cutoff):
	"""A one-pole low-pass whose cutoff (Hz, per sample) moves, for vowel-like meows."""
	a = np.exp(-2 * np.pi * np.asarray(cutoff, dtype=float) / SR)
	y = np.empty_like(x)
	acc = 0.0
	for i, v in enumerate(x):
		acc = (1 - a[i]) * v + a[i] * acc
		y[i] = acc
	return y


def meow(dur, pitch, bright, vol=1.0):
	"""A cat's meow: pitch and brightness (Hz) follow contours of (time 0..1, value) points."""
	n = secs(dur)
	t = np.linspace(0, 1, n)
	f = np.interp(t, *zip(*pitch))
	f = f * (1 + 0.015 * np.sin(2 * np.pi * 7 * np.arange(n) / SR))
	tone = osc("saw", f, n) * 0.7 + osc("square", f * 2, n, 0.3) * 0.3
	shaped = sweep_lowpass(sweep_lowpass(tone, np.interp(t, *zip(*bright))), np.interp(t, *zip(*bright)))
	env = np.minimum(1, t * dur / 0.03) * np.clip((1 - t) * dur / 0.06, 0, 1)
	return shaped * env * vol


def ladder_rattle():
	# The library ladder's wheels rolling a short way along the rail.
	n = secs(0.6)
	roll = lowpass(highpass(osc("noise", 900, n), 250), 1500) * envelope(0.06, 0.4, 0.14)[:n] * 0.5
	clicks = [(0.03 + i * 0.055, lowpass(voice("square", 1200, envelope(0.0, 0.002, 0.012), duty=0.2, vol=0.3), 2500))
		for i in range(10)]
	stop = lowpass(ding(300, 0.1, 0.6, ((1, 1.0), (2.2, 0.3)), "tri"), 1200)
	return normalize(mix((0, roll), *clicks, (0.52, stop)), -10)


def ladder_creak():
	# Wooden rungs creaking under weight: two slow creaks.
	parts = []
	for off, f0, f1, dur in [(0.0, 140, 190, 0.35), (0.4, 170, 120, 0.38)]:
		n = secs(dur)
		freq = slide(f0, f1, n) * (1 + 0.3 * (np.sin(2 * np.pi * 22 * np.arange(n) / SR) > 0.2))
		parts.append((off, lowpass(voice("square", freq, envelope(0.05, dur - 0.15, 0.1), duty=0.15, vol=0.5), 1100)))
	return normalize(mix(*parts), -11)


def dewey_yowl():
	# A startled, indignant MEOW: sudden, sharp, and cut clean so silence follows.
	x = meow(0.6, [(0, 600), (0.15, 950), (0.6, 880), (1, 620)], [(0, 1500), (0.12, 4200), (0.7, 3500), (1, 1800)])
	hiss = highpass(lowpass(voice("noise", 5000, envelope(0.0, 0.03, 0.08), vol=0.12), 6000), 2000)
	return normalize(mix((0, x), (0, hiss)), -9)


def dewey_meow():
	# A long, emphatic, conversational "mrrrRAOWW".
	pitch = [(0, 330), (0.3, 360), (0.55, 620), (0.75, 580), (1, 420)]
	bright = [(0, 500), (0.3, 700), (0.55, 3200), (0.8, 2000), (1, 900)]
	x = meow(1.4, pitch, bright)
	roll = 1 + 0.5 * (np.arange(len(x)) < secs(0.4)) * np.sin(2 * np.pi * 28 * np.arange(len(x)) / SR)
	return normalize(x * roll, -8)


def dewey_meow_quiet():
	# One small, soft meow from the dark.
	x = meow(0.5, [(0, 520), (0.4, 640), (1, 480)], [(0, 700), (0.4, 1800), (1, 900)])
	return normalize(x, -18)


def purr(dur, peak_db):
	# A low, rhythmic purr (in on the breath in, out on the breath out), fading out on its own.
	n = secs(dur)
	t = np.arange(n) / SR
	rumble = lowpass(lowpass(osc("noise", 600, n), 120), 160) + 0.4 * osc("tri", 26, n)
	pulse = 0.25 + 0.75 * (np.sin(2 * np.pi * 26 * t) > 0)
	breath = 0.55 + 0.45 * np.sin(2 * np.pi * t / 0.9 - np.pi / 2) ** 2
	fade = np.minimum(1, t / 0.15) * np.clip((dur - t) / 0.8, 0, 1)
	return normalize(lowpass(rumble * pulse, 400) * breath * fade, peak_db)


def dewey_purr():
	return purr(2.5, -11)


def dewey_purr_soft():
	return purr(2.2, -16)


def tag_jingle():
	# A tiny brass tag jingling on a collar.
	parts = [(off, ding(f, 0.2, v, ((1, 1.0), (2.76, 0.4), (5.4, 0.15)), "sine"))
		for off, f, v in [(0.0, 3100, 1.0), (0.06, 3600, 0.7), (0.13, 3300, 0.5), (0.2, 3500, 0.3)]]
	return normalize(lowpass(mix(*parts), 6000), -14)


DEWEY_EFFECTS = ["ladder_rattle", "ladder_creak", "dewey_yowl", "dewey_meow", "dewey_meow_quiet", "dewey_purr",
	"dewey_purr_soft", "tag_jingle"]


# Ending at dawn: short and bright.

def end_birdsong():
	# Morning birds as the rain stops: a few chirps and a two-note call.
	def chirp(f0, f1, dur, vol):
		n = secs(dur)
		return voice("sine", slide(f0, f1, n, 0.6), envelope(0.005, dur * 0.4, dur * 0.6 - 0.005), vol=vol)
	parts = []
	for off, f0, f1, dur, vol in [(0.0, 3200, 4200, 0.06, 0.6), (0.09, 3300, 4400, 0.06, 0.5), (0.18, 3400, 4600, 0.07, 0.6),
			(0.55, 2600, 2500, 0.16, 0.5), (0.75, 2100, 2000, 0.2, 0.5),
			(1.1, 4800, 3600, 0.05, 0.35), (1.17, 4800, 3600, 0.05, 0.3), (1.24, 4800, 3600, 0.05, 0.25)]:
		parts.append((off, chirp(f0, f1, dur, vol)))
	return normalize(mix(*parts), -12)


def end_keys():
	# A ring of keys jingling, then a lock turning over with a bright clack.
	jingle = [(rng.uniform(0, 0.3), ding(rng.uniform(2600, 4200), 0.18, rng.uniform(0.3, 0.7), ((1, 1.0), (2.7, 0.35)), "sine"))
		for _ in range(9)]
	turn = lowpass(highpass(voice("noise", 1500, envelope(0.02, 0.1, 0.03), vol=0.25), 600), 3000)
	clack = mix((0, lowpass(voice("square", slide(1300, 800, 100), envelope(0.0, 0.004, 0.03), duty=0.25, vol=0.5), 2500)),
		(0, lowpass(voice("noise", 400, envelope(0.0, 0.015, 0.07), vol=0.5), 800)))
	return normalize(mix(*jingle, (0.45, turn), (0.6, clack)), -8)


def end_books_gather():
	# A small stack of books lifted, then tapped square twice on the step.
	lift = lowpass(highpass(voice("noise", 800, envelope(0.03, 0.08, 0.06), vol=0.3), 250), 1500)
	tap = lambda v: lowpass(mix((0, voice("noise", 300, envelope(0.0, 0.012, 0.05), vol=v)),
		(0, ding(260, 0.06, v * 0.6, ((1, 1.0), (2.2, 0.3)), "tri"))), 900)
	return normalize(mix((0, lift), (0.22, tap(0.9)), (0.36, tap(0.6))), -8)


def end_cover_open():
	# An old, thin book's cover creaking open, lighter than a heavy folio.
	n = secs(0.35)
	freq = slide(260, 200, n) * (1 + 0.25 * (np.sin(2 * np.pi * 30 * np.arange(n) / SR) > 0.2))
	creak = lowpass(voice("square", freq, envelope(0.03, 0.22, 0.1), duty=0.15, vol=0.4), 1500)
	flap = highpass(lowpass(voice("noise", 1500, envelope(0.02, 0.04, 0.1), vol=0.3), 3000), 600)
	return normalize(mix((0, creak), (0.3, flap)), -10)


def end_stamp():
	# One firm rubber stamp: a soft press and a solid thump on paper.
	thump = lowpass(voice("noise", 250, envelope(0.0, 0.02, 0.1, punch=0.6)), 450)
	body = voice("sine", slide(150, 80, 100), envelope(0.0, 0.02, 0.1), vol=0.6)
	pad = lowpass(highpass(voice("noise", 1200, envelope(0.0, 0.01, 0.04), vol=0.25), 500), 2000)
	return normalize(mix((0, thump), (0, body), (0.005, pad)), -6)


ENDING_EFFECTS = ["end_birdsong", "end_keys", "end_books_gather", "end_cover_open", "end_stamp"]


# Archives floor plan (slide_shelves).

def shelf_roll():
	# A heavy shelving bank rolling one notch on its rail: a low rumble and a detent tick.
	rumble = lowpass(highpass(voice("noise", 300, envelope(0.02, 0.12, 0.1), vol=0.8), 60), 400)
	body = voice("square", slide(55, 48, 100), envelope(0.02, 0.12, 0.1), duty=0.5, vol=0.12)
	tick = lowpass(voice("square", 900, envelope(0.0, 0.003, 0.02), duty=0.25, vol=0.25), 2000)
	return normalize(mix((0, rumble), (0, lowpass(body, 300)), (0.2, tick)), -12)


def shelf_clunk():
	# The bank coming to rest: a deep, solid clunk with a faint rattle of its shelves.
	thud = voice("sine", slide(100, 45, 100, 0.6), envelope(0.0, 0.04, 0.22))
	knock = lowpass(voice("noise", 250, envelope(0.0, 0.02, 0.1), vol=0.7), 450)
	rattle = [(0.03 + i * 0.035, ding(rng.uniform(900, 1300), 0.05, 0.15 - i * 0.03, ((1, 1.0), (2.4, 0.3)), "sine"))
		for i in range(4)]
	return normalize(mix((0, thud), (0, knock), *rattle), -8)


def cart_roll():
	# A small cart rolling one cell: light wheels on a hard floor.
	roll = lowpass(highpass(voice("noise", 900, envelope(0.01, 0.08, 0.06), vol=0.6), 300), 1800)
	clicks = [(i * 0.04, lowpass(voice("square", 1400, envelope(0.0, 0.002, 0.01), duty=0.2, vol=0.2), 2500)) for i in range(4)]
	return normalize(mix((0, roll), *clicks), -14)


def cart_squeak():
	# The same roll with a squeaky caster.
	squeak = lowpass(voice("square", vibrato(slide(1700, 2100, secs(0.12), 0.5), 0.03, 40),
		envelope(0.01, 0.06, 0.05), duty=0.3, vol=0.35), 3500)
	return normalize(mix((0, cart_roll()), (0.03, squeak)), -13)


def piece_bump():
	# A piece blocked by a wall or another piece: a soft, dull bump.
	return normalize(lowpass(mix((0, voice("noise", 250, envelope(0.0, 0.015, 0.07), vol=0.8)),
		(0, ding(180, 0.08, 0.5, ((1, 1.0), (2.1, 0.3)), "tri"))), 700), -12)


def piece_rattle():
	# A braked or seized piece shaking: a metallic rattle for about 0.4 s.
	parts = [(i * 0.03 + rng.uniform(0, 0.008), ding(rng.uniform(1100, 1700), 0.06, 0.6 * (1 - i / 14),
		((1, 1.0), (2.6, 0.4)), "sine")) for i in range(12)]
	grind = lowpass(highpass(voice("noise", 1500, envelope(0.01, 0.25, 0.12), vol=0.15), 500), 2500)
	return normalize(lowpass(mix((0, grind), *parts), 4000), -11)


ARCHIVES_EFFECTS = ["shelf_roll", "shelf_clunk", "cart_roll", "cart_squeak", "piece_bump", "piece_rattle"]


# Librarian's Office discoveries.

def stamp_kachunk():
	# A wooden-handled rubber stamp: KA (pressed down) then CHUNK (springing back up).
	ka = mix((0, lowpass(voice("noise", 300, envelope(0.0, 0.015, 0.07, punch=0.6)), 500)),
		(0, voice("sine", slide(160, 90, 100), envelope(0.0, 0.02, 0.06), vol=0.6)))
	chunk = mix((0, lowpass(voice("square", slide(500, 320, 100), envelope(0.0, 0.006, 0.05), duty=0.3, vol=0.45), 1500)),
		(0, lowpass(ding(280, 0.08, 0.5, ((1, 1.0), (2.2, 0.3)), "tri"), 1200)))
	return normalize(mix((0, ka), (0.13, chunk)), -7)


def cloth_rustle():
	# A soft cardigan rustle.
	parts = [(off, lowpass(highpass(voice("noise", 1200, envelope(dur * 0.4, dur * 0.2, dur * 0.4), vol=v), 300), 1800))
		for off, dur, v in [(0.0, 0.18, 0.7), (0.14, 0.22, 1.0), (0.32, 0.16, 0.5)]]
	return normalize(mix(*parts), -15)


def glasses_unfold():
	# Reading glasses: two small hinge clicks as the arms unfold, and a faint chain tinkle.
	click = lambda f: lowpass(voice("square", f, envelope(0.0, 0.003, 0.015), duty=0.2, vol=0.5), 3500)
	tinkle = [(0.08 + i * 0.05, ding(rng.uniform(4200, 5200), 0.1, 0.25 - i * 0.04, ((1, 1.0), (2.6, 0.3)), "sine"))
		for i in range(5)]
	return normalize(mix((0, click(1800)), (0.16, click(2000)), *tinkle), -15)


def wood_knock():
	# A tiny, polite knock on a mouse-sized door: three small taps.
	tap = lambda v: lowpass(ding(900, 0.05, v, ((1, 1.0), (2.3, 0.3)), "tri"), 2500)
	return normalize(mix((0, tap(1.0)), (0.12, tap(0.85)), (0.24, tap(0.9))), -14)


def wrapper_crinkle():
	# A sweet wrapper crinkling: a cluster of crisp, bright crackles.
	parts = [(rng.uniform(0, 0.4) ** 1.2, highpass(lowpass(voice("noise", 6000, envelope(0.0, 0.003, rng.uniform(0.01, 0.03)),
		vol=rng.uniform(0.3, 1.0)), 7000), 2500)) for _ in range(30)]
	return normalize(mix(*parts), -16)


def mouse_scurry():
	# Tiny feet scurrying away, without a squeak.
	parts = [(i * 0.03 + rng.uniform(0, 0.008), highpass(voice("noise", 5000, envelope(0.0, 0.002, 0.01),
		vol=0.6 * (1 - i / 22)), 2500)) for i in range(20)]
	return normalize(mix(*parts), -15)


def leaf_rustle():
	# A houseplant's leaves brushing together: soft and papery.
	parts = [(off, highpass(lowpass(voice("noise", 2500, envelope(0.03, 0.05, 0.1), vol=v), 4000), 900))
		for off, v in [(0.0, 0.6), (0.08, 1.0), (0.2, 0.7), (0.3, 0.4)]]
	return normalize(mix(*parts), -15)


def water_trickle():
	# A small watering can: a thin trickle with droplets, about a second.
	n = secs(1.0)
	stream = lowpass(highpass(osc("noise", 3000, n), 800), 2500) * np.pad(envelope(0.08, 0.7, 0.22), (0, n))[:n] * 0.3
	drops = [(rng.uniform(0.05, 0.95), ding(rng.uniform(900, 1700), 0.06, rng.uniform(0.2, 0.5), ((1, 1.0),), "sine"))
		for _ in range(14)]
	return normalize(lowpass(mix((0, stream), *drops), 4000), -14)


def bloom_flourish():
	# A flower opening: a quick ascending chiptune run ending on a bright sparkle.
	notes = [69, 72, 76, 81, 84, 88]
	parts = [(i * 0.09, voice("square", hz(m), envelope(0.003, 0.06, 0.1), duty=0.25, vol=0.5)) for i, m in enumerate(notes)]
	parts.append((0.55, ding(hz(93), 0.45, 0.4, ((1, 1.0), (2, 0.2)), "sine")))
	return normalize(lowpass(mix(*parts), 5000), -12)


def music_box_wave():
	# A faint music-box take on the office version's opening bars (its key and tempo).
	style = VERSIONS["office"]
	eighth = 60 / style["bpm"] / 2
	parts, pos = [], 0.0
	for name, length in MELODY[0] + MELODY[1][:1]:
		m = midi(name) + 12 + style["key"]
		parts.append((pos * eighth, ding(hz(m), 0.5, 0.5, ((1, 1.0), (3, 0.15), (5.4, 0.05)), "sine")))
		pos += length
	for k, m in enumerate(chord_notes(0, 4)):
		parts.append((k * 0.06, ding(hz(m + style["key"]), 1.2, 0.15, ((1, 1.0), (3, 0.1)), "sine")))
	return normalize(lowpass(mix(*parts), 5000), -16)


OFFICE_EFFECTS = ["stamp_kachunk", "cloth_rustle", "glasses_unfold", "wood_knock", "wrapper_crinkle", "mouse_scurry",
	"leaf_rustle", "water_trickle", "bloom_flourish", "music_box_wave"]


CLOSET_EFFECTS = [
	"match_scratch", "match_fizzle", "matchbox_slide", "wick_catch", "clips_scatter", "clips_snap",
	"spray_mist", "bucket_tip", "candles_knock", "flashlight_click", "papers_fan", "drawer_slide", "magnet_tick",
	"ring_stop", "key_slide", "false_bottom", "page_unfold", "clips_rummage", "magnet_pull", "tray_tilt", "ring_roll",
	"specimen_tick", "lid_latch", "lid_spring",
]


OVERLAY_EFFECTS = [
	"librarian_steps", "lights_up", "book_fall", "crumbs", "door_unlock", "box_open", "bucket",
	"straw_rustle", "key_toss", "cabinet_open", "keypad_beep", "dial_lock", "folio_open",
	"door_buzz", "plug_in", "books_shelve", "mouse_squeak", "shelf_rattle",
]


def blip():
	# One text blip at pitch 1.0; the game pitches it per character with blip_pitch.
	return normalize(voice("square", 520, envelope(0.002, 0.018, 0.025), duty=0.25), -8)


EFFECTS = {
	"match_strike": match_strike, "candle_tick": candle_tick, "book_open": book_open,
	"page_rustle": page_rustle, "screen_on": screen_on, "wrong": wrong,
	"lock_click": lock_click, "desk_bell": desk_bell,
	"wind_gust": wind_gust, "window_close": window_close,
	**{sid: globals()[sid] for sid in OVERLAY_EFFECTS + CLOSET_EFFECTS + CRUMBS_EFFECTS + POWER_EFFECTS + DEWEY_EFFECTS + ENDING_EFFECTS + ARCHIVES_EFFECTS + OFFICE_EFFECTS},
}


# ---------------------------------------------------------------- Theme

BAR = 8  # Eighth notes per bar.
NOTE = {n: i for i, n in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])}


def midi(name):
	return NOTE[name[:-1]] + 12 * (int(name[-1]) + 1)


def hz(m):
	return 440 * 2 ** ((m - 69) / 12)


# Sixteen bars in A minor. Each chord is (root, chord tones).
CHORDS = [
	("A2", "A C E"), ("F2", "F A C"), ("C3", "C E G"), ("G2", "G B D"),
	("A2", "A C E"), ("F2", "F A C"), ("D3", "D F A"), ("E2", "E G# B"),
	("F2", "F A C"), ("G2", "G B D"), ("C3", "C E G"), ("A2", "A C E"),
	("D3", "D F A"), ("G2", "G B D"), ("F2", "F A C"), ("E2", "E G# D"),
]

# The melody, bar by bar: (note, length in eighths); "r" is a rest.
MELODY = [
	[("A4", 3), ("B4", 1), ("C5", 2), ("E5", 2)],
	[("F5", 4), ("E5", 2), ("C5", 2)],
	[("E5", 3), ("D5", 1), ("C5", 2), ("G4", 2)],
	[("D5", 6), ("B4", 2)],
	[("A4", 3), ("B4", 1), ("C5", 2), ("E5", 2)],
	[("A5", 4), ("G5", 2), ("F5", 2)],
	[("F5", 2), ("E5", 2), ("D5", 2), ("F5", 2)],
	[("E5", 6), ("G#4", 2)],
	[("A4", 2), ("C5", 2), ("F5", 4)],
	[("G5", 3), ("F5", 1), ("E5", 2), ("D5", 2)],
	[("E5", 2), ("G5", 2), ("C6", 4)],
	[("B5", 2), ("A5", 2), ("E5", 4)],
	[("F5", 3), ("E5", 1), ("D5", 2), ("A4", 2)],
	[("B4", 2), ("D5", 2), ("G5", 4)],
	[("A5", 3), ("G5", 1), ("F5", 2), ("E5", 2)],
	[("E5", 4), ("D5", 2), ("B4", 2)],
]

# Each room plays its own version of the theme: the same tune in another key,
# at another tempo, with another lead instrument. "" is the default version, for
# test rooms and any room without its own files. A version's four layers share
# its key and tempo, so they stay in sync with each other.
VERSIONS = {
	"": {"bpm": 84, "key": 0, "lead": "square", "duty": 0.25, "vol": 0.22, "legato": 0.92, "muffle": 0},
	# Slow and soft: the melody on a muffled triangle, so it sits in the lo-fi dark layer.
	"closet": {"bpm": 76, "key": 0, "lead": "tri", "duty": 0.5, "vol": 0.34, "legato": 0.92, "muffle": 2500},
	# A step up and a little quicker, on a thin, glassy pulse like the screens.
	"computer_bank": {"bpm": 88, "key": 2, "lead": "square", "duty": 0.125, "vol": 0.17, "legato": 0.85, "muffle": 0},
	# Brighter and bouncier for the children's books: up a fourth, short notes.
	"childrens": {"bpm": 94, "key": 5, "lead": "square", "duty": 0.5, "vol": 0.15, "legato": 0.6, "muffle": 3500},
	# A step down and unhurried, a round pulse, for the finale.
	"reference_desk": {"bpm": 78, "key": -2, "lead": "square", "duty": 0.25, "vol": 0.20, "legato": 0.98, "muffle": 3000},
	# The stretch rooms are lamp-lit and come before the finale, so they never
	# reach the lit layer; they skip its file and fall back to music_lit.
	# Up a minor third, steady and papery, for the corkboard of overdue notices.
	"conference": {"bpm": 80, "key": 3, "lead": "square", "duty": 0.5, "vol": 0.14, "legato": 0.75,
		"muffle": 2800, "skip": ["lit"]},
	# Down a minor third and a little sly: a buzzy, softened lead for the unreliable narrators.
	"fiction": {"bpm": 90, "key": -3, "lead": "saw", "duty": 0.5, "vol": 0.12, "legato": 0.8,
		"muffle": 2200, "skip": ["lit"]},
	# Up a major third and plain-spoken: a clear triangle lead for the real authors.
	"nonfiction": {"bpm": 82, "key": 4, "lead": "tri", "duty": 0.5, "vol": 0.32, "legato": 0.95,
		"muffle": 0, "skip": ["lit"]},
	# Gallery, office, and archives are lamp-lit too and also skip the lit layer.
	# Down a fourth and slow, a soft round pulse for the paintings in their frames.
	"gallery": {"bpm": 72, "key": -5, "lead": "square", "duty": 0.5, "vol": 0.15, "legato": 0.98,
		"muffle": 2400, "skip": ["lit"]},
	# Up a half step and brisk, a thin clerical pulse with short notes.
	"office": {"bpm": 96, "key": 1, "lead": "square", "duty": 0.125, "vol": 0.15, "legato": 0.7,
		"muffle": 3200, "skip": ["lit"]},
	# Down a major third and dusty: a muffled, low saw for the stacks.
	"archives": {"bpm": 74, "key": -4, "lead": "saw", "duty": 0.5, "vol": 0.13, "legato": 0.9,
		"muffle": 1600, "skip": ["lit"]},
}

STYLE = VERSIONS[""]
EIGHTH = LOOP = 0.0
KEY = 0


def use_style(style, bars=16):
	"""Sets the tempo, key, and lead for the stems rendered next."""
	global STYLE, EIGHTH, LOOP, KEY
	STYLE, KEY = style, style["key"]
	EIGHTH = 60 / style["bpm"] / 2
	LOOP = bars * BAR * EIGHTH


def chord_notes(bar, octave):
	return [midi(n + str(octave)) for n in CHORDS[bar][1].split()]


class Track:
	"""A loop-length buffer; notes that run past the end wrap to the start."""

	def __init__(self):
		self.buf = np.zeros(secs(LOOP))

	def note(self, wave_type, m, start, length, vol, duty=0.5, attack=0.006, decay=0.18,
			sustain=0.6, release=0.08, vib=0.0):
		n = secs(length * EIGHTH + release)
		t = np.arange(n) / SR
		held = length * EIGHTH
		env = np.minimum(1, t / attack) * (sustain + (1 - sustain) * np.exp(-t / decay))
		env *= np.clip((held + release - t) / release, 0, 1)
		freq = np.full(n, hz(m + KEY))
		if vib:
			freq *= 1 + vib * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.25) / 0.3, 0, 1)
		x = osc(wave_type, freq, n, duty) * env * vol
		i = secs(start * EIGHTH)
		idx = (i + np.arange(n)) % len(self.buf)
		np.add.at(self.buf, idx, x)


def stem_dark():
	# A quiet lo-fi tune heard through a wall: soft keys on each bar's chord, a
	# slow bass, a muffled thump on beats 1 and 3, and a sparse low counter-line.
	# It follows the same chords, so the candle melody sits on top of it.
	tr = Track()
	for bar in range(len(CHORDS)):
		pos = bar * BAR
		root = midi(CHORDS[bar][0])
		tr.note("tri", root - 12, pos, 7.5, 0.30, attack=0.02, decay=0.9, sustain=0.5, release=0.3)
		tones = chord_notes(bar, 3)
		# Keys: the chord rolled gently on beat 1, then two soft stabs.
		for k, m in enumerate(tones):
			tr.note("sine", m, pos + k * 0.25, 3.5, 0.10, attack=0.01, decay=0.6, sustain=0.3, release=0.4, vib=0.004)
			tr.note("tri", m + 12, pos + k * 0.25, 3.5, 0.03, attack=0.01, decay=0.4, sustain=0.2, release=0.4)
		for step in (5, 6.5):
			for m in tones[1:]:
				tr.note("sine", m, pos + step, 1.0, 0.06, attack=0.01, decay=0.3, sustain=0.2, release=0.2)
		if bar % 2 == 1:
			tr.note("tri", chord_notes(bar, 4)[bar // 2 % 3], pos + 3, 2, 0.06, decay=0.5, sustain=0.3, release=0.4)
	buf = tr.buf
	for beat in range(0, len(CHORDS) * 4, 2):
		thump = voice("sine", slide(110, 50, 100, 0.5), envelope(0.002, 0.02, 0.14), vol=0.22)
		start = secs(beat * 2 * EIGHTH)
		buf[start:start + len(thump)] += thump
	# Muffle it as if through a wall. Filter two loops and keep the second, so
	# the filter is already settled where the loop wraps.
	n = len(buf)
	return lowpass(lowpass(np.tile(buf, 2), 650), 900)[n:]


def stem_candle():
	# One instrument: the melody on the version's lead.
	tr = Track()
	for bar, notes in enumerate(MELODY):
		pos = bar * BAR
		for name, length in notes:
			if name != "r":
				tr.note(STYLE["lead"], midi(name), pos, length * STYLE["legato"], STYLE["vol"],
					duty=STYLE["duty"], vib=0.006)
			pos += length
	if not STYLE["muffle"]:
		return tr.buf
	n = len(tr.buf)
	return lowpass(np.tile(tr.buf, 2), STYLE["muffle"])[n:]


def stem_title():
	# The title song: the theme's opening as a music box, over soft rolled chords.
	tr = Track()
	for bar in range(8):
		pos = bar * BAR
		tr.note("tri", midi(CHORDS[bar][0]) - 12, pos, 7.5, 0.22, attack=0.02, decay=1.2, sustain=0.4, release=0.4)
		for k, m in enumerate(chord_notes(bar, 3)):
			tr.note("sine", m, pos + k * 0.3, 6, 0.08, attack=0.01, decay=0.8, sustain=0.2, release=0.6)
		for name, length in MELODY[bar]:
			m = midi(name) + 12
			tr.note("sine", m, pos, length, 0.20, attack=0.002, decay=0.35, sustain=0, release=0.5)
			tr.note("tri", m + 12, pos, length, 0.04, attack=0.002, decay=0.15, sustain=0, release=0.3)
			pos += length
	n = len(tr.buf)
	return lowpass(np.tile(tr.buf, 2), 4000)[n:]


def stem_lamp():
	# Warmer: a triangle bass and gentle broken chords.
	tr = Track()
	for bar in range(len(CHORDS)):
		root = midi(CHORDS[bar][0])
		tr.note("tri", root, bar * BAR, 3.6, 0.42, sustain=0.8, decay=0.5)
		tr.note("tri", root + 7, bar * BAR + 4, 3.6, 0.34, sustain=0.8, decay=0.5)
		tones = chord_notes(bar, 4)
		for step, k in enumerate([0, 1, 2, 1, 0, 1, 2, 1]):
			tr.note("square", tones[k], bar * BAR + step, 0.9, 0.06, duty=0.125, decay=0.12, sustain=0.2)
	return tr.buf


def stem_lit():
	# The full theme: a harmony a third below, octave sparkle, and soft drums.
	tr = Track()
	for bar, notes in enumerate(MELODY):
		pos = bar * BAR
		tones = chord_notes(bar, 4) + chord_notes(bar, 5)
		for name, length in notes:
			m = midi(name)
			below = max([t for t in tones if t < m - 2] or [m - 12])
			tr.note("square", below, pos, length * 0.92, 0.10, duty=0.5, vib=0.006)
			pos += length
		for step in range(0, BAR, 2):
			tr.note("square", chord_notes(bar, 6)[step // 2 % 3], bar * BAR + step + 1, 0.5, 0.035,
				duty=0.25, decay=0.08, sustain=0)
	drums = np.zeros_like(tr.buf)
	for beat in range(len(CHORDS) * 4):
		start = secs(beat * 2 * EIGHTH)
		if beat % 2 == 0:
			kick = voice("sine", slide(140, 45, 100, 0.5), envelope(0.0, 0.02, 0.12), vol=0.5)
		else:
			kick = lowpass(voice("noise", 1500, envelope(0.0, 0.015, 0.09), vol=0.22), 3000)
		hat = highpass(voice("noise", 8000, envelope(0.0, 0.004, 0.03), vol=0.08), 5000)
		drums[start:start + len(kick)] += kick
		off = start + secs(EIGHTH)
		drums[off:off + len(hat)] += hat[:len(drums) - off]
	return tr.buf + drums


STEMS = {"music_dark": stem_dark, "music_candle": stem_candle, "music_lamp": stem_lamp, "music_lit": stem_lit}
MUSIC_GAIN = 0.8  # Headroom so all four stems together stay under full scale.


# ---------------------------------------------------------------- Rain

def rain(source):
	# 34 seconds of steady rain, behind glass: a faint, muffled patter with the
	# hiss cut by steep low-pass filters, looped with a crossfade.
	raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(source), "-ac", "1", "-ar", str(SR),
		"-af", "lowpass=f=600,lowpass=f=600,lowpass=f=900,highpass=f=90", "-f", "f32le", "-"],
		capture_output=True, check=True).stdout
	x = np.frombuffer(raw, dtype=np.float32).astype(float)[secs(3):secs(37)]
	fade = secs(2)
	ramp = np.linspace(0, 1, fade)
	loop = x[fade:].copy()
	loop[-fade:] = x[-fade:] * np.sqrt(1 - ramp) + x[:fade] * np.sqrt(ramp)
	return loop / np.sqrt(np.mean(loop ** 2)) * 10 ** (-30 / 20)


def main():
	for sid, make in EFFECTS.items():
		write_wav(ROOT / "sfx" / f"{sid}.wav", make())
	write_wav(ROOT / "blips" / "blip.wav", blip())
	# The default version is music_<layer>; each room's is music_<room>_<layer>.
	for room, style in VERSIONS.items():
		use_style(style)
		stems = {sid: make() for sid, make in STEMS.items()}
		total = sum(stems.values())
		scale = MUSIC_GAIN / np.max(np.abs(total))
		prefix = f"music_{room}_" if room else "music_"
		for sid, x in stems.items():
			layer = sid.removeprefix("music_")
			if layer not in style.get("skip", []):
				write_ogg(ROOT / "music" / f"{prefix}{layer}.ogg", x * scale)
	use_style(VERSIONS[""], bars=8)
	title = stem_title()
	write_ogg(ROOT / "music" / "music_title.ogg", title * 0.5 / np.max(np.abs(title)))
	if len(sys.argv) > 1:
		write_ogg(ROOT / "ambience" / "rain.ogg", rain(sys.argv[1]))
	else:
		print("no rain source given; skipped audio/ambience/rain.ogg")


if __name__ == "__main__":
	main()
