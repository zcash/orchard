#!/usr/bin/env python3
"""Generate the regions of the reduction chip for the soundness proofs.

Usage, from any directory:

    python3 lean/scripts/proofgen/reduction_gen.py [--check] [<Circuit>]

where `<Circuit>` is `IronwoodRecovery` (the default). It reads
`Orchard/Circuit/<Circuit>/Arithmetic.lean` and writes
`Orchard/Proofs/Sound/<Circuit>/Reduction/Regions.lean`, which imports the hand-written
`Orchard/Proofs/Sound/<Circuit>/Reduction.lean`.

The module holds, in the namespace `Orchard.Circuit.<Circuit>`:

- for every shape that is nothing but words with their bits (`witness_words`,
  `limb_bits`, the range checks of `require_base_words` and of the carries), `bits`, the
  contract `Halo2.Gadgets.Utilities.Reduction.Bits.Contract` of each word, and `below`,
  its bound;
- for every namespace that `enforce_rows` lays out, `Constraints.carries`, the rows of
  its integer equality as `Reduction.Carries.Constraints`;
- for every component `utilities.reduction.reduce`, `contract`, the contract of `reduce`
  for the modulus whose limbs the component fixes;
- for every component `utilities.reduction.require_base_words`, `contract`, the contract
  of `require_base_words` over the cells that the canonicity check reads, given that the
  range-checked cells hold the same limbs; and
- for every component `utilities.reduction.base_words`, `contract`, the contract of
  `base_words`.

The module is generated because it spells what only the transcription knows: the offset
of each word and of each row of bits, and the name of the cell of each product, fixed
multiplier, addend, target, and carry of an integer equality, which is numbered among the
cells of its kind in the order the chip assigns them.

With `--check`, nothing is written: the exit code is 1 if the file is not what the
transcription renders to. The exit code is 2 if the transcription is not of the form that
this script expects.
"""
import argparse
import os
import re
import sys

LEAN = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# The columns of the chip (see `Orchard/Proofs/Sound/<Circuit>/Reduction.lean`).
TERMS = (44, 45, 46, 47)
COEFFICIENTS = (5, 6, 7, 8)
ADDEND, TARGET, CARRY = 48, 49, 50
# The gate that packs a word, with the number of bits and of rows of bits of the word, and
# the lemma of `ReductionChip` for it.
PACK = {
    "pack bounded integer": (64, 8, "bits64"),
    "pack bounded integer #1": (67, 9, "bits67"),
}
BIT = "bounded integer bit"
STEP = "integer equality with carries"
# The limbs of each modulus that `reduce` is called with, the name of the modulus in the
# halo2 library, and the stem of the names of `ReductionChip` for it.
MODULI = {
    (10108024940646105089, 2469829653919213789, 0, 2 ** 62):
        ("Halo2.Gadgets.Pasta.q", "scalar", "the order of the Pallas scalar field"),
    (11037532056220336129, 2469829653914515739, 0, 2 ** 62):
        ("Halo2.Gadgets.Pasta.p", "base", "the order of the Pallas base field"),
}
WIDTH = 100


class TranscriptionError(Exception):
    """The transcription is not of the form that this script expects."""


def expect(condition, message):
    if not condition:
        raise TranscriptionError(message)


class Transcription:
    """The structures and the cells of a transcription, by name."""

    def __init__(self, path):
        self.structures = {}   # name -> [(field, type)]
        self.order = []        # names of structures, in order
        self.cells = {}        # shape -> {cell: (kind, column, row)}
        current = None
        cell_shape = None
        structure = re.compile(r"^structure (.+?) \(.*where$")
        field = re.compile(r"^  («[^»]*») : (.*)$")
        cell = re.compile(r"^def («[^»]*») \(r : Region F\) : F := r\.(advice|fixed) (\d+) "
                          r"\(?(-?\d+)\)?$")
        with open(path, encoding="utf-8") as lines:
            for line in lines:
                line = line.rstrip("\n")
                if line.startswith("structure "):
                    found = structure.match(line)
                    current = found.group(1) if found else None
                    if current is not None:
                        self.structures[current] = []
                        self.order.append(current)
                    continue
                if line.startswith("namespace Cell."):
                    cell_shape = line[len("namespace Cell."):]
                    self.cells[cell_shape] = {}
                    current = None
                    continue
                if line.startswith("end Cell."):
                    cell_shape = None
                    continue
                if cell_shape is not None:
                    found = cell.match(line)
                    if found:
                        self.cells[cell_shape][found.group(1)] = (
                            found.group(2), int(found.group(3)), int(found.group(4)))
                    continue
                if current is not None:
                    found = field.match(line)
                    if found:
                        self.structures[current].append((found.group(1), found.group(2)))
                    elif line and not line.startswith("  "):
                        current = None

    def fields(self, name):
        expect(name in self.structures, "no structure %s" % name)
        return self.structures[name]

    def field(self, name, field):
        for found, kind in self.fields(name):
            if found == field:
                return kind
        raise TranscriptionError("%s has no field %s" % (name, field))

    def cell_at(self, shape, kind, column, row):
        """The name of the cell of a shape at a column and a row."""
        found = [name for name, at in self.cells.get(shape, {}).items()
                 if at == (kind, column, row)]
        expect(len(found) == 1,
               "shape %s has %d cells at %s %d, row %d" % (shape, len(found), kind, column, row))
        return found[0]


def literal(text):
    """The number that a cell is fixed to."""
    text = text.strip()
    found = re.fullmatch(r"\(\(2 \^ (\d+) : Nat\) : F\)", text)
    if found:
        return 2 ** int(found.group(1))
    expect(re.fullmatch(r"\d+", text) is not None, "not a number: %s" % text)
    return int(text)


def shape_of(kind):
    """The shape of a field `Shape.«S» c'.«region»`."""
    found = re.match(r"Shape\.(«[^»]*») ", kind)
    expect(found is not None, "not a region: %s" % kind)
    return found.group(1)


def wrap(line):
    """A line broken at spaces outside names, to the width of the modules, where it has
    such a space."""
    out = []
    while len(line) > WIDTH:
        indent = len(line) - len(line.lstrip())
        depth, cut = 0, -1
        for i, ch in enumerate(line[:WIDTH]):
            if ch == "«":
                depth += 1
            elif ch == "»":
                depth -= 1
            elif ch == " " and depth == 0 and i > indent:
                cut = i
        if cut < 0:
            break  # A single name longer than the width stands on its own line.
        out.append(line[:cut].rstrip())
        line = " " * (indent + 4) + line[cut + 1:]
    out.append(line)
    return out


def word_shapes(t):
    """The shapes that are words with their bits: name -> (gate, [offset of each word])."""
    shapes = {}
    for name in t.order:
        if not name.startswith("Shape."):
            continue
        gates = [f for f, kind in t.structures[name] if kind.startswith("Gate.")]
        packs = [f for f in gates if f[1:].split(" @ ")[0] in PACK]
        if not packs:
            continue
        others = [f for f in gates if f not in packs and f[1:].split(" @ ")[0] != BIT]
        if others or any(k.startswith("Lookup.") for _, k in t.structures[name]):
            continue
        kinds = {f[1:].split(" @ ")[0] for f in packs}
        expect(len(kinds) == 1, "%s packs words of two widths" % name)
        gate = kinds.pop()
        rows = PACK[gate][1]
        offsets = sorted(int(f[:-1].split(" @ ")[1]) for f in packs)
        expect(offsets == [rows * k for k in range(len(offsets))],
               "%s does not hold a word every %d rows" % (name, rows))
        for k in range(rows * len(offsets)):
            expect(any(f == "«%s @ %d»" % (BIT, k) for f in gates),
                   "%s has no bits at row %d" % (name, k))
        shapes[name[len("Shape."):]] = (gate, offsets)
    return shapes


def render_words(shape, gate, offsets):
    width, rows, lemma = PACK[gate]
    count = len(offsets)
    out = ["/-- The contract of `assign_bits` for each word of a region of the shape",
           "`%s`. -/" % shape[1:-1],
           "theorem Arithmetic.Shape.%s.bits {r : Region Fp} (h : Shape.%s r) :" % (shape, shape),
           "    ∀ k : ℕ, k < %d → Reduction.Bits.Contract %d (r.advice %d ((%d * k : ℕ) : ℤ))"
           % (count, width, TARGET, rows),
           "      (ReductionChip.bit r ((%d * k : ℕ) : ℤ)) := by" % rows,
           "  intro k hk",
           "  interval_cases k"]
    for offset in offsets:
        bits = ", ".join("h.«%s @ %d»" % (BIT, offset + j) for j in range(rows))
        out += ["  · refine Reduction.Bits.sound (ReductionChip.%s h.«%s @ %d» ?_)"
                % (lemma, gate, offset),
                "    intro j hj",
                "    interval_cases j",
                "    exacts [%s]" % bits]
    out += ["",
            "/-- Each word of a region of the shape `%s` is below `2 ^ %d`. -/"
            % (shape[1:-1], width),
            "theorem Arithmetic.Shape.%s.below {r : Region Fp} (h : Shape.%s r) :" % (shape, shape),
            "    ∀ k : ℕ, k < %d → Below (2 ^ %d) (r.advice %d ((%d * k : ℕ) : ℤ)) :="
            % (count, width, TARGET, rows),
            "  fun k hk => (h.bits k hk).below",
            ""]
    return out


def equality_namespaces(t, words):
    """The namespaces of `enforce_rows`: name -> (shape of the equality, rows)."""
    found = {}
    for name in t.order:
        if not (name.startswith("Namespace.") and name.endswith(".Constraints")):
            continue
        fields = dict(t.structures[name])
        if set(k for k in fields if "/" not in k) != {"«integer equality»",
                                                       "«range-checked carries»"}:
            continue
        shape = shape_of(fields["«integer equality»"])
        carries = shape_of(fields["«range-checked carries»"])
        rows = len([f for f, k in t.fields("Shape." + shape) if f.startswith("«%s @ " % STEP)])
        expect(carries in words and len(words[carries][1]) == rows
               and words[carries][0] == "pack bounded integer #1",
               "%s does not range-check %d carries" % (name, rows))
        found[name[len("Namespace."):-len(".Constraints")]] = (shape, carries, rows)
    return found


def numbered(stem, k):
    return "«%s»" % stem if k == 0 else "«%s #%d»" % (stem, k)


def render_namespace(t, name, shape, carries, rows):
    first = t.cell_at(shape, "advice", CARRY, 0)
    last = t.cell_at(shape, "advice", CARRY, rows)
    expect(t.field("Shape." + shape, first).endswith("= 0"), "%s: first carry" % shape)
    expect(t.field("Shape." + shape, last).endswith("= 0"), "%s: last carry" % shape)
    region = "c.«integer equality»"
    gates = ", ".join("h.«integer equality».«%s @ %d»" % (STEP, i) for i in range(rows))
    out = ["/-- The rows of the integer equality of the namespace `%s`. -/" % name[1:-1],
           "theorem Arithmetic.Namespace.%s.Constraints.carries {c : Namespace.%s.Cells Fp}"
           % (name, name),
           "    (h : Namespace.%s.Constraints c) :" % name,
           "    Reduction.Carries.Constraints %d" % rows,
           "      (fun i => %s.advice 44 i * %s.fixed 5 i" % (region, region),
           "        + %s.advice 45 i * %s.fixed 6 i" % (region, region),
           "        + %s.advice 46 i * %s.fixed 7 i" % (region, region),
           "        + %s.advice 47 i * %s.fixed 8 i)" % (region, region),
           "      (fun i => %s.advice 48 i) (fun i => %s.advice 49 i)" % (region, region),
           "      (fun i => %s.advice 50 i) := by" % region,
           "  refine ReductionChip.carries h.«integer equality».%s ?_" % first,
           "    h.«integer equality».%s ?_" % last,
           "  · intro i hi",
           "    interval_cases i",
           "    exacts [%s]" % gates,
           "  · intro i hi",
           "    interval_cases i"]
    for k in range(rows):
        carry = t.cell_at(carries, "advice", TARGET, 9 * k)
        copy = "«range-checked carries / %s»" % carry[1:-1]
        t.field("Namespace.%s.Constraints" % name, copy)
        out += ["    · exact (show c.«range-checked carries».advice 49 ((%d : ℕ) : ℤ)" % (9 * k),
                "          = c.«integer equality».advice 50 (((%d : ℕ) : ℤ) + 1) from" % k,
                "        h.%s) ▸ h.«range-checked carries».below %d (by norm_num)" % (copy, k)]
    return out + [""]


class Equality:
    """One integer equality of a component: the cells of its rows, and what holds of each.

    `path` is the fields from the component to the region of the equality, and `prefix`
    the names of those fields as the equalities of the component spell them.
    """

    def __init__(self, t, component, path, shape):
        self.t, self.component, self.path, self.shape = t, component, path, shape
        self.region = "n." + ".".join(path)
        self.proof = "h." + ".".join(path)
        self.prefix = " / ".join(p[1:-1] for p in path)

    def fixed(self, kind, column, row):
        """The field of the shape that fixes a cell, and the number it fixes."""
        cell = self.t.cell_at(self.shape, kind, column, row)
        text = self.t.field("Shape." + self.shape, cell)
        return "%s.%s" % (self.proof, cell), literal(text.split(" = ")[1])

    def is_fixed(self, kind, column, row):
        cell = self.t.cell_at(self.shape, kind, column, row)
        return any(f == cell for f, _ in self.t.fields("Shape." + self.shape))

    def copied(self, column, row):
        """The equality of the component that copies into a cell, and the region, shape,
        and coordinates of the cell it copies."""
        cell = self.t.cell_at(self.shape, "advice", column, row)
        field = "«%s / %s»" % (self.prefix, cell[1:-1])
        text = self.t.field("Component.%s.Constraints" % self.component, field)
        found = re.fullmatch(r"Cell\.(«[^»]*»)\.(«[^»]*») c'\.(.*) = "
                             r"Cell\.(«[^»]*»)\.(«[^»]*») c'\.(.*)", text)
        expect(found is not None, "not a copy: %s" % text)
        expect(found.group(1) == self.shape and found.group(2) == cell,
               "%s does not copy into %s" % (field, cell))
        source_shape, source_cell, source = found.group(4), found.group(5), found.group(6)
        at = self.t.cells[source_shape][source_cell]
        return "h." + field, source, at


def have(name, statement, proof):
    return ["      have %s : %s :=" % (name, statement), "        %s" % proof]


def limb_region(t, component, field, count):
    """A field of a component that is a region of `count` words of 64 bits."""
    kind = t.field("Component.%s.Constraints" % component, field)
    return shape_of(kind)


def render_canonical(eq, limbs, complement, maximum, max_words, external):
    """The three goals of `Carries.Constraints.congr` for a canonicity check: the
    products are the limbs, the addends the complement, and the targets the limbs of the
    modulus less one. With `external`, the limbs are the cells of the equality itself."""
    out = ["  · intro i hi", "    interval_cases i"]
    for i in range(4):
        block, names = [], []
        if not external:
            proof, source, at = eq.copied(TERMS[0], i)
            expect(source == limbs and at == ("advice", TARGET, 8 * i),
                   "row %d of %s does not read limb %d" % (i, eq.prefix, i))
            block += have("t0", "%s.advice 44 ((%d : ℕ) : ℤ) = n.%s.advice 49 ((%d : ℕ) : ℤ)"
                          % (eq.region, i, limbs, 8 * i), proof)
            names.append("t0")
        proof, value = eq.fixed("fixed", COEFFICIENTS[0], i)
        expect(value == 1, "row %d of %s does not multiply by one" % (i, eq.prefix))
        block += have("f0", "%s.fixed 5 ((%d : ℕ) : ℤ) = ((1 : ℕ) : Fp)" % (eq.region, i), proof)
        names.append("f0")
        for j in range(1, 4):
            proof, value = eq.fixed("advice", TERMS[j], i)
            expect(value == 0, "row %d of %s has a product %d" % (i, eq.prefix, j))
            block += have("t%d" % j, "%s.advice %d ((%d : ℕ) : ℤ) = ((0 : ℕ) : Fp)"
                          % (eq.region, TERMS[j], i), proof)
            names.append("t%d" % j)
        block[0] = "    ·" + block[0][5:]
        out += block + ["      rw [%s]" % ", ".join(names), "      norm_num"]
    out += ["  · intro i hi", "    interval_cases i"]
    for i in range(4):
        proof, source, at = eq.copied(ADDEND, i)
        expect(source == complement and at == ("advice", TARGET, 8 * i),
               "row %d of %s does not add complement limb %d" % (i, eq.prefix, i))
        out.append("    · exact %s" % proof)
    out += ["  · intro i hi", "    interval_cases i"]
    for i in range(4):
        proof, source, at = eq.copied(TARGET, i)
        expect(source == maximum and at == ("advice", TARGET, i),
               "row %d of %s does not target limb %d of the maximum" % (i, eq.prefix, i))
        shape = shape_of(eq.t.field("Component.%s.Constraints" % eq.component,
                                    "«%s»" % maximum[1:-1]))
        cell = eq.t.cell_at(shape, "advice", TARGET, i)
        expect(literal(eq.t.field("Shape." + shape, cell).split(" = ")[1]) == max_words[i],
               "limb %d of %s is not that of the modulus less one" % (i, maximum))
        out += ["    · exact (show %s.advice 49 ((%d : ℕ) : ℤ) = _ from" % (eq.region, i),
                "        %s).trans" % proof,
                "        (show _ = ((ReductionChip.%%sMaxWords %d : ℕ) : Fp) from" % i,
                "          h.%s.%s)" % (maximum, cell)]
    return out


def render_reduce(t, component):
    constraints = "Component.%s.Constraints" % component
    fields = dict(t.fields(constraints))
    w = ["«utilities.reduction.witness_words #%d»" % k for k in range(3)]
    for k, count in zip(range(3), (5, 4, 4)):
        expect(w[k] in fields, "%s has no %s" % (component, w[k]))
    qr_namespace = re.match(r"Namespace\.(«[^»]*»)\.", fields["«quotient and remainder»"]).group(1)
    cr_namespace = re.match(r"Namespace\.(«[^»]*»)\.", fields["«canonical remainder»"]).group(1)
    qr_shape = shape_of(t.field("Namespace.%s.Constraints" % qr_namespace, "«integer equality»"))
    cr_shape = shape_of(t.field("Namespace.%s.Constraints" % cr_namespace, "«integer equality»"))
    qr = Equality(t, component, ["«quotient and remainder»", "«integer equality»"], qr_shape)
    cr = Equality(t, component, ["«canonical remainder»", "«integer equality»"], cr_shape)
    modulus = tuple(qr.fixed("fixed", COEFFICIENTS[j], 3)[1] for j in range(4))
    expect(modulus in MODULI, "%s reduces modulo unknown limbs %s" % (component, modulus))
    lean_name, stem, doc = MODULI[modulus]
    max_words = list(modulus)
    max_words[0] -= 1
    words = "ReductionChip.%sWords" % stem
    out = ["/-- The contract of `reduce` modulo %s, for one call of the" % doc,
           "component `%s`: the digest is the target limbs of the integer" % component[1:-1],
           "equality of the namespace `quotient and remainder`, and the result is the limbs of",
           "the second region of `witness_words`. -/",
           "theorem Arithmetic.Component.%s.contract" % component,
           "    {n : Component.%s.Cells Fp}" % component,
           "    (h : Component.%s.Constraints n) :" % component,
           "    Reduction.Reduce.Contract %s" % lean_name,
           "      (fun i => %s.advice 49 i)" % qr.region,
           "      (fun i => n.%s.advice 49 ((8 * i : ℕ) : ℤ)) := by" % w[1],
           "  refine Reduction.Reduce.sound",
           "    (q := fun i => n.%s.advice 49 ((8 * i : ℕ) : ℤ))" % w[0],
           "    (c := fun i => n.%s.advice 49 ((8 * i : ℕ) : ℤ))" % w[2],
           "    (m := fun i => (%s i : Fp))" % words,
           "    (max := fun i => (ReductionChip.%sMaxWords i : Fp))" % stem,
           "    ⟨h.%s.below, h.%s.below," % (w[0], w[1]),
           "      h.«quotient and remainder».carries.congr ?_ ?_ fun _ _ => rfl,",
           "      ⟨h.%s.below, h.«canonical remainder».carries.congr ?_ ?_ ?_⟩⟩" % w[2],
           "    ReductionChip.%sWords_limbs ReductionChip.value_%sWords" % (stem, stem),
           "    ReductionChip.%sMaxWords_limbs ReductionChip.value_%sMaxWords" % (stem, stem),
           "  · intro i hi",
           "    interval_cases i"]
    for i in range(8):
        block, names = [], []
        for j in range(4):
            if j <= i and i - j < 5:
                proof, source, at = qr.copied(TERMS[j], i)
                expect(source == w[0] and at == ("advice", TARGET, 8 * (i - j)),
                       "product %d of row %d of %s is not of quotient limb %d"
                       % (j, i, component, i - j))
                block += have("t%d" % j,
                              "%s.advice %d ((%d : ℕ) : ℤ) = n.%s.advice 49 ((%d : ℕ) : ℤ)"
                              % (qr.region, TERMS[j], i, w[0], 8 * (i - j)), proof)
                proof, value = qr.fixed("fixed", COEFFICIENTS[j], i)
                expect(value == modulus[j],
                       "product %d of row %d of %s is not by limb %d of the modulus"
                       % (j, i, component, j))
                block += have("f%d" % j, "%s.fixed %d ((%d : ℕ) : ℤ) = ((%s %d : ℕ) : Fp)"
                              % (qr.region, COEFFICIENTS[j], i, words, j), proof)
                names += ["t%d" % j, "f%d" % j]
            else:
                proof, value = qr.fixed("advice", TERMS[j], i)
                expect(value == 0, "row %d of %s has a product %d" % (i, component, j))
                block += have("t%d" % j, "%s.advice %d ((%d : ℕ) : ℤ) = ((0 : ℕ) : Fp)"
                              % (qr.region, TERMS[j], i), proof)
                names.append("t%d" % j)
        block[0] = "    ·" + block[0][5:]
        out += block + ["      rw [%s]" % ", ".join(names),
                        "      simp only [Reduction.Reduce.products, Finset.sum_range_succ,",
                        "        Finset.sum_range_zero]",
                        "      norm_num [%s]" % words]
    out += ["  · intro i hi", "    interval_cases i"]
    for i in range(8):
        if i < 4:
            proof, source, at = qr.copied(ADDEND, i)
            expect(source == w[1] and at == ("advice", TARGET, 8 * i),
                   "row %d of %s does not add remainder limb %d" % (i, component, i))
            block = have("a", "%s.advice 48 ((%d : ℕ) : ℤ) = n.%s.advice 49 ((%d : ℕ) : ℤ)"
                         % (qr.region, i, w[1], 8 * i), proof)
        else:
            proof, value = qr.fixed("advice", ADDEND, i)
            expect(value == 0, "row %d of %s has an addend" % (i, component))
            block = have("a", "%s.advice 48 ((%d : ℕ) : ℤ) = ((0 : ℕ) : Fp)" % (qr.region, i),
                         proof)
        block[0] = "    ·" + block[0][5:]
        out += block + ["      rw [a]", "      norm_num"]
    canonical = render_canonical(cr, w[1], w[2], "«modulus minus one limbs»", max_words, False)
    out += [line.replace("%sMaxWords", "%sMaxWords" % stem) for line in canonical]
    return out + [""]


def render_require(t, component):
    constraints = "Component.%s.Constraints" % component
    fields = dict(t.fields(constraints))
    for field in ("«range-check base words»", "«utilities.reduction.witness_words»",
                  "«maximum base limbs»", "«canonical base words»"):
        expect(field in fields, "%s has no %s" % (component, field))
    namespace = re.match(r"Namespace\.(«[^»]*»)\.", fields["«canonical base words»"]).group(1)
    shape = shape_of(t.field("Namespace.%s.Constraints" % namespace, "«integer equality»"))
    eq = Equality(t, component, ["«canonical base words»", "«integer equality»"], shape)
    modulus = [m for m in MODULI if MODULI[m][1] == "base"][0]
    max_words = list(modulus)
    max_words[0] -= 1
    out = ["/-- The contract of `require_base_words` for one call of the component",
           "`%s`, over the cells that its canonicity check reads," % component[1:-1],
           "given that the cells that it range-checks hold the same limbs: both are copies of",
           "the limbs of the caller. -/",
           "theorem Arithmetic.Component.%s.contract" % component,
           "    {n : Component.%s.Cells Fp}" % component,
           "    (h : Component.%s.Constraints n)" % component,
           "    (hx : ∀ i : ℕ, i < 4 → n.«range-check base words».advice 49 ((8 * i : ℕ) : ℤ)",
           "      = %s.advice 44 (i : ℤ)) :" % eq.region,
           "    Reduction.RequireBaseWords.Contract (fun i => %s.advice 44 i) := by" % eq.region,
           "  refine Reduction.RequireBaseWords.sound",
           "    (c := fun i => n.«utilities.reduction.witness_words».advice 49 ((8 * i : ℕ) : ℤ))",
           "    (max := fun i => (ReductionChip.baseMaxWords i : Fp))",
           "    ⟨fun i hi => hx i hi ▸ h.«range-check base words».below i hi,",
           "      h.«utilities.reduction.witness_words».below,",
           "      h.«canonical base words».carries.congr ?_ ?_ ?_⟩",
           "    ReductionChip.baseMaxWords_limbs ReductionChip.value_baseMaxWords"]
    canonical = render_canonical(eq, None, "«utilities.reduction.witness_words»",
                                 "«maximum base limbs»", max_words, True)
    out += [line.replace("%sMaxWords", "baseMaxWords") for line in canonical]
    return out + [""]


def render_base_words(t, component):
    constraints = "Component.%s.Constraints" % component
    fields = dict(t.fields(constraints))
    inner_field = "«utilities.reduction.require_base_words»"
    for field in ("«utilities.reduction.witness_words»", "«bind canonical base field limbs»",
                  inner_field):
        expect(field in fields, "%s has no %s" % (component, field))
    inner = re.match(r"Component\.(«[^»]*»)\.", fields[inner_field]).group(1)
    limbs = "n.«utilities.reduction.witness_words»"
    bind = "n.«bind canonical base field limbs»"
    rc = "n.%s.«range-check base words»" % inner_field
    ie = "n.%s.«canonical base words».«integer equality»" % inner_field
    bind_shape = shape_of(fields["«bind canonical base field limbs»"])
    rc_shape = shape_of(t.field("Component.%s.Constraints" % inner, "«range-check base words»"))
    namespace = re.match(r"Namespace\.(«[^»]*»)\.",
                         t.field("Component.%s.Constraints" % inner,
                                 "«canonical base words»")).group(1)
    ie_shape = shape_of(t.field("Namespace.%s.Constraints" % namespace, "«integer equality»"))
    out = ["/-- The contract of `base_words` for one call of the component",
           "`%s`: the field element is the cell that the region" % component[1:-1],
           "`bind canonical base field limbs` copies, and the limbs are those of the region of",
           "`witness_words`. -/",
           "theorem Arithmetic.Component.%s.contract" % component,
           "    {n : Component.%s.Cells Fp}" % component,
           "    (h : Component.%s.Constraints n) :" % component,
           "    Reduction.BaseWords.Contract (%s.advice 49 0)" % bind,
           "      (fun i => %s.advice 49 ((8 * i : ℕ) : ℤ)) := by" % limbs]
    for i in range(4):
        b = t.cell_at(bind_shape, "advice", TERMS[i], 0)
        r = t.cell_at(rc_shape, "advice", TARGET, 8 * i)
        m = t.cell_at(ie_shape, "advice", TERMS[0], i)
        names = ("«bind canonical base field limbs / %s»" % b[1:-1],
                 "«utilities.reduction.require_base_words / range-check base words / %s»"
                 % r[1:-1],
                 "«utilities.reduction.require_base_words / canonical base words / "
                 "integer equality / %s»" % m[1:-1])
        for name in names:
            expect(t.field(constraints, name).endswith(
                "Cell.«range-checked limbs #1».%s c'.«utilities.reduction.witness_words»"
                % numbered("limb", i)), "%s does not copy limb %d" % (name, i))
        out += ["  have b%d : %s.advice %d 0 = %s.advice 49 ((%d : ℕ) : ℤ) :="
                % (i, bind, TERMS[i], limbs, 8 * i),
                "    h.%s" % names[0],
                "  have r%d : %s.advice 49 ((%d : ℕ) : ℤ) = %s.advice 49 ((%d : ℕ) : ℤ) :="
                % (i, rc, 8 * i, limbs, 8 * i),
                "    h.%s" % names[1],
                "  have m%d : %s.advice 44 ((%d : ℕ) : ℤ) = %s.advice 49 ((%d : ℕ) : ℤ) :="
                % (i, ie, i, limbs, 8 * i),
                "    h.%s" % names[2]]
    out += ["  obtain ⟨w, hw, hlt⟩ := Component.%s.contract h.%s (by" % (inner, inner_field),
            "    intro i hi",
            "    interval_cases i",
            "    exacts [r0.trans m0.symm, r1.trans m1.symm, r2.trans m2.symm, r3.trans m3.symm])",
            "  have hw' : Reduction.Limbs 4",
            "      (fun i => %s.advice 49 ((8 * i : ℕ) : ℤ)) w := by" % limbs,
            "    intro i hi",
            "    have e := hw i hi",
            "    interval_cases i",
            "    exacts [⟨m0.symm.trans e.1, e.2⟩, ⟨m1.symm.trans e.1, e.2⟩,",
            "      ⟨m2.symm.trans e.1, e.2⟩, ⟨m3.symm.trans e.1, e.2⟩]",
            "  have g := ReductionChip.bind h.«bind canonical base field limbs».«bind base field "
            "encoding @ 0»",
            "  rw [b0, b1, b2, b3] at g",
            "  have hb : Reduction.BaseFromWords.Constraints (%s.advice 49 0)" % bind,
            "      (fun i => %s.advice 49 ((8 * i : ℕ) : ℤ)) := g" % limbs,
            "  exact ⟨w, hw', ((Reduction.BaseFromWords.sound hb).val hw' hlt).symm⟩",
            ""]
    return out


MODULE = """-- Generated by `scripts/proofgen/reduction_gen.py`. Do not edit.
module

import Mathlib.Tactic.IntervalCases
public import Orchard.Proofs.Sound.{circuit}.Reduction

/-!
# The regions of the reduction chip in the `{circuit}` circuit

The regions, the namespaces, and the components that `ReductionConfig` lays out, read as
the constraints of `Halo2.Gadgets.Utilities.Reduction` with the lemmas of
`Orchard/Proofs/Sound/{circuit}/Reduction.lean`:

- `Shape.«S».bits` and `Shape.«S».below`, for each shape `S` that is words with their
  bits: the contract of `assign_bits` for each word, and its bound;
- `Namespace.«N».Constraints.carries`, for each namespace `N` of `enforce_rows`: the rows
  of its integer equality; and
- `Component.«C».contract`, for each component `C` of `reduce`, `require_base_words`,
  and `base_words`: the contract of the instruction.

Each is stated of a shape, a namespace, or a component, so it applies wherever the
circuit holds one.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open Arithmetic

"""


def render(circuit):
    t = Transcription(os.path.join(LEAN, "Orchard", "Circuit", circuit, "Arithmetic.lean"))
    words = word_shapes(t)
    expect(words, "the circuit has no region of the reduction chip")
    lines = []
    for shape, (gate, offsets) in words.items():
        lines += render_words(shape, gate, offsets)
    for name, (shape, carries, rows) in equality_namespaces(t, words).items():
        lines += render_namespace(t, name, shape, carries, rows)
    components = [name[len("Component."):-len(".Constraints")] for name in t.order
                  if name.startswith("Component.«utilities.reduction.")
                  and name.endswith(".Constraints")]
    stem = lambda c: re.sub(r" #\d+»$", "»", c)  # noqa: E731
    for kind, renderer in (("«utilities.reduction.reduce»", render_reduce),
                           ("«utilities.reduction.require_base_words»", render_require),
                           ("«utilities.reduction.base_words»", render_base_words)):
        for component in components:
            if stem(component) == kind:
                lines += renderer(t, component)
    body = "\n".join(wrapped for line in lines for wrapped in wrap(line))
    return MODULE.format(circuit=circuit) + body + "\nend Orchard.Circuit.%s\n" % circuit


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--check", action="store_true")
    parser.add_argument("circuit", nargs="?", default="IronwoodRecovery")
    args = parser.parse_args()
    try:
        text = render(args.circuit)
    except TranscriptionError as error:
        print("reduction_gen.py: %s" % error, file=sys.stderr)
        sys.exit(2)
    path = os.path.join(LEAN, "Orchard", "Proofs", "Sound", args.circuit, "Reduction",
                        "Regions.lean")
    if args.check:
        try:
            with open(path, encoding="utf-8") as current:
                same = current.read() == text
        except FileNotFoundError:
            same = False
        if not same:
            print("%s is not what the transcription renders to" % path, file=sys.stderr)
            sys.exit(1)
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as out:
        out.write(text)
    print("wrote %s" % path)


if __name__ == "__main__":
    main()
