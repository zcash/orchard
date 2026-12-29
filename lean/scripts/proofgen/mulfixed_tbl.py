"""Reads the window table of a full-width fixed base from a transcription, for
`mulfixed_gen_table.py`.

Each function takes the name of the circuit, `FixedPostNu6_2` unless given.
`table(shape)` is the table that the shape "Full-width fixed-base mul (incomplete
addition) #<shape>" fixes, or the shape of that name without a number for `shape` 0:
one row of nine numbers per window, read from the fields
`«Lagrange interpolation coeff for window: <w>, k: <k>»` and `«z-value for window: <w>»`
of the structure. `spend_auth_shape()` is the number of the shape that the first region
of the call `[alpha] SpendAuthG` has, found from the type of that field of the circuit.
"""
import os, re, sys
def F(circuit):
    return os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','Orchard','Circuit',circuit+'.lean')
NAME='Full-width fixed-base mul (incomplete addition)'
def spend_auth_shape(circuit='FixedPostNu6_2'):
    src=open(F(circuit)).read()
    comp=re.search(r'^  «\[alpha\] SpendAuthG» : (Component\.«ecc\.mul_fixed\.full_width(?: #\d+)?»)\.Constraints',src,re.M)[1]
    i=src.index('structure %s.Constraints'%comp)
    m=re.search(r'Shape\.«%s(?: #(\d+))?»'%re.escape(NAME),src[i:])
    return int(m[1]) if m[1] else 0
def table(shape,circuit='FixedPostNu6_2'):
    lines=open(F(circuit)).read().split('\n')
    name=NAME+(' #%d'%shape if shape else '')
    start=[i for i,l in enumerate(lines) if l.startswith('structure Shape.«%s» '%name)][0]
    rows=[[None]*9 for _ in range(85)]
    i=start+1
    n=0
    while True:
        l=lines[i]; i+=1
        m=re.match(r'\s*«Lagrange interpolation coeff for window: (\d+), k: (\d+)» : .* r = (\d+)$',l)
        if m: rows[int(m[1])][int(m[2])]=int(m[3]); n+=1; continue
        m=re.match(r'\s*«z-value for window: (\d+)» : .* r = (\d+)$',l)
        if m: rows[int(m[1])][8]=int(m[2]); n+=1; continue
        if 'Gates and' in l: break
    assert n==765 and all(v is not None for r in rows for v in r)
    return rows
