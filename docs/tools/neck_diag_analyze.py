"""Section 257: analyse a neck / camera diagnostics recording (RealVisor Config tab -> Record CSV).

Usage: python neck_diag_analyze.py <app>/tmp/neck_diag_YYYYMMDD_HHMMSS.csv [refFrames=30]

All vectors are in the focused car's frame. The first `refFrames` rows (look straight, at rest) give the reference:
the camera eye / look expressed in the Head and Nek bone frames. For every row it reports how far the camera is from
the "model eye" that the bone carries (position mm, angle deg), how much the model turns per camera turn, the
effective joint arm, and the lag (frames) of the bones behind the camera.
"""
import csv
import math
import sys


def v(r, k):
    return [float(r[k + 'x']), float(r[k + 'y']), float(r[k + 'z'])]


def sub(a, b): return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
def add(a, b): return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
def mul(a, s): return [a[0] * s, a[1] * s, a[2] * s]
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def norm(a): return math.sqrt(dot(a, a))
def unit(a):
    n = norm(a) or 1.0
    return mul(a, 1.0 / n)
def cross(a, b): return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
def ang(a, b): return math.degrees(math.acos(max(-1.0, min(1.0, dot(unit(a), unit(b))))))


def basis(look, up):
    l = unit(look)
    u = unit(sub(up, mul(l, dot(up, l))))
    return cross(l, u), u, l


def to_b(x, b): return [dot(x, b[0]), dot(x, b[1]), dot(x, b[2])]
def from_b(c, b): return add(add(mul(b[0], c[0]), mul(b[1], c[1])), mul(b[2], c[2]))


def stats(xs):
    xs = sorted(xs)
    if not xs:
        return 'n/a'
    p = lambda q: xs[min(len(xs) - 1, int(q * len(xs)))]
    return f'mean {sum(xs) / len(xs):7.2f}  p50 {p(0.5):7.2f}  p95 {p(0.95):7.2f}  max {xs[-1]:7.2f}'


def lag(a, b, lo=-4, hi=8):
    da = [a[i] - a[i - 1] for i in range(1, len(a))]
    db = [b[i] - b[i - 1] for i in range(1, len(b))]
    if sum(x * x for x in da) < 1e-12 or sum(x * x for x in db) < 1e-12:
        return None   # no motion on this axis
    best, bl = -1e30, 0
    for L in range(lo, hi + 1):
        acc = 0.0
        for i in range(len(da)):
            j = i - L
            if 0 <= j < len(db):
                acc += da[i] * db[j]
        if acc > best:
            best, bl = acc, L
    return bl


def main():
    rows = list(csv.DictReader(open(sys.argv[1], newline='')))
    nref = int(sys.argv[2]) if len(sys.argv) > 2 else 30
    print(f'{len(rows)} rows, {float(rows[-1]["t"]) - float(rows[0]["t"]):.1f} s')

    def avg(k):
        return mul([sum(v(r, k)[i] for r in rows[:nref]) for i in range(3)], 1.0 / nref)

    cE0, cL0 = avg('cE'), unit(avg('cL'))
    hB0, nB0 = basis(avg('hL'), avg('hU')), basis(avg('nL'), avg('nU'))
    hP0, nP0 = avg('hP'), avg('nP')
    refH = (to_b(sub(cE0, hP0), hB0), to_b(cL0, hB0))
    refN = (to_b(sub(cE0, nP0), nB0), to_b(cL0, nB0))
    print(f'eye in head frame {[round(x, 4) for x in refH[0]]} m | in neck frame {[round(x, 4) for x in refN[0]]} m')

    out = {k: [] for k in ('posH', 'angH', 'posN', 'angN', 'camTurn', 'modTurn', 'camMove', 'armH', 'armN')}
    series = {k: [] for k in ('cy', 'cp', 'my', 'mp', 'cx', 'cz', 'mx', 'mz')}
    for r in rows:
        cE, cL = v(r, 'cE'), unit(v(r, 'cL'))
        hB, nB = basis(v(r, 'hL'), v(r, 'hU')), basis(v(r, 'nL'), v(r, 'nU'))
        mE = add(v(r, 'hP'), from_b(refH[0], hB))
        mL = unit(from_b(refH[1], hB))
        kE = add(v(r, 'nP'), from_b(refN[0], nB))
        kL = unit(from_b(refN[1], nB))
        out['posH'].append(norm(sub(cE, mE)) * 1000); out['angH'].append(ang(cL, mL))
        out['posN'].append(norm(sub(cE, kE)) * 1000); out['angN'].append(ang(cL, kL))
        out['camTurn'].append(ang(cL, cL0)); out['modTurn'].append(ang(mL, cL0))
        out['camMove'].append(norm(sub(cE, cE0)) * 1000)
        out['armH'].append(norm(sub(cE, v(r, 'hP'))) * 1000); out['armN'].append(norm(sub(cE, v(r, 'nP'))) * 1000)
        series['cy'].append(math.atan2(cL[0], cL[2])); series['cp'].append(math.asin(max(-1, min(1, cL[1]))))
        series['my'].append(math.atan2(mL[0], mL[2])); series['mp'].append(math.asin(max(-1, min(1, mL[1]))))
        series['cx'].append(cE[0]); series['cz'].append(cE[1]); series['mx'].append(mE[0]); series['mz'].append(mE[1])

    labels = {
        'posH': 'camera vs model eye (head) mm', 'angH': 'camera vs model look (head) deg',
        'posN': 'camera vs model eye (neck) mm', 'angN': 'camera vs model look (neck) deg',
        'camTurn': 'camera turn from ref deg', 'modTurn': 'model turn from ref deg',
        'camMove': 'camera eye move mm', 'armH': 'eye to head joint mm', 'armN': 'eye to neck joint mm'}
    for k, name in labels.items():
        print(f'{name:34s} {stats(out[k])}')

    # model turn per camera turn (slope), and position residual per turn (effective arm error)
    pairs = [(c, m, p) for c, m, p in zip(out['camTurn'], out['modTurn'], out['posH']) if c > 3]
    if pairs:
        sc = sum(c * m for c, m, _ in pairs) / sum(c * c for c, _, _ in pairs)
        sp = sum(c * p for c, _, p in pairs) / sum(c * c for c, _, _ in pairs)
        print(f'model turn / camera turn = {sc:.3f} ; head-eye residual grows {sp:.2f} mm per deg '
              f'(~{sp / (math.pi / 180) / 1000:.3f} m arm)')
    f = lambda x: '-' if x is None else f'{x:+d}'
    print('lag of model behind camera (frames, + = model later): yaw %s, pitch %s, side %s, up %s' % (
        f(lag(series['cy'], series['my'])), f(lag(series['cp'], series['mp'])),
        f(lag(series['cx'], series['mx'])), f(lag(series['cz'], series['mz']))))


if __name__ == '__main__':
    main()
