"""Original mono spot loops and short movement / menu cues for BioMech War.

Use the studio generator's environment and an ffmpeg build with libvorbis.
uv run --no-project --with numpy --with scipy python assets/audio/tools/generate_detail.py
Only assets/audio/detail is written. Godot loops the environmental stems.
"""
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

from generate_audio_pack import (METAL_LEVELS, METAL_RATIOS, SR, colored, encode,
                                 env, modal, normalize, place, rng, sweep, t_axis, write_wav)

DEST = Path(__file__).resolve().parents[1] / "detail"


def cycle(t, hz):
    return np.sin(2 * np.pi * t * hz)


def pulse(t, hz):
    return (1 + cycle(t, hz)) * .5


def ring(sec, hz, decay):
    return modal(sec, hz, METAL_RATIOS, METAL_LEVELS, decay) * env(sec, .002, decay * 2)


def embers(sec, t):
    # An uneven draw of air, small snaps, then a softer trail of sparks.
    draw = .3 + .4 * pulse(t, .31) + .3 * pulse(t, .77)
    x = colored(sec, 55, 340) * draw + colored(sec, 1050, 6600) * .13 * draw
    for at in rng.uniform(0, sec, 96):
        place(x, colored(.045, 670, 7500) * env(.045, .0004, .007), at, rng.uniform(.06, .48))
    return x


def suspension(sec, t):
    x = colored(sec, 150, 890) * .16
    for at in (1.8, 7.2, 10.7):
        strain = sweep(2, 128, 79, 1.3, .9, .043)
        strain += sweep(2, 297, 182, 1.3, .87, .04) * .32
        place(x, strain * env(2, .43, .31) * .24, at)
        for j in range(5):
            place(x, ring(.55, rng.uniform(227, 285), .14), at + .39 + .035 * j, .035)
    return x


def tide(sec, t):
    swell = pulse(t, .235) ** 2
    return (colored(sec, 45, 315) * (.48 + .45 * pulse(t, .243))
            + colored(sec, 350, 1710) * (.1 + .34 * swell)
            + colored(sec, 1750, 6800) * (.04 + .16 * swell * pulse(t, 1.7)))


def transformer(sec, t):
    hum = cycle(t, 120) + .41 * cycle(t, 240) + .12 * cycle(t, 600)
    x = .098 * hum * (.6 + .4 * pulse(t, .39)) + .13 * colored(sec, 100, 2800)
    for at in (1, 4.6, 4.78, 8.9):
        place(x, colored(.31, 1000, 8400) * env(.31, .002, .063), at, .47)
    return x


def server(sec, t):
    rpm = 88 + 9 * pulse(t, .12)
    phase = np.cumsum(rpm) * (2 * np.pi / SR)
    x = .5 * colored(sec, 100, 710) + .2 * colored(sec, 1350, 6900)
    x += .067 * np.sin(phase) + .032 * np.sin(phase * 4)
    for at in (1.1, 3.8, 8.7):
        for j in range(5):
            place(x, ring(.052, rng.uniform(720, 1150), .009), at + j * .061, .06)
    return x


def coolant(sec, t):
    x = .21 * colored(sec, 110, 405)
    for at in rng.uniform(0, sec, 83):
        hz = rng.uniform(290, 1030)
        place(x, sweep(.14, hz, hz * 1.56, .06) * env(.14, .004, .023), at, rng.uniform(.015, .103))
    for at in (2.3, 8.6):
        place(x, colored(2, 1400, 8600) * env(2, .093, .32), at, .57)
    return x


def pump(sec, t):
    stroke = pulse(t, 1.26) ** 2
    return ((colored(sec, 40, 250) + .27 * cycle(t, 64)) * (.24 + .37 * stroke)
            + .18 * colored(sec, 516, 2600) * pulse(t, 2.52))


def pour(sec, t):
    return (.65 * embers(sec, t) + .39 * colored(sec, 98, 630)
            + .33 * colored(sec, 960, 4950) * pulse(t, .23) ** 3)


def conveyor(sec, t):
    x = colored(sec, 110, 520) * .38 + .083 * cycle(t, 155) * pulse(t, 3.5)
    for at in np.arange(0, sec, .27):
        place(x, ring(.18, rng.uniform(290, 328), .07), at, .14)
        place(x, colored(.09, 420, 3900) * env(.09, .009, .022), at + .04, .14)
    return x


def seamless(make, seconds):
    # Continue through the wrap into a one-second equal-power crossfade.
    x = make(seconds + 1, t_axis(seconds + 1))
    phase = np.linspace(0, np.pi / 2, SR)
    x[:SR] = x[-SR:] * np.cos(phase) + x[:SR] * np.sin(phase)
    x = x[:-SR]
    x -= np.mean(x)
    return x * min(.15 / np.sqrt(np.mean(x * x)), .84 / max(abs(x)))


def cues():
    for i in range(3):
        cloth = colored(.31, 430, 3900) * env(.31, .042, .049)
        place(cloth, colored(.16, 880, 5500) * env(.16, .02, .03), .09, .42)
        place(cloth, ring(.14, 940, .025), .12, .14)
        yield f"strap_{i}", normalize(cloth, .58)
    land = sweep(.47, 117, 44, .091) * env(.47, .005, .068)
    land += colored(.47, 63, 415) * env(.47, .008, .082)
    place(land, ring(.25, 385, .052), .078, .32)
    place(land, colored(.25, 850, 6400) * env(.25, .027, .053), .086, .48)
    yield "settle", normalize(land, .8)
    yield "select", normalize(ring(.1, 881, .021) + sweep(.1, 330, 240, .02) * env(.1, .001, .02), .61)
    latch = ring(.38, 308, .069) + sweep(.38, 164, 62, .074) * env(.38, .003, .074)
    place(latch, ring(.21, 615, .062), .112, .7)
    yield "engage", normalize(latch, .69)


if __name__ == "__main__":
    DEST.mkdir(exist_ok=True)
    with TemporaryDirectory() as work:
        wav = str(Path(work) / "render.wav")
        for make, length in [(embers, 11), (suspension, 15), (tide, 13), (transformer, 11),
                             (server, 12), (coolant, 13), (pump, 12), (pour, 11), (conveyor, 10)]:
            write_wav(wav, seamless(make, length))
            encode(wav, str(DEST / f"{make.__name__}.ogg"), None, 5)
        for name, audio in cues():
            write_wav(wav, audio)
            encode(wav, str(DEST / f"{name}.ogg"), None, 6)
