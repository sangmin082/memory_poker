#!/usr/bin/env python3
"""효과음(MemoryPoker/Sounds/*.wav)을 계산으로 만든다. 외부 음원을 쓰지 않아 저작권 문제가 없다."""
import math
import os
import random
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "MemoryPoker", "Sounds")
rng = random.Random(7)


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def tone(buf, start, freq, length, gain, partials=((1, 1.0),), decay=6.0):
    """나무 건반처럼 바로 울리고 사그라지는 소리"""
    first = int(start * RATE)
    for i in range(int(length * RATE)):
        if first + i >= len(buf):
            break
        t = i / RATE
        attack = min(1.0, t / 0.003)
        value = sum(g * math.sin(2 * math.pi * freq * m * t) * math.exp(-decay * m * t) for m, g in partials)
        buf[first + i] += gain * attack * value


def noise(buf, start, length, gain, low, high, shape):
    """종이가 스치는 소리: 걸러 낸 잡음"""
    first = int(start * RATE)
    n = int(length * RATE)
    slow = fast = 0.0
    a_low = 1 - math.exp(-2 * math.pi * low / RATE)
    a_high = 1 - math.exp(-2 * math.pi * high / RATE)
    for i in range(n):
        x = rng.uniform(-1, 1)
        fast += a_high * (x - fast)
        slow += a_low * (fast - slow)
        buf[first + i] += gain * shape(i / n) * (fast - slow)


def save(name, buf, peak):
    top = max(abs(v) for v in buf)
    fade = int(0.01 * RATE)
    for i in range(fade):
        buf[-1 - i] *= i / fade
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", int(v / top * peak * 32767)) for v in buf))


WOOD = ((1, 1.0), (4, 0.25), (9.2, 0.08))
os.makedirs(OUT, exist_ok=True)

flip = silence(0.2)
noise(flip, 0, 0.13, 1.0, 900, 6000, lambda p: math.sin(math.pi * p) ** 2)
noise(flip, 0.11, 0.05, 1.3, 400, 3000, lambda p: math.exp(-7 * p))
save("flip", flip, 0.45)

place = silence(0.16)
tone(place, 0, 330, 0.15, 1.0, ((1, 1.0), (2.7, 0.4)), 32)
noise(place, 0, 0.02, 0.5, 500, 4000, lambda p: math.exp(-6 * p))
save("place", place, 0.5)

tick = silence(0.07)
tone(tick, 0, 1050, 0.06, 1.0, ((1, 1.0), (2.4, 0.3)), 70)
save("tick", tick, 0.25)

stamp = silence(0.32)
tone(stamp, 0, 95, 0.3, 1.0, ((1, 1.0), (1.8, 0.5)), 16)
noise(stamp, 0, 0.05, 1.6, 200, 2500, lambda p: math.exp(-6 * p))
save("stamp", stamp, 0.7)

win = silence(1.1)
for i, freq in enumerate((523.25, 659.25, 783.99, 1046.5)):
    tone(win, i * 0.1, freq, 0.75, 1.0 if i < 3 else 1.2, WOOD, 5.5)
save("win", win, 0.5)

lose = silence(0.8)
tone(lose, 0, 329.63, 0.5, 1.0, WOOD, 7)
tone(lose, 0.18, 261.63, 0.6, 1.0, WOOD, 6)
save("lose", lose, 0.4)
