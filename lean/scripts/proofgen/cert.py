"""Computes what the certificate checkers of the halo2 Lean library need.

`window_cert(rows, m, base)` is the certificate that `Halo2.Gadgets.Ecc.MulFixed.Cert.check`
reads for the window table `rows` of the base with the coordinates `base`, in a
multiplication whose last window is window `m`: the multiples of the base that the
windows hold, the slope of each addition that derives one from another, and a square
root of `y + z` and of `5 * (z - y)` for each. `render_cert` renders it as a Lean
term. `multiply_cert(m, base)` is the certificate that
`Halo2.Gadgets.Ecc.CompleteCurve.Multiply.Cert.check` reads for a window table of the
complete-curve chip, which `render_multiply_cert` renders. Nothing here decides whether
a table is right: a certificate for a table that is not the window table of the base
does not pass the check, which the Lean kernel evaluates.

`rust_point(path, name)` reads the coordinates of a point from the constant `name` of
a Rust source file of the crate, which holds them as two arrays of 32 little-endian
bytes.
"""
import os
import re

P = 0x40000000000000000000000000000000224698fc094cf91b992d30ed00000001
CRATE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..')


def rust_point(path, name):
    src = open(os.path.join(CRATE, path)).read()
    body = src[re.search(r'\b%s\s*:[^=]*=' % re.escape(name), src).end():]
    arrays = re.findall(r'\[([\d\s,]+)\]', body)[:2]
    x, y = (int.from_bytes(bytes(int(b) for b in a.split(',') if b.strip()), 'little')
            for a in arrays)
    assert (y * y - x ** 3 - 5) % P == 0, (path, name)
    return (x, y)


def add(a, b):
    """The sum of two points, with the slope of the line through them."""
    if a[0] == b[0]:
        assert a == b and a[1] != 0
        l = 3 * a[0] * a[0] * pow(2 * a[1], -1, P) % P
    else:
        l = (b[1] - a[1]) * pow(b[0] - a[0], -1, P) % P
    x = (l * l - a[0] - b[0]) % P
    return (x, (l * (a[0] - x) - a[1]) % P), l


def sqrt(a):
    """A square root of `a` modulo `P`, by the Tonelli-Shanks algorithm."""
    a %= P
    if a == 0:
        return 0
    assert pow(a, (P - 1) // 2, P) == 1, 'not a square'
    q, s = P - 1, 0
    while q % 2 == 0:
        q //= 2
        s += 1
    z = 5
    c, x, t, m = pow(z, q, P), pow(a, (q + 1) // 2, P), pow(a, q, P), s
    while t != 1:
        i, u = 0, t
        while u != 1:
            u = u * u % P
            i += 1
        b = pow(c, 1 << (m - i - 1), P)
        x, t, c, m = x * b % P, t * b * b % P, b * b % P, i
    assert x * x % P == a
    return x


def multiples(m, base, size):
    """The multiples of a base that the windows of a multiplication hold, for windows of
    `size` entries of which the last is window `m`, with the slope of each addition
    that derives one from another, the sums of the first entries of the windows, and
    the slope of each addition that derives one sum from another."""
    points, slopes, sums, sum_slopes = [], [], [(0, 0), (0, 0)], [0]
    power, total = base, None
    for w in range(m + 1):
        if w < m:
            first, l = add(power, power)
            if total is None:
                total = first
            else:
                total, sl = add(total, first)
                sums.append(total)
                sum_slopes.append(sl)
        else:
            first, l = (total[0], (P - total[1]) % P), 0
        pts, ls = [first], [l]
        for _ in range(size - 1):
            nxt, l = add(pts[-1], power)
            pts.append(nxt)
            ls.append(l)
        points.append(pts)
        slopes.append(ls)
        power = pts[size - 2]
    return dict(points=points, slopes=slopes, sums=sums, sumSlopes=sum_slopes)


def window_cert(rows, m, base):
    cert = multiples(m, base, 8)
    points = cert['points']
    roots = [[sqrt(y + rows[w][8]) for (_, y) in points[w]] for w in range(m + 1)]
    non_roots = [[sqrt(5 * (rows[w][8] - y)) for (_, y) in points[w]] for w in range(m + 1)]
    return dict(cert, base=base, roots=roots, nonRoots=non_roots)


def multiply_cert(m, base):
    return multiples(m, base, 16)


def _num_list(values, indent):
    return '[' + (',\n' + indent + ' ').join(str(v) for v in values) + ']'


def _pair_list(values, indent):
    return '[' + (',\n' + indent + ' ').join('(%d, %d)' % v for v in values) + ']'


def _nested(values, inner):
    return '[\n    ' + ',\n    '.join(inner(v, '    ') for v in values) + ']'


def render_cert(cert):
    """The fields of a `Halo2.Gadgets.Ecc.MulFixed.Cert`, as the lines of a structure
    instance."""
    return '\n'.join([
        '  { base := (%d, %d)' % cert['base'],
        '    points := ' + _nested(cert['points'], _pair_list),
        '    slopes := ' + _nested(cert['slopes'], _num_list),
        '    sums := ' + _pair_list(cert['sums'], '    '),
        '    sumSlopes := ' + _num_list(cert['sumSlopes'], '    '),
        '    roots := ' + _nested(cert['roots'], _num_list),
        '    nonRoots := ' + _nested(cert['nonRoots'], _num_list) + ' }',
    ])


def render_multiply_cert(cert):
    """The fields of a `Halo2.Gadgets.Ecc.CompleteCurve.Multiply.Cert`, as the lines of
    a structure instance."""
    return '\n'.join([
        '  { points := ' + _nested(cert['points'], _pair_list),
        '    slopes := ' + _nested(cert['slopes'], _num_list),
        '    sums := ' + _pair_list(cert['sums'], '    '),
        '    sumSlopes := ' + _num_list(cert['sumSlopes'], '    ') + ' }',
    ])
