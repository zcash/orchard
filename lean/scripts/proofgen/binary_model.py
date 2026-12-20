#!/usr/bin/env python3
"""A model of the binary transcription `Orchard/Circuit/IronwoodRecovery/Binary.lean`.

The module parses the transcription completely, instantiates the tree of templates from
`circuit`, and evaluates it symbolically, so that the scripts that generate the Lean
proofs about the binary circuit can ask what each template is given at each place where
the circuit uses it. Run it to print statistics and to run every check:

    python3 scripts/proofgen/binary_model.py

A bit is an affine form over GF(2): a `frozenset` of atoms whose sum it is. The atoms
are `ONE_ATOM` (the constant), `2 * i` (slot `i`), and `2 * i + 1` (derived form `i`),
and, where a template is evaluated on its own (`Model.local`), a negative number for each
bit of each of its inputs (`Template.bit_atom`). Adding two bits is the symmetric
difference of the sets.

A derived form is an atom, and is not replaced by the form that defines it. The builder
of the circuit treats a derived wire as one wire: the constants that it folds and the
bits that it cancels are decided by the identity of the wires alone. So the relations
among the inputs of a template that its gates rely on hold with derived forms as atoms,
and such a relation follows from the relations among the inputs of the parent by
unfolding the definitions of the parent and nothing else. With the forms expanded, more
relations would hold, but proving them would take the constraints of other segments.
What the constraints let the model check of a derived form is checked instead: each is
defined once, by a form that reads only earlier derived forms, and each gate that reads
it is allocated after every slot that the form reads (`Model.check`); and the form of
each derived form of an adder is the sum bit that the adder computes (`read_add`).
"""

import re
import sys
from collections import defaultdict
from pathlib import Path

LEAN = Path(__file__).resolve().parent.parent.parent
BINARY = LEAN / "Orchard/Circuit/IronwoodRecovery/Binary.lean"

ONE_ATOM = -1
ZERO = frozenset()
ONE = frozenset((ONE_ATOM,))


class ParseError(Exception):
    """A line of the transcription that the grammar does not cover."""


class ReadingError(Exception):
    """A template that does not say what its kind of gadget computes."""


# ---------------------------------------------------------------------------
# Expressions.
# ---------------------------------------------------------------------------

TOKEN = re.compile(
    r"\s*(«[^»]*»|0x[0-9a-f]+|\d+|#v\[|\^\^\^|&&&|\+\+\+|\^\^|&&|"
    r"[A-Za-z_][A-Za-z0-9_']*|[()\[\],:.=+#])"
)

# Left and right binding powers, as Lean and the prelude declare them.
BINARY_OPS = {
    "=": (50, 51),
    "^^": (33, 34),
    "&&": (35, 36),
    "^^^": (58, 59),
    "&&&": (60, 61),
    "+++": (65, 65),
    "+": (65, 66),
}


def tokenize(text):
    tokens, at = [], 0
    text = text.rstrip()
    while at < len(text):
        m = TOKEN.match(text, at)
        if not m:
            raise ParseError(f"no token at {text[at:at + 40]!r} in {text[:200]!r}")
        tokens.append(m.group(1))
        at = m.end()
    return tokens


class ExprParser:
    """A parser of the expressions of the transcription.

    The nodes are tuples: `("s",)`, `("field", e, name)`, `("shift", e, part)`,
    `("slots" | "deriveds" | "slot" | "derived", e, k)`, `("extract", e, start, len)`,
    `("getbit", e, i)`, `("get", e, i)`, `("rot", e, r)`, `("toNat", e)`,
    `("asc", e, n)`, `("const", value, n)`, `("bool", b)`, `("vec", [e])`,
    `("bin", op, l, r)`, `("maj", x, y, z)`, `("bmaj", x, y, z)`, `("fill", n, bit)`,
    `("oflist", [bit])`, `("words", e)`, `("unwords", e)`, `("cells", [name])`,
    `("binding", cell, bits)`, and `("bindslices", cell, n, bits)`.
    """

    def __init__(self, text):
        self.text = text
        self.tokens = tokenize(text)
        self.at = 0

    def fail(self, what):
        raise ParseError(f"{what} at token {self.at} of {self.text[:300]!r}")

    def peek(self):
        return self.tokens[self.at] if self.at < len(self.tokens) else None

    def next(self):
        token = self.peek()
        if token is None:
            self.fail("unexpected end")
        self.at += 1
        return token

    def expect(self, token):
        if self.next() != token:
            self.at -= 1
            self.fail(f"expected {token!r}, found {self.peek()!r}")

    def number(self):
        token = self.next()
        if token.startswith("0x"):
            return int(token, 16)
        if token.isdigit():
            return int(token)
        self.at -= 1
        self.fail(f"expected a number, found {token!r}")

    def whole(self):
        e = self.expr(0)
        if self.peek() is not None:
            self.fail(f"trailing {self.peek()!r}")
        return e

    def expr(self, min_power):
        left = self.application()
        while True:
            op = self.peek()
            if op not in BINARY_OPS:
                return left
            power, right_power = BINARY_OPS[op]
            if power < min_power:
                return left
            self.next()
            left = ("bin", op, left, self.expr(right_power))

    def application(self):
        token = self.peek()
        if token in ("Bool", "BitVec"):
            self.next()
            self.expect(".")
            name = self.next()
            if name == "majority":
                args = (self.argument(), self.argument(), self.argument())
                return ("bmaj" if token == "Bool" else "maj",) + args
            if token == "BitVec" and name == "fill":
                n = self.number()
                return ("fill", n, self.argument())
            if token == "BitVec" and name == "ofBoolListLE":
                self.expect("[")
                bits = [self.expr(0)]
                while self.peek() == ",":
                    self.next()
                    bits.append(self.expr(0))
                self.expect("]")
                return ("oflist", bits)
            self.fail(f"unknown function {token}.{name}")
        if token in ("words", "unwords"):
            self.next()
            return (token, self.argument())
        if token == "Binding":
            self.next()
            self.expect("modulus")
            cell = self.argument()
            return ("binding", cell, self.argument())
        if token == "BindSlices":
            self.next()
            self.expect("modulus")
            cell = self.argument()
            n = self.number()
            return ("bindslices", cell, n, self.argument())
        return self.argument()

    def argument(self):
        token = self.next()
        if token == "(":
            e = self.expr(0)
            if self.peek() == ":":
                self.next()
                self.expect("BitVec")
                e = ("asc", e, self.number())
            self.expect(")")
            return self.postfix(e)
        if token == "#v[":
            words = [self.expr(0)]
            while self.peek() == ",":
                self.next()
                words.append(self.expr(0))
            self.expect("]")
            return ("vec", words)
        if token in ("true", "false"):
            return ("bool", token == "true")
        if token == "s":
            return self.postfix(("s",))
        if token.startswith("0x") or token.isdigit():
            value = int(token, 16) if token.startswith("0x") else int(token)
            self.expect("#")
            return ("const", value, self.number())
        self.at -= 1
        self.fail(f"unexpected {token!r}")

    def postfix(self, e):
        while self.peek() == ".":
            self.next()
            name = self.next()
            if name.startswith("«"):
                e = ("field", e, name[1:-1])
            elif name in ("slots", "deriveds", "slot", "derived"):
                e = (name, e, self.number())
            elif name == "extractLsb'":
                start = self.number()
                e = ("extract", e, start, self.number())
            elif name == "getLsbD":
                e = ("getbit", e, self.number())
            elif name == "get":
                e = ("get", e, self.number())
            elif name == "rotateRight":
                e = ("rot", e, self.number())
            elif name == "toNat":
                e = ("toNat", e)
            elif name == "shift":
                self.expect("layout")
                self.expect(".")
                part = self.next()
                e = ("shift", e, part[1:-1] if part.startswith("«") else part)
            elif name == "cells" and e == ("s",):
                path = []
                while self.peek() == ".":
                    self.next()
                    field = self.next()
                    if not field.startswith("«"):
                        self.fail(f"unexpected cell {field!r}")
                    path.append(field[1:-1])
                e = ("cells", path)
            else:
                self.fail(f"unknown method {name!r}")
        return e


def parse_expr(text):
    return ExprParser(text).whole()


# ---------------------------------------------------------------------------
# Templates.
# ---------------------------------------------------------------------------


class Port:
    """An input of a template: `width` bits, or `count` words of `width` bits."""

    def __init__(self, name, width, count, unnamed):
        self.name = name
        self.width = width
        self.count = count
        # Whether the circuit does not name the bits where the template is used.
        self.unnamed = unnamed

    @property
    def bits(self):
        return self.width * (self.count or 1)

    @property
    def type(self):
        return ("vec", self.width, self.count) if self.count else self.width

    def lean_type(self):
        if self.count:
            return f"Vector (BitVec {self.width}) {self.count}"
        return f"BitVec {self.width}"


class Def:
    """A defined name of a template: `expr` of type `type`."""

    def __init__(self, name, type_, expr, text):
        self.name = name
        self.type = type_
        self.expr = expr
        self.text = text


class Child:
    """A child segment: the template `template` at the part `name` of the layout."""

    def __init__(self, name, template, cells, assigns):
        self.name = name
        self.template = template
        # The field of the cells of the parent that the child is given, or `None`.
        self.cells = cells
        # The inputs, in the order of the transcription: `(port, expr, text)`.
        self.assigns = assigns


class Field:
    """A field of the `Constraints` of a template.

    `kind` is `child`, `slot`, `derived`, `slots`, `deriveds`, `addition`, or `binding`.
    For the gates and the derived forms, `index` is the index in the template of the
    first slot or form, `width` their number, and `rhs` what they are stated to be. For
    an addition, `width` is the number of slots of the sum with its carries, and
    `operands` are the words that are added. `part` is the part of the layout that the
    left-hand side is shifted to, or `None`.
    """

    def __init__(self, kind, name, **more):
        self.kind = kind
        self.name = name
        self.index = None
        self.width = None
        self.part = None
        self.rhs = None
        self.operands = None
        self.text = None
        self.__dict__.update(more)

    def lean_name(self):
        return f"«{self.name}»" if self.kind == "child" else self.name


def parse_type(text):
    m = re.fullmatch(r"BitVec (\d+)", text)
    if m:
        return int(m.group(1))
    m = re.fullmatch(r"Vector \(BitVec (\d+)\) (\d+)", text)
    if m:
        return ("vec", int(m.group(1)), int(m.group(2)))
    raise ParseError(f"unknown type {text!r}")


HEADER = re.compile(
    r"/-- `(.+)`: (\d+) slots? and (\d+) derived forms?, at (\d+) places? in the circuit\. -/"
)
CELLS_TYPE = "Orchard.Circuit.IronwoodRecovery.Arithmetic.Circuit.BinaryBound."


class Template:
    """A template of the transcription, `Segment.«name»`."""

    def __init__(self, name):
        self.name = name
        self.kind = None
        self.n_slots = self.n_derived = self.places = None
        self.cells = None
        self.ports = []
        self.port = {}
        # The parts of the layout, in order: `(name, expr)`, where `expr` is
        # `("lit", s, d)`, `("after", previous, template)`, or `("plus", previous, s, d)`.
        self.layout_exprs = []
        # Where each part starts: `name -> (slots, derived)`, with `size`.
        self.layout = {}
        # The defined names and the child segments, in the order of the transcription.
        self.items = []
        self.defs = {}
        self.children = {}
        self.fields = []
        # The inputs that are not gates: `(first slot, number)`.
        self.inputs = []
        # The field that states each slot and each derived form that the template
        # builds itself, and the index of the slot or form in the run of the field.
        self.slot_field = {}
        self.derived_field = {}
        self._bit_index = None

    def lean(self):
        return f"Segment.«{self.name}»"

    # The bits of the inputs, in the order of the ports: `(port, word, bit)`, where
    # `word` is `None` for a port that is one word.
    def port_bits(self):
        if self._bit_index is None:
            self._bit_index = []
            for port in self.ports:
                for word in range(port.count) if port.count else [None]:
                    for bit in range(port.width):
                        self._bit_index.append((port.name, word, bit))
        return self._bit_index

    def bit_atom(self, index):
        """The atom of bit `index` of `port_bits` where the template is alone."""
        return -2 - index

    def atom_bit(self, atom):
        return self.port_bits()[-2 - atom]

    def bit_term(self, bit, s="s"):
        """The Lean term of an input bit."""
        port, word, index = bit
        if word is None:
            return f"{s}.«{port}».getLsbD {index}"
        return f"({s}.«{port}».get {word}).getLsbD {index}"


def paragraphs(lines):
    block = []
    for line in lines:
        if line.strip() == "":
            if block:
                yield block
                block = []
        else:
            block.append(line)
    if block:
        yield block


def entries(lines, indent):
    """The lines at `indent` spaces, each with its continuation lines."""
    entry = None
    for line in lines:
        depth = len(line) - len(line.lstrip(" "))
        if depth == indent:
            if entry is not None:
                yield entry
            entry = line.strip()
        elif depth > indent and entry is not None:
            entry += " " + line.strip()
        else:
            raise ParseError(f"unexpected indentation: {line!r}")
    if entry is not None:
        yield entry


def parse_layout(template, block):
    doc = f"/-- Where each part of `{template.kind}` starts, in the order of construction. -/"
    if block[0] != doc or block[1] != "structure Layout where":
        raise ParseError(f"layout of {template.name}: {block[:2]!r}")
    for entry in entries(block[2:], 2):
        if entry.startswith("/--"):
            if not re.fullmatch(
                rf"/-- (Where `{re.escape(template.kind)}` ends|What `"
                rf"{re.escape(template.kind)}` builds itself after `«[^»]*»`)\. -/",
                entry,
            ):
                raise ParseError(f"layout comment {entry!r}")
            continue
        m = re.fullmatch(r"(«[^»]*»|size|own\d+) : Size := (.*)", entry)
        if not m:
            raise ParseError(f"layout entry {entry!r}")
        name = m.group(1)
        name = name[1:-1] if name.startswith("«") else name
        value = m.group(2)
        m = re.fullmatch(r"⟨(\d+), (\d+)⟩", value)
        if m:
            expr = ("lit", int(m.group(1)), int(m.group(2)))
        else:
            m = re.fullmatch(r"(«[^»]*»|own\d+) \+ Segment\.«([^»]*)»\.layout\.size", value)
            if m:
                expr = ("after", m.group(1).strip("«»"), m.group(2))
            else:
                m = re.fullmatch(r"(«[^»]*»|own\d+) \+ ⟨(\d+), (\d+)⟩", value)
                if not m:
                    raise ParseError(f"layout value {value!r}")
                expr = ("plus", m.group(1).strip("«»"), int(m.group(2)), int(m.group(3)))
        if name in dict(template.layout_exprs):
            raise ParseError(f"layout part {name!r} twice in {template.name}")
        template.layout_exprs.append((name, expr))
    if template.layout_exprs[-1][0] != "size":
        raise ParseError(f"layout of {template.name} does not end with its size")


def parse_def(template, block):
    text = " ".join(line.strip() for line in block)
    self_type = re.escape(f"(s : Segment.«{template.name}» F)")
    m = re.fullmatch(rf"def «([^»]*)» {self_type} : (.*?) := (.*)", text)
    if not m:
        raise ParseError(f"definition {text[:200]!r}")
    name, type_text, body = m.groups()
    if name in template.defs or name in template.children or name in template.port:
        raise ParseError(f"name {name!r} twice in {template.name}")
    child = re.fullmatch(r"Segment\.«([^»]*)» F", type_text)
    if not child:
        item = Def(name, parse_type(type_text), parse_expr(body), body)
        template.defs[name] = item
        template.items.append(item)
        return
    if not block[-1].endswith(" }"):
        raise ParseError(f"child {name!r} of {template.name}")
    start = next(i for i, line in enumerate(block) if line.startswith("  { "))
    if block[start] != f"  {{ s.shift layout.«{name}» with":
        raise ParseError(f"child {name!r} of {template.name}: {block[start]!r}")
    block = block[:-1] + [block[-1][:-2]]
    cells, assigns = None, []
    for entry in entries(block[start + 1 :], 4):
        m = re.fullmatch(r"cells := s\.cells\.«([^»]*)»", entry)
        if m:
            cells = m.group(1)
            continue
        m = re.fullmatch(r"«([^»]*)» := (.*)", entry)
        if not m:
            raise ParseError(f"input {entry[:200]!r}")
        assigns.append((m.group(1), parse_expr(m.group(2)), m.group(2)))
    item = Child(name, child.group(1), cells, assigns)
    template.children[name] = item
    template.items.append(item)


def parse_field(template, entry):
    m = re.fullmatch(r"-- Inputs: (\d+) from slot (\d+)\.", entry)
    if m:
        template.inputs.append((int(m.group(2)), int(m.group(1))))
        return
    m = re.fullmatch(r"«([^»]*)» : s\.«([^»]*)»\.Constraints", entry)
    if m:
        if m.group(1) != m.group(2) or m.group(1) not in template.children:
            raise ParseError(f"constraints of an unknown child: {entry!r}")
        template.fields.append(Field("child", m.group(1), text=entry))
        return
    m = re.fullmatch(r"(slot|derived|slots|deriveds|addition|binding)(\d+) : (.*)", entry)
    if not m:
        raise ParseError(f"field {entry[:200]!r}")
    kind, index, text = m.group(1), int(m.group(2)), m.group(3)
    name = f"{kind}{index}"
    e = parse_expr(text)
    if kind == "binding":
        if e[0] not in ("binding", "bindslices") or e[1][0] != "cells":
            raise ParseError(f"binding {entry[:200]!r}")
        template.fields.append(Field(kind, name, index=index, rhs=e, text=text))
        return
    if e[0] != "bin" or e[1] != "=":
        raise ParseError(f"field {entry[:200]!r} is not an equation")
    left, right = e[2], e[3]
    if kind == "addition":
        if left[0] != "toNat":
            raise ParseError(f"addition {entry[:200]!r}")
        left = left[1]
        operands = []
        while right[0] == "bin" and right[1] == "+":
            operands.insert(0, right[3])
            right = right[2]
        operands.insert(0, right)
        if any(o[0] != "toNat" for o in operands) or len(operands) not in (2, 3):
            raise ParseError(f"addition {entry[:200]!r}")
        operands = [o[1] for o in operands]
    width = 1
    if kind in ("slots", "deriveds", "addition"):
        if left[0] != "asc":
            raise ParseError(f"field {entry[:200]!r} has no width")
        width, left = left[2], left[1]
    wanted = {"slot": "slot", "derived": "derived", "slots": "slots", "deriveds": "deriveds",
              "addition": "slots"}[kind]
    if left[0] != wanted:
        raise ParseError(f"field {entry[:200]!r} states something else than its name")
    part = None
    if left[1] != ("s",):
        if left[1][0] != "shift" or left[1][1] != ("s",):
            raise ParseError(f"field {entry[:200]!r}")
        part = left[1][2]
    field = Field(kind, name, index=index, width=width, part=part, text=text,
                  local=left[2])
    if kind == "addition":
        field.operands = operands
    else:
        field.rhs = right
    template.fields.append(field)


def parse_template(block_lines):
    m = HEADER.fullmatch(block_lines[0])
    if not m:
        raise ParseError(f"template header {block_lines[0]!r}")
    blocks = list(paragraphs(block_lines))
    head = blocks[0]
    m2 = re.fullmatch(r"structure Segment\.«([^»]*)» \(F : Type\) extends Witness( where)?",
                      head[1])
    if not m2:
        raise ParseError(f"structure line {head[1]!r}")
    template = Template(m2.group(1))
    template.kind = m.group(1)
    template.n_slots, template.n_derived, template.places = (int(m.group(i)) for i in (2, 3, 4))
    if template.name != template.kind and not re.fullmatch(
        re.escape(template.kind) + r" #\d+", template.name
    ):
        raise ParseError(f"template {template.name!r} of kind {template.kind!r}")
    unnamed = False
    for entry in entries(head[2:], 2):
        if entry == "/-- The cells of the arithmetic circuit that the segment binds. -/":
            continue
        if entry == "/-- Bits that the circuit does not name here. -/":
            unnamed = True
            continue
        if entry.startswith("cells : "):
            if entry != f"cells : {CELLS_TYPE}«{template.name}» F":
                raise ParseError(f"cells {entry!r}")
            template.cells = template.name
            continue
        pm = re.fullmatch(r"«([^»]*)» : (.*)", entry)
        if not pm:
            raise ParseError(f"input {entry!r}")
        type_ = parse_type(pm.group(2))
        port = Port(pm.group(1), type_ if isinstance(type_, int) else type_[1],
                    None if isinstance(type_, int) else type_[2], unnamed)
        unnamed = False
        if port.name in template.port:
            raise ParseError(f"input {port.name!r} twice")
        template.ports.append(port)
        template.port[port.name] = port
    if bool(m2.group(2)) != bool(template.ports or template.cells):
        raise ParseError(f"structure line {head[1]!r}")
    if blocks[1] != [f"namespace Segment.«{template.name}»"]:
        raise ParseError(f"namespace of {template.name}: {blocks[1]!r}")
    parse_layout(template, blocks[2])
    if blocks[3] != ["def layout : Layout := {}"]:
        raise ParseError(f"layout of {template.name}: {blocks[3]!r}")
    at = 4
    while blocks[at][0].startswith("def "):
        parse_def(template, blocks[at])
        at += 1
    constraints = blocks[at]
    if constraints[0] != f"/-- What `{template.kind}` states of its witness. -/" or (
        constraints[1] != f"structure Constraints (s : Segment.«{template.name}» F) : Prop where"
    ):
        raise ParseError(f"constraints of {template.name}: {constraints[:2]!r}")
    for entry in entries(constraints[2:], 2):
        parse_field(template, entry)
    if blocks[at + 1 :] != [[f"end Segment.«{template.name}»"]]:
        raise ParseError(f"end of {template.name}: {blocks[at + 1:]!r}")
    return template


PREAMBLE = """\
-- Generated by `cargo run --features recovery-circuit --example transcribe_recovery_circuit`.
-- Do not edit: regenerate it, and see `lean/README.md`.

module

public import Halo2.Proofs.BinaryPrelude
public import Orchard.Circuit.IronwoodRecovery.Arithmetic

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery.Binary
open Halo2 Halo2.Binary

/-- The modulus of the field of the arithmetic circuit. -/
def modulus : Nat := 0xMODULUS

variable {F : Type} [NatCast F]

"""

POSTAMBLE = """\
/-- The binary circuit, of the bit in each slot, the bit of each derived form, and the cells of
the arithmetic circuit that it binds. -/
def Circuit (slot derived : Nat → Bool)
    (cells : Orchard.Circuit.IronwoodRecovery.Arithmetic.Circuit.BinaryBound.«circuit» F) : Prop :=
  Segment.«circuit».Constraints { slot, derived, cells }

end Orchard.Circuit.IronwoodRecovery.Binary
"""


def parse_module(source):
    """The templates of the transcription, by name, in its order."""
    m = re.compile(re.escape(PREAMBLE).replace("0xMODULUS", "0x[0-9a-f]+")).match(source)
    if not m:
        raise ParseError("the module does not start as a binary transcription does")
    if not source.endswith(POSTAMBLE):
        raise ParseError("the module does not end as a binary transcription does")
    body = source[m.end() : len(source) - len(POSTAMBLE)]
    lines = body.split("\n")
    starts = [i for i, line in enumerate(lines) if HEADER.fullmatch(line)]
    if not starts or starts[0] != 0:
        raise ParseError(f"unexpected line {lines[0]!r}")
    templates = {}
    for start, end in zip(starts, starts[1:] + [len(lines)]):
        template = parse_template(lines[start:end])
        if template.name in templates:
            raise ParseError(f"template {template.name!r} twice")
        templates[template.name] = template
    return templates


def resolve_layouts(templates):
    for template in templates.values():
        for name, expr in template.layout_exprs:
            if expr[0] == "lit":
                at = (expr[1], expr[2])
            else:
                if expr[1] not in template.layout:
                    raise ParseError(f"layout of {template.name}: {expr[1]!r} is not yet known")
                before = template.layout[expr[1]]
                if expr[0] == "plus":
                    at = (before[0] + expr[2], before[1] + expr[3])
                else:
                    if expr[2] not in templates or "size" not in templates[expr[2]].layout:
                        raise ParseError(f"layout of {template.name}: {expr[2]!r} is not known")
                    if expr[1] not in template.children or (
                        template.children[expr[1]].template != expr[2]
                    ):
                        raise ParseError(f"layout of {template.name}: {expr[1]!r} is not "
                                         f"the child {expr[2]!r}")
                    size = templates[expr[2]].layout["size"]
                    at = (before[0] + size[0], before[1] + size[1])
            template.layout[name] = at
        if template.layout["size"] != (template.n_slots, template.n_derived):
            raise ParseError(f"the layout of {template.name} does not end at its size")
        for child in template.children.values():
            if child.name not in template.layout:
                raise ParseError(f"the child {child.name!r} of {template.name} has no part")
            sub = templates.get(child.template)
            if sub is None:
                raise ParseError(f"unknown template {child.template!r}")
            if [a[0] for a in child.assigns] != [p.name for p in sub.ports]:
                raise ParseError(f"the child {child.name!r} of {template.name} is not given "
                                 f"the inputs of {child.template!r}")
            if (child.cells is not None) != (sub.cells is not None):
                raise ParseError(f"cells of the child {child.name!r} of {template.name}")
        for field in template.fields:
            if field.kind in ("slot", "slots", "addition", "derived", "deriveds"):
                base = template.layout[field.part] if field.part else (0, 0)
                derived = field.kind in ("derived", "deriveds")
                if field.index != base[1 if derived else 0] + field.local:
                    raise ParseError(f"{field.name} of {template.name} is not where its "
                                     "name says")
                where = template.derived_field if derived else template.slot_field
                for i in range(field.width):
                    if field.index + i in where:
                        raise ParseError(f"{field.name} of {template.name} states what "
                                         "another field states")
                    where[field.index + i] = (field, i)


# ---------------------------------------------------------------------------
# Evaluation.
# ---------------------------------------------------------------------------


def const_bits(value, n):
    if value >> n:
        raise ParseError(f"constant {value:#x} does not fit {n} bits")
    return tuple(ONE if value >> i & 1 else ZERO for i in range(n))


class NeedWidth(Exception):
    """The width of a run of slots is not known from the context."""


class Instance:
    """A template at one place: where its slots start, and what its inputs are.

    The value of a word is a tuple of bits, least significant first; the value of a
    vector of words is a list of words.
    """

    def __init__(self, model, template, slots, derived, ports, path):
        self.model = model
        self.template = template
        self.slots = slots
        self.derived = derived
        self.ports = ports
        self.path = path
        self._values = {}
        self._children = {}

    def child(self, name):
        if name not in self._children:
            child = self.template.children[name]
            sub = self.model.templates[child.template]
            at = self.template.layout[name]
            ports = {}
            for port, expr, _ in child.assigns:
                ports[port] = self.eval(expr, sub.port[port].type)
            self._children[name] = Instance(
                self.model, sub, self.slots + at[0], self.derived + at[1], ports,
                self.path + (name,))
        return self._children[name]

    def lookup(self, name):
        """A port or a defined name of the template, as a value, or a child."""
        if name in self.ports:
            return self.ports[name]
        if name in self.template.children:
            return self.child(name)
        if name not in self._values:
            item = self.template.defs.get(name)
            if item is None:
                raise ParseError(f"{self.template.name} has no {name!r}")
            self._values[name] = self.eval(item.expr, item.type)
        return self._values[name]

    def base(self, e):
        """Where the slots and the derived forms that `e` reads from start."""
        if e == ("s",):
            return self.slots, self.derived
        if e[0] == "shift" and e[1] == ("s",):
            at = self.template.layout[e[2]]
            return self.slots + at[0], self.derived + at[1]
        raise ParseError(f"slots of {e!r}")

    def eval(self, e, want=None):
        """The value of `e`, of the type `want` if that is given: a number of bits,
        `("vec", width, count)`, or `"bool"`."""
        value = self._eval(e, want)
        if want is None:
            return value
        if want == "bool":
            ok = isinstance(value, frozenset)
        elif isinstance(want, int):
            ok = isinstance(value, tuple) and len(value) == want
        else:
            ok = (isinstance(value, list) and len(value) == want[2]
                  and all(len(word) == want[1] for word in value))
        if not ok:
            raise ParseError(f"{e!r} is not of the type {want!r} in {self.template.name}")
        return value

    def _eval(self, e, want):
        kind = e[0]
        if kind == "field":
            names = []
            while e[0] == "field":
                names.append(e[2])
                e = e[1]
            if e != ("s",):
                raise ParseError(f"field of {e!r}")
            at = self
            for name in reversed(names):
                if not isinstance(at, Instance):
                    raise ParseError(f"{names!r} reads a field of a word")
                at = at.lookup(name)
            if isinstance(at, Instance):
                raise ParseError(f"{names!r} is a segment")
            return at
        if kind in ("slots", "deriveds"):
            if not isinstance(want, int):
                raise NeedWidth()
            slots, derived = self.base(e[1])
            if kind == "slots":
                return tuple(frozenset((2 * (slots + e[2] + i),)) for i in range(want))
            return tuple(frozenset((2 * (derived + e[2] + i) + 1,)) for i in range(want))
        if kind in ("slot", "derived"):
            slots, derived = self.base(e[1])
            if kind == "slot":
                return frozenset((2 * (slots + e[2]),))
            return frozenset((2 * (derived + e[2]) + 1,))
        if kind == "const":
            return const_bits(e[1], e[2])
        if kind == "bool":
            return ONE if e[1] else ZERO
        if kind == "asc":
            return self.eval(e[1], e[2])
        if kind == "extract":
            word = self.eval(e[1])
            if not isinstance(word, tuple) or e[2] + e[3] > len(word):
                raise ParseError(f"{e!r} reads past its word")
            return word[e[2] : e[2] + e[3]]
        if kind == "getbit":
            word = self.eval(e[1])
            if not isinstance(word, tuple) or e[2] >= len(word):
                raise ParseError(f"{e!r} reads past its word")
            return word[e[2]]
        if kind == "get":
            vector = self.eval(e[1])
            if not isinstance(vector, list) or e[2] >= len(vector):
                raise ParseError(f"{e!r} reads past its vector")
            return vector[e[2]]
        if kind == "rot":
            word = self.eval(e[1], want if isinstance(want, int) else None)
            n = len(word)
            return tuple(word[(i + e[2]) % n] for i in range(n))
        if kind == "bin":
            op = e[1]
            if op == "^^^":
                terms = []
                while e[0] == "bin" and e[1] == "^^^":
                    terms.append(e[3])
                    e = e[2]
                terms.append(e)
                width = want if isinstance(want, int) else None
                values, late = [], []
                for term in terms:
                    try:
                        values.append(self.eval(term, width))
                        width = len(values[-1])
                    except NeedWidth:
                        late.append(term)
                if late and width is None:
                    raise NeedWidth()
                values += [self.eval(term, width) for term in late]
                if any(not isinstance(v, tuple) or len(v) != width for v in values):
                    raise ParseError(f"`^^^` of words of different widths in {terms!r}")
                out = values[0]
                for v in values[1:]:
                    out = tuple(a ^ b for a, b in zip(out, v))
                return out
            if op == "^^":
                return self.eval(e[2], "bool") ^ self.eval(e[3], "bool")
            if op == "+++":
                low = self.eval(e[2])
                high = self.eval(e[3])
                if not isinstance(low, tuple) or not isinstance(high, tuple):
                    raise ParseError(f"`+++` of {e!r}")
                return low + high
            raise ParseError(f"{op!r} where a sum of bits is expected, in "
                             f"{self.template.name}")
        if kind == "vec":
            width = want[1] if isinstance(want, tuple) else None
            return [self.eval(word, width) for word in e[1]]
        if kind == "words":
            if not isinstance(want, tuple):
                raise NeedWidth()
            width, count = want[1], want[2]
            bits = self.eval(e[1], width * count)
            return [bits[width * i : width * (i + 1)] for i in range(count)]
        if kind == "unwords":
            vector = self.eval(e[1])
            if not isinstance(vector, list):
                raise ParseError(f"`unwords` of {e!r}")
            return tuple(bit for word in vector for bit in word)
        if kind == "fill":
            return (self.eval(e[2], "bool"),) * e[1]
        if kind == "oflist":
            return tuple(self.eval(bit, "bool") for bit in e[1])
        raise ParseError(f"{kind!r} where a sum of bits is expected, in {self.template.name}")

    def gate(self, field):
        """What each slot of a gate is stated to be: `("aff", bit)`,
        `("maj", l, x, y)` for the majority of three bits, or `("and", x, y)`."""
        e, n = field.rhs, field.width
        if field.kind == "slot":
            if e[0] == "bmaj":
                return [("maj",) + tuple(self.eval(x, "bool") for x in e[1:])]
            if e[0] == "bin" and e[1] == "&&":
                return [("and", self.eval(e[2], "bool"), self.eval(e[3], "bool"))]
            return [("aff", self.eval(e, "bool"))]
        if e[0] == "maj":
            x, y, z = (self.eval(x, n) for x in e[1:])
            return [("maj", x[i], y[i], z[i]) for i in range(n)]
        if e[0] == "bin" and e[1] == "&&&":
            x, y = self.eval(e[2], n), self.eval(e[3], n)
            return [("and", x[i], y[i]) for i in range(n)]
        return [("aff", bit) for bit in self.eval(e, n)]

    def forms(self, field):
        """The bits that derived forms are stated to be."""
        if field.kind == "derived":
            return [self.eval(field.rhs, "bool")]
        return list(self.eval(field.rhs, field.width))

    def operands(self, field):
        """The words that an addition adds."""
        return [self.eval(o, field.width - len(field.operands) + 1) for o in field.operands]

    def port_forms(self):
        """The bits of the inputs, in the order of `Template.port_bits`."""
        out = []
        for port in self.template.ports:
            value = self.ports[port.name]
            if port.count:
                for word in value:
                    out.extend(word)
            else:
                out.extend(value)
        return out


def anf(gate):
    """The algebraic normal form of what a gate states: a set of monomials, each a set
    of atoms other than the constant."""
    def product(x, y):
        out = set()
        for a in x:
            for b in y:
                m = frozenset(t for t in (a, b) if t != ONE_ATOM)
                out ^= {m}
        return out

    def lift(x):
        return {frozenset(t for t in (a,) if t != ONE_ATOM) for a in x}

    if gate[0] == "aff":
        return frozenset(lift(gate[1]))
    if gate[0] == "and":
        return frozenset(product(gate[1], gate[2]))
    _, l, x, y = gate
    return frozenset(product(l, x) ^ product(l, y) ^ product(x, y))


def atoms_of(gate):
    out = set()
    for form in gate[1:]:
        out |= form
    out.discard(ONE_ATOM)
    return out


# ---------------------------------------------------------------------------
# Relations among the inputs of a template.
# ---------------------------------------------------------------------------


class RelField:
    """A field of the `Rel` of a template: one statement about the bits of its inputs.

    `kind` is
    - `"word"`: the word `word` of the input `port` is the constant `value`;
    - `"alias"`: the word is the word `other = (port, word)` of the inputs, bit by bit;
    - `"run"`: the `length` bits from bit `start` of the word are the constant `value`;
    - `"bit"`: bit `start` of the word is the form that `Relations.solved` gives.

    `name` is the name of the field, `statement` its Lean type, and `bits` the indices
    (in `Template.port_bits`) of the dependent bits that it states.
    """

    def __init__(self, kind, name, port, word, bits, statement, start=None, length=None,
                 value=None, other=None):
        self.kind = kind
        self.name = name
        self.port = port
        self.word = word
        self.bits = bits
        self.statement = statement
        self.start = start
        self.length = length
        self.value = value
        self.other = other


class Relations:
    """The affine relations among the bits of the inputs of a template that hold at
    every place where the circuit uses it, in solved form.

    `solved` maps the index (in `Template.port_bits`) of each dependent bit to the form
    that it equals, over the atoms (`Template.bit_atom`) of free bits and the constant.
    Every affine relation that holds at every place follows from these.

    `fields` states them as the fields of the structure `Rel` (`RelField`), a whole
    word or a run of bits at a time where they say that the bits are constants or the
    bits of another word, and bit by bit otherwise.
    """

    def __init__(self, template, solved):
        self.template = template
        self.solved = solved
        self._fields = None
        self._by_bit = None
        self._first = {}
        at = 0
        for port in template.ports:
            for word in range(port.count) if port.count else [None]:
                self._first[(port.name, word)] = at
                at += port.width

    def __len__(self):
        return len(self.solved)

    def reduce(self, form):
        """`form`, of the template alone, with each dependent bit replaced."""
        out = form
        for atom in form:
            if atom <= -2:
                rhs = self.solved.get(-2 - atom)
                if rhs is not None:
                    out = out ^ frozenset((atom,)) ^ rhs
        return out

    def first_bit(self, port, word=None):
        """The index of bit 0 of a word of the inputs."""
        return self._first[(port, word)]

    def word_term(self, port, word, s="s"):
        return f"{s}.«{port}»" if word is None else f"{s}.«{port}».get {word}"

    @property
    def fields(self):
        if self._fields is None:
            self._fields = self._make_fields()
            names = [field.name for field in self._fields]
            if len(set(names)) != len(names):
                raise ReadingError(f"{self.template.name}: two relations of one name")
            self._by_bit = {}
            for field in self._fields:
                for bit in field.bits:
                    self._by_bit[bit] = field
            if set(self._by_bit) != set(self.solved):
                raise ReadingError(f"{self.template.name}: a relation that no field states")
        return self._fields

    def _make_fields(self):
        template = self.template
        fields = []
        for port in template.ports:
            for word in range(port.count) if port.count else [None]:
                first = self._first[(port.name, word)]
                width = port.width
                dependent = [i for i in range(width) if first + i in self.solved]
                if not dependent:
                    continue
                base = re.sub(r"[^A-Za-z0-9]", "_", port.name)
                if word is not None:
                    base += f"_{word}"
                term = self.word_term(port.name, word)
                atomic = term if word is None else f"({term})"
                constant = {i: constant_of(self.solved[first + i]) for i in dependent}
                indices = [first + i for i in range(width)]
                if len(dependent) == width and all(c is not None for c in constant.values()):
                    value = sum(int(constant[i]) << i for i in range(width))
                    fields.append(RelField(
                        "word", base, port.name, word, indices,
                        f"{term} = {value:#x}#{width}", start=0, length=width, value=value))
                    continue
                other = self._alias(first, width) if len(dependent) == width else None
                if other is not None:
                    fields.append(RelField(
                        "alias", base, port.name, word, indices,
                        f"{term} = {self.word_term(*other)}", other=other))
                    continue
                i = 0
                while i < len(dependent):
                    start = dependent[i]
                    if constant[start] is None:
                        fields.append(RelField(
                            "bit", f"{base}_{start}", port.name, word, [first + start],
                            self.statement(first + start), start=start, length=1))
                        i += 1
                        continue
                    j = i
                    while (j + 1 < len(dependent) and dependent[j + 1] == dependent[j] + 1
                           and constant[dependent[j + 1]] is not None):
                        j += 1
                    length = j - i + 1
                    if length == 1:
                        fields.append(RelField(
                            "bit", f"{base}_{start}", port.name, word, [first + start],
                            self.statement(first + start), start=start, length=1))
                    else:
                        value = sum(int(constant[start + k]) << k for k in range(length))
                        fields.append(RelField(
                            "run", f"{base}_{start}_{length}", port.name, word,
                            [first + start + k for k in range(length)],
                            f"{atomic}.extractLsb' {start} {length} = {value:#x}#{length}",
                            start=start, length=length, value=value))
                    i = j + 1
        return fields

    def _alias(self, first, width):
        """The word of the inputs that the dependent word at `first` is, bit by bit."""
        found = None
        for i in range(width):
            rhs = self.solved[first + i]
            if len(rhs) != 1 or min(rhs) > -2:
                return None
            port, word, bit = self.template.atom_bit(min(rhs))
            if bit != i or (found is not None and found != (port, word)):
                return None
            found = (port, word)
        if self.template.port[found[0]].width != width:
            return None
        return found

    def field_of(self, index):
        """The field that states the relation of a dependent bit."""
        self.fields
        return self._by_bit[index]

    def fact(self, index, r="r"):
        """The Lean term of the relation of a dependent bit, as `binary_bits` takes it:
        the field, or the bit of a run that it states."""
        field = self.field_of(index)
        if field.kind == "run":
            bit = index - self._first[(field.port, field.word)]
            return f"getLsbD_of_extractLsb' {r}.{field.name} {bit}"
        return f"{r}.{field.name}"

    def word_field(self, port, word=None):
        """The field that states that a word of the inputs is a constant or another
        word, or `None`."""
        field = self._by_bit.get(self._first[(port, word)]) if self.fields else None
        return field if field is not None and field.kind in ("word", "alias") else None

    def statement(self, index, s="s"):
        """The Lean equation of the relation of a dependent bit."""
        template = self.template
        rhs = self.solved[index]
        terms = ["true"] if ONE_ATOM in rhs else []
        terms += [template.bit_term(template.atom_bit(a), s)
                  for a in sorted(rhs - ONE, reverse=True)]
        if not terms:
            right = "false"
        elif len(terms) == 1:
            right = terms[0]
        else:
            right = "(" + " ^^ ".join(terms) + ")"
        return f"{template.bit_term(template.port_bits()[index], s)} = {right}"


def kernel(order, forms_of):
    """The affine relations among vectors: `order` lists the indices of the vectors,
    those that should be free first, and `forms_of(i)` is vector `i` as a set. Returns
    `dependent index -> set of earlier independent indices`, where the index `None`
    stands for the constant."""
    pivots = {}  # atom -> (form, combination)
    relations = {}

    def reduce(form, combination):
        while form:
            pivot = max(form)
            if pivot not in pivots:
                return form, combination, pivot
            row, row_combination = pivots[pivot]
            form = form ^ row
            combination = combination ^ row_combination
        return form, combination, None

    for index in [None] + list(order):
        form = forms_of(index)
        form, combination, pivot = reduce(form, frozenset((index,)))
        if pivot is None:
            relations[index] = combination - {index}
        else:
            pivots[pivot] = (form, combination)
    assert None not in relations
    return relations


# ---------------------------------------------------------------------------
# What the adders compute.
# ---------------------------------------------------------------------------


class Operand:
    """A word that an adder adds: the input `port`, or the constant `value` that the
    builder folded into the gates."""

    def __init__(self, width, port=None, value=None):
        self.width = width
        self.port = port
        self.value = value

    def lean(self, s="s"):
        if self.port is not None:
            return f"{s}.«{self.port}»"
        return f"{self.value:#x}#{self.width}"

    def bit_term(self, i, s="s"):
        """The Lean term of bit `i`, as the bit lemmas leave it."""
        if self.port is not None:
            return f"{s}.«{self.port}».getLsbD {i}"
        return "true" if self.value >> i & 1 else "false"

    def bits(self, instance):
        """The bits of the word where `instance` is."""
        if self.port is not None:
            return instance.ports[self.port]
        return const_bits(self.value, self.width)


def constant_of(form):
    """Whether a bit is a constant: `True`, `False`, or `None` if it is not."""
    if form == ZERO:
        return False
    if form == ONE:
        return True
    return None


def folded_carry(l, x, y):
    """What the builder makes the majority of three bits when it need not build a gate:
    the bit, or `None` if it builds one. The builder states the majority as
    `l + (l + x) * (l + y)`, and builds no gate for a product with a constant factor, of
    a form with itself, or of a form with its complement."""
    left, right = l ^ x, l ^ y
    constant = constant_of(left)
    if constant is not None:
        return y if constant else l
    constant = constant_of(right)
    if constant is not None:
        return x if constant else l
    if left == right:
        return x
    if left == right ^ ONE:
        return l
    return None


def word_value(bits):
    value = 0
    for i, bit in enumerate(bits):
        constant = constant_of(bit)
        assert constant is not None
        value |= int(constant) << i
    return value


def reduced_gate(relations, gate):
    return (gate[0],) + tuple(relations.reduce(form) for form in gate[1:])


class AddReading:
    """What a template `add` states: `sum = x + y`, by a ripple of carries.

    - `x`, `y`: the `Operand`s.
    - `carry[i]`: the carry into bit `i`, a form of the template alone: `ZERO`, `ONE`,
      one slot of the template, or what the builder folded the carry to, over the free
      bits of the inputs.
    - `carry_slot[i]`: the slot that holds the carry into bit `i`, or `None` if the
      builder folded it. `Template.slot_field` says which field states the slot.
    - `sum_derived[i]`: the derived form that is bit `i` of the sum, or `None` if the
      sum bit is not a derived form of the template. `Template.derived_field` says
      which field states the form.
    - `sum[i]`: bit `i` of the sum as the template defines it, not reduced.
    """

    def __init__(self, template, x, y):
        self.template = template
        self.width = x.width
        self.x = x
        self.y = y
        self.carry = []
        self.carry_slot = []
        self.sum_derived = []
        self.sum = []


def read_add(model, name):
    """Reads the template `add` named `name` as an adder, and checks the reading where
    the template is alone, under its relations, and at every place where the circuit
    uses it, against what the builder builds there."""
    template = model.templates[name]

    def fail(what):
        raise ReadingError(f"{name}: {what}")

    if template.kind != "add":
        fail("not an `add`")
    if template.children or set(template.defs) != {"sum"}:
        fail("an `add` defines its sum and nothing else")
    if not set(template.port) <= {"a", "b"} or not template.port:
        fail(f"unexpected inputs {sorted(template.port)}")
    width = template.defs["sum"].type
    if not isinstance(width, int) or any(p.type != width for p in template.ports):
        fail("the sum and the inputs are not words of one width")
    relations = model.relations(name)
    local = model.local(name)
    reduce = relations.reduce
    sum_bits = local.lookup("sum")
    if set(template.port) != {"a", "b"} and len(relations):
        fail("relations on the input of an adder with a folded operand")
    gates, forms = {}, {}
    for field in template.fields:
        if field.kind in ("slot", "slots"):
            for i, gate in enumerate(local.gate(field)):
                gates[field.index + i] = reduced_gate(relations, gate)
        elif field.kind in ("derived", "deriveds"):
            for i, form in enumerate(local.forms(field)):
                forms[field.index + i] = reduce(form)
        else:
            fail(f"unexpected field {field.name}")
    if template.inputs or len(gates) != template.n_slots or len(forms) != template.n_derived:
        fail("the gates and the derived forms are not all of the slots and forms")

    # The operands: an input, or the constant that makes each sum bit what it is.
    words = {}
    for port in ("a", "b"):
        if port in template.port:
            words[port] = [reduce(bit) for bit in local.ports[port]]
    reading = _ripple(template, relations, gates, forms, words, sum_bits, width, fail)
    _check_add_sites(model, template, reading, fail)
    return reading


def _ripple(template, relations, gates, forms, words, sum_bits, width, fail):
    reduce = relations.reduce

    def expanded(bit):
        if len(bit) == 1 and min(bit) >= 0 and min(bit) & 1:
            return forms[min(bit) >> 1]
        return reduce(bit)

    value = {port: 0 for port in ("a", "b") if port not in words}
    reading = AddReading(
        template,
        Operand(width, port="a") if "a" in words else Operand(width, value=0),
        Operand(width, port="b") if "b" in words else Operand(width, value=0))
    carry, next_slot, next_derived = ZERO, 0, 0
    slot = None
    for i in range(width):
        total = expanded(sum_bits[i])
        bits = {}
        for port in ("a", "b"):
            if port in words:
                bits[port] = words[port][i]
        for port in value:
            other = bits["b" if port == "a" else "a"]
            bit = total ^ other ^ carry
            if constant_of(bit) is None:
                fail(f"bit {i} of the folded operand `{port}` is not a constant")
            bits[port] = bit
            value[port] |= int(constant_of(bit)) << i
        x, y = bits["a"], bits["b"]
        reading.carry.append(carry)
        reading.carry_slot.append(slot)
        reading.sum.append(sum_bits[i])
        expected = x ^ y ^ carry
        bit = sum_bits[i]
        if len(bit) == 1 and min(bit) >= 0 and min(bit) & 1:
            if min(bit) >> 1 != next_derived:
                fail(f"bit {i} of the sum is not the next derived form")
            if forms[next_derived] != expected:
                fail(f"derived form {next_derived} is not bit {i} of the sum")
            reading.sum_derived.append(next_derived)
            next_derived += 1
        else:
            if reduce(bit) != expected:
                fail(f"bit {i} of the sum is not the sum of the bits and the carry")
            reading.sum_derived.append(None)
        if i + 1 < width:
            folded = folded_carry(carry, x, y)
            if folded is not None:
                carry, slot = folded, None
            else:
                if next_slot not in gates:
                    fail(f"no slot for the carry out of bit {i}")
                if anf(gates[next_slot]) != anf(("maj", carry, x, y)):
                    fail(f"slot {next_slot} is not the carry out of bit {i}")
                carry, slot = frozenset((2 * next_slot,)), next_slot
                next_slot += 1
    if next_slot != template.n_slots or next_derived != template.n_derived:
        fail("the adder does not use every slot and derived form")
    for port, constant in value.items():
        operand = Operand(width, value=constant)
        if port == "a":
            reading.x = operand
        else:
            reading.y = operand
    return reading


def site_statements(site):
    """What the template of `site` states there of each slot that it builds itself
    with a gate (`Instance.gate`) and of each of its own derived forms."""
    gates, forms = {}, {}
    for field in site.template.fields:
        if field.kind in ("slot", "slots"):
            for i, gate in enumerate(site.gate(field)):
                gates[field.index + i] = gate
        elif field.kind in ("derived", "deriveds"):
            for i, form in enumerate(site.forms(field)):
                forms[field.index + i] = form
    return gates, forms


def _check_add_sites(model, template, reading, fail):
    """Builds the adder at every place as the builder does, from the bits that the
    template is given there, and compares what the template states there."""
    width = reading.width
    for site in model.sites[template.name]:
        x, y = reading.x.bits(site), reading.y.bits(site)
        sum_bits = site.lookup("sum")
        carry, next_slot, next_derived = ZERO, 0, 0
        stated_gates, stated_forms = site_statements(site)
        for i in range(width):
            total = x[i] ^ y[i] ^ carry
            # The carry is built before the sum bit is derived.
            if i + 1 < width:
                folded = folded_carry(carry, x[i], y[i])
                if folded is not None:
                    carry = folded
                else:
                    if anf(stated_gates[next_slot]) != anf(("maj", carry, x[i], y[i])):
                        fail(f"slot {next_slot} at {site.path} is not the gate that the "
                             "builder builds")
                    carry = frozenset((2 * (site.slots + next_slot),))
                    next_slot += 1
            if len(total - ONE) >= 2:
                if stated_forms[next_derived] != total:
                    fail(f"derived form {next_derived} at {site.path} is not the form "
                         "that the builder derives")
                total = frozenset((2 * (site.derived + next_derived) + 1,))
                next_derived += 1
            if sum_bits[i] != total:
                fail(f"bit {i} of the sum at {site.path} is not the wire of the builder")
        if next_slot != template.n_slots or next_derived != template.n_derived:
            fail(f"the builder does not use every slot and form at {site.path}")


class AddThreeReading:
    """What a template `add three` states: `sum = addends[0] + addends[1] + addends[2]`.

    `addends` are the `Operand`s of the statement. `shape` is `"addition"` or
    `"carry-save"`.

    With an addition (`field`), `stated[k]` is the expression of addend `k` in the
    constraint, as text, and `stated_expr[k]` its tree; bit by bit, under the relations
    and with each copy slot of the template replaced by what its gate states, it is
    `addends[k]`. `copies` maps each slot of the template that copies a bit to the form
    of the template alone that it copies. `defined[name]` is the `Operand` that the
    defined name `addend[k]` equals. `elsewhere[k]` is the input that addend `k` is at
    every place, bit by bit, through copy slots of earlier segments, when the template
    reads the copies as an unnamed input (then `addends[k]` is that unnamed input); it
    is `None` otherwise.

    Without one, the template is a carry-save adder: `parity` is the sum of the three
    words bit by bit, `majority[i + 1]` is the bit that at least two of the bits `i`
    are, and the child `child` (the `AddReading` `add`) adds the two.
    `majority_slot[i]` is the slot that holds bit `i` of `majority`, or `None` if the
    builder folded it; `majority[i]` is the bit as a form of the template alone, over
    its slots and the free bits. `ambiguous` says that two addends are constants that
    the template determines only up to exchanging their bits: the statement takes the
    bits that differ from the first. `top_free` says that the top bits of the two
    constants are equal and that the template does not say which bit they are: the
    statement takes zero, and the sum is the same with one.
    """

    def __init__(self, template, shape, width):
        self.template = template
        self.shape = shape
        self.width = width
        self.addends = []
        self.field = None
        self.stated = []
        self.stated_expr = []
        self.copies = {}
        self.defined = {}
        self.elsewhere = [None, None, None]
        self.child = None
        self.add = None
        self.majority = []
        self.majority_slot = []
        self.ambiguous = False
        self.top_free = False


def read_add_three(model, name):
    """Reads the template `add three` named `name`, and checks the reading where the
    template is alone, under its relations, and at every place where the circuit uses
    it, against what the builder builds there."""
    template = model.templates[name]

    def fail(what):
        raise ReadingError(f"{name}: {what}")

    if template.kind != "add three":
        fail("not an `add three`")
    if "sum" not in template.defs or not isinstance(template.defs["sum"].type, int):
        fail("no sum")
    width = template.defs["sum"].type
    if any(p.type != width for p in template.ports) or template.inputs:
        fail("the inputs are not words of the width of the sum")
    additions = [f for f in template.fields if f.kind == "addition"]
    if additions:
        return _read_addition(model, template, additions, width, fail)
    return _read_carry_save(model, template, width, fail)


def _read_addition(model, template, additions, width, fail):
    name = template.name
    relations = model.relations(name)
    reduce = relations.reduce
    local = model.local(name)
    reading = AddThreeReading(template, "addition", width)
    if len(additions) != 1 or len(additions[0].operands) != 3 or template.children:
        fail("more than one addition of three words")
    field = reading.field = additions[0]
    if field.width != width + 2 or field.index + field.width != template.n_slots:
        fail("the addition is not the last slots of the template")
    if template.n_derived or template.defs["sum"].expr != ("slots", ("s",), field.index):
        fail("the sum is not the slots of the addition")
    for other in template.fields:
        if other is field:
            continue
        if other.kind not in ("slot", "slots"):
            fail(f"unexpected field {other.name}")
        for i, gate in enumerate(local.gate(other)):
            if gate[0] != "aff":
                fail(f"{other.name} is not a copy")
            reading.copies[other.index + i] = gate[1]
    if len(reading.copies) != field.index:
        fail("slots before the addition that are not copies")

    def semantic(bit):
        """The bit with each copy slot replaced by what it copies, reduced."""
        out = ZERO
        for atom in bit:
            if atom >= 0 and not atom & 1 and atom >> 1 in reading.copies:
                out ^= reading.copies[atom >> 1]
            else:
                out ^= frozenset((atom,))
        return reduce(out)

    words = [[semantic(bit) for bit in word] for word in local.operands(field)]
    given = {p.name: [reduce(bit) for bit in local.ports[p.name]] for p in template.ports}
    for k, word in enumerate(words):
        if all(constant_of(bit) is not None for bit in word):
            operand = Operand(width, value=word_value(word))
        else:
            preferred = "abc"[k]
            names = [preferred] + [p.name for p in template.ports if p.name != preferred]
            found = [n for n in names if n in given and given[n] == word]
            if not found:
                fail(f"addend {k} of the addition is not an input")
            operand = Operand(width, port=found[0])
        reading.addends.append(operand)
        reading.stated.append(_operand_text(field, k))
        reading.stated_expr.append(field.operands[k])
    for item in template.defs.values():
        if item.name == "sum":
            continue
        m = re.fullmatch(r"addend\[(\d)\]", item.name)
        if not m or item.type != width:
            fail(f"unexpected definition {item.name}")
        word = [semantic(bit) for bit in local.lookup(item.name)]
        addend = reading.addends[int(m.group(1))]
        expected = (given[addend.port] if addend.port
                    else list(const_bits(addend.value, width)))
        if word != expected:
            fail(f"{item.name} is not addend {m.group(1)} of the addition")
        reading.defined[item.name] = addend
    # At every place: each bit of each addend is the bit that the builder adds for the
    # word that the gadget is given, through the copy that the builder made of it.
    copied = model.copied_bits()
    named = {}
    for k, addend in enumerate(reading.addends):
        if addend.port is not None and template.port[addend.port].name != "abc"[k]:
            # The copies of an earlier segment, read as an input of their own.
            if "abc"[k] not in template.port:
                fail(f"addend {k} is the input {addend.port}, and there is no "
                     f"`{'abc'[k]}` that it copies")
            named[k] = "abc"[k]
            reading.elsewhere[k] = "abc"[k]
    for site in model.sites[name]:
        stated = site.operands(field)
        for k, addend in enumerate(reading.addends):
            word = site.ports[named[k]] if k in named else addend.bits(site)
            for i in range(width):
                wire, bit = word[i], stated[k][i]
                wires = wire - ONE
                if not wires or (len(wires) == 1 and not min(wires) & 1):
                    if bit != wire:
                        fail(f"bit {i} of addend {k} at {site.path} is not the bit of "
                             "the input")
                elif len(bit) != 1 or min(bit) & 1 or copied.get(min(bit) >> 1) != wire:
                    fail(f"bit {i} of addend {k} at {site.path} is not a copy of the bit "
                         "of the input")
    return reading


def _operand_text(field, k):
    """The text of addend `k` of an addition, as the transcription writes it."""
    text = field.text.split(" = ", 1)[1]
    parts, depth, start = [], 0, 0
    for at, char in enumerate(text):
        if char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
        elif char == "+" and depth == 0 and text[at - 1 : at + 2] == " + ":
            parts.append(text[start : at - 1])
            start = at + 2
    parts.append(text[start:])
    if len(parts) != len(field.operands) or any(not p.endswith(".toNat") for p in parts):
        raise ParseError(f"addends of {field.text!r}")
    text = parts[k][: -len(".toNat")]
    if parse_expr(text) != field.operands[k]:
        raise ParseError(f"addend {k} of {field.text!r}")
    return text


def _read_carry_save(model, template, width, fail):
    name = template.name
    relations = model.relations(name)
    reduce = relations.reduce
    local = model.local(name)
    reading = AddThreeReading(template, "carry-save", width)
    if set(template.defs) != {"parity", "majority", "sum"} or list(template.children) != ["add"]:
        fail("not a parity, a majority, and their sum")
    if not set(template.port) <= {"a", "b", "c"} or template.n_derived != (
        model.templates[template.children["add"].template].n_derived
    ):
        fail("unexpected inputs or derived forms")
    child = template.children["add"]
    if [(port, expr) for port, expr, _ in child.assigns] != [
        ("a", ("field", ("s",), "parity")), ("b", ("field", ("s",), "majority"))
    ]:
        fail("the child does not add the parity and the majority")
    if template.defs["sum"].expr != ("field", ("field", ("s",), "add"), "sum"):
        fail("the sum is not the sum of the child")
    gates = {}
    for field in template.fields:
        if field.kind in ("slot", "slots"):
            for i, gate in enumerate(local.gate(field)):
                gates[field.index + i] = reduced_gate(relations, gate)
        elif field.kind != "child":
            fail(f"unexpected field {field.name}")
    if len(gates) != template.layout["add"][0] or template.layout["add"][1] != 0:
        fail("the child does not start after the gates of the majority")
    parity = [reduce(bit) for bit in local.lookup("parity")]
    majority = [reduce(bit) for bit in local.lookup("majority")]
    words = {p: [reduce(bit) for bit in local.ports[p]] for p in "abc" if p in template.port}
    missing = [p for p in "abc" if p not in words]
    values = {p: 0 for p in missing}
    if len(missing) == 3:
        fail("no input")
    reading.ambiguous = len(missing) == 2
    if majority[0] != ZERO:
        fail("bit 0 of the majority is not zero")
    reading.majority.append(ZERO)
    reading.majority_slot.append(None)
    next_slot = 0
    for i in range(width):
        bits = {p: words[p][i] for p in words}
        rest = parity[i]
        for bit in bits.values():
            rest ^= bit
        if not missing:
            if rest != ZERO:
                fail(f"bit {i} of the parity is not the sum of the bits")
        else:
            if constant_of(rest) is None:
                fail(f"bit {i} of the folded addends is not a constant")
            if len(missing) == 1:
                bits[missing[0]] = rest
            elif rest == ONE:
                # The two constants differ: which is which is not determined.
                bits[missing[0]], bits[missing[1]] = ONE, ZERO
            else:
                # The two constants are equal, and are the majority, if it is stated.
                if i + 1 < width:
                    if constant_of(majority[i + 1]) is None:
                        fail(f"bit {i} of the folded addends is not determined")
                    bits[missing[0]] = bits[missing[1]] = majority[i + 1]
                else:
                    bits[missing[0]] = bits[missing[1]] = ZERO
                    reading.top_free = True
            for p in missing:
                values[p] |= int(constant_of(bits[p])) << i
        if i + 1 < width:
            x, y, z = bits["a"], bits["b"], bits["c"]
            folded = folded_carry(x, y, z)
            if folded is not None:
                if majority[i + 1] != folded:
                    fail(f"bit {i + 1} of the majority is not what the builder folds")
                reading.majority.append(folded)
                reading.majority_slot.append(None)
            else:
                if next_slot not in gates:
                    fail(f"no slot for bit {i + 1} of the majority")
                if anf(gates[next_slot]) != anf(("maj", x, y, z)):
                    fail(f"slot {next_slot} is not bit {i + 1} of the majority")
                slot = frozenset((2 * next_slot,))
                if majority[i + 1] != slot:
                    fail(f"bit {i + 1} of the majority is not slot {next_slot}")
                reading.majority.append(slot)
                reading.majority_slot.append(next_slot)
                next_slot += 1
    if next_slot != len(gates):
        fail("the majority does not use every slot")
    for p in "abc":
        reading.addends.append(Operand(width, port=p) if p in words
                               else Operand(width, value=values[p]))
    reading.child = "add"
    reading.add = read_add(model, child.template)
    if reading.add.x.port != "a" or reading.add.y.port != "b":
        fail("the child folds an operand")
    # At every place: the parity and the majority that the builder computes are the
    # words that the child is given, and each gate is the gate of the builder.
    for site in model.sites[name]:
        x, y, z = (addend.bits(site) for addend in reading.addends)
        stated_gates, _ = site_statements(site)
        sub = site.child("add")
        shifted, next_slot = [ZERO], 0
        for i in range(width - 1):
            folded = folded_carry(x[i], y[i], z[i])
            if folded is not None:
                shifted.append(folded)
            else:
                if anf(stated_gates[next_slot]) != anf(("maj", x[i], y[i], z[i])):
                    fail(f"slot {next_slot} at {site.path} is not the gate that the "
                         "builder builds")
                shifted.append(frozenset((2 * (site.slots + next_slot),)))
                next_slot += 1
        if tuple(a ^ b ^ c for a, b, c in zip(x, y, z)) != sub.ports["a"]:
            fail(f"the parity at {site.path} is not that of the builder")
        if tuple(shifted) != sub.ports["b"]:
            fail(f"the majority at {site.path} is not that of the builder")
    return reading


# ---------------------------------------------------------------------------
# The hashes, on words that are known or not.
# ---------------------------------------------------------------------------

MIX_POSITIONS = ((0, 4, 8, 12), (1, 5, 9, 13), (2, 6, 10, 14), (3, 7, 11, 15),
                 (0, 5, 10, 15), (1, 6, 11, 12), (2, 7, 8, 13), (3, 4, 9, 14))
MIX_NAMES = ("a", "b", "c", "d", "x", "y")
# The defined names of a `mix`, in the order of its steps.
MIX_STEPS = ("a + b + x", "d after its first rotation", "c after its first addition",
             "b after its first rotation", "a'", "d'", "c'", "b'")

BLAKE2B_IV = (0x6a09e667f3bcc908, 0xbb67ae8584caa73b, 0x3c6ef372fe94f82b, 0xa54ff53a5f1d36f1,
              0x510e527fade682d1, 0x9b05688c2b3e6c1f, 0x1f83d9abfb41bd6b, 0x5be0cd19137e2179)
# The personalization of `PRF^expand`, with which the circuit hashes with BLAKE2b.
PRF_EXPAND_PERSONALIZATION = b"Zcash_ExpandSeed"
BLAKE2B_SIGMA = (
    (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15),
    (14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3),
    (11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4),
    (7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8),
    (9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13),
    (2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9),
    (12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11),
    (13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10),
    (6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5),
    (10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0))
BLAKE3_IV = (0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a)
BLAKE3_PERMUTATION = (2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8)
# The number of bytes of the block and the flags of the one compression that derives a
# key from 64 bytes of key material.
BLAKE3_BLOCK_BYTES = 64
BLAKE3_DERIVE_KEY_FLAGS = 1 | 2 | 8 | 64
ROTATIONS = {32: (16, 12, 8, 7), 64: (32, 24, 16, 63)}


def rotate_right(value, r, width):
    r %= width
    return (value >> r | value << (width - r)) & ((1 << width) - 1)


def mix_steps(width, a, b, c, d, x, y):
    """The eight words that the steps of the function `G` compute, in the order of
    `MIX_STEPS`: each an integer, or `None` if it is not a constant, which is so
    exactly when a word that it is computed from is `None`."""
    mask = (1 << width) - 1
    r = ROTATIONS[width]

    def add(*words):
        return None if None in words else sum(words) & mask

    def xor_rotate(p, q, by):
        return None if p is None or q is None else rotate_right(p ^ q, by, width)

    a1 = add(a, b, x)
    d1 = xor_rotate(d, a1, r[0])
    c1 = add(c, d1)
    b1 = xor_rotate(b, c1, r[1])
    a2 = add(a1, b1, y)
    d2 = xor_rotate(d1, a2, r[2])
    c2 = add(c1, d2)
    b2 = xor_rotate(b1, c2, r[3])
    return a1, d1, c1, b1, a2, d2, c2, b2


def round_plan(width, v, m, children):
    """A round on the sixteen words `v` and the message words `m` of the round, each
    an integer or `None`: for each of the eight uses of `G`, in order, the six words
    that it is given, the four that it gives (`a`, `b`, `c`, `d`), and the child that
    computes them, which is the next of `children` unless all six words are constants;
    then the sixteen words after the round."""
    v = list(v)
    children = list(children)
    plan = []
    for i, positions in enumerate(MIX_POSITIONS):
        given = [v[p] for p in positions] + [m[2 * i], m[2 * i + 1]]
        steps = mix_steps(width, *given)
        out = [steps[4], steps[7], steps[6], steps[5]]
        child = None
        if None in given:
            if not children:
                raise ReadingError("a round with too few children")
            child = children.pop(0)
            if any(word is not None for word in out):
                raise ReadingError("a `mix` that gives a constant")
        plan.append((given, out, child))
        for p, word in zip(positions, out):
            v[p] = word
    if children:
        raise ReadingError("a round with too many children")
    return plan, v


def constant_word(bits):
    """The integer of a word whose bits are all constants, or `None`."""
    value = 0
    for i, bit in enumerate(bits):
        constant = constant_of(bit)
        if constant is None:
            return None
        value |= int(constant) << i
    return value


class Folding:
    """The evaluation of the hashes down the tree of templates that finds the words
    that the builder folded into each template: see `Model.folded`."""

    def __init__(self, model):
        self.model = model
        self.found = defaultdict(list)
        for site in model.sites["circuit"]:
            self.walk(site)

    def fail(self, site, what):
        raise ReadingError(f"{site.template.name} at {site.path}: {what}")

    def walk(self, site):
        template = site.template
        if template.kind == "BLAKE2b-512":
            self.blake2b(site)
        elif template.kind == "BLAKE3 derive-key block":
            self.derive_key_block(site)
        else:
            for name in template.children:
                self.walk(site.child(name))

    def given(self, site, name, expected, count):
        """Checks that the input `name` of `site` is there exactly when a word of
        `expected` is not a constant, and that each word that is a constant where the
        template is used is the constant of `expected`. Returns the words, each `None`
        unless all of its bits are constants at the place."""
        template = site.template
        if name not in template.port:
            if None in expected:
                self.fail(site, f"no input `{name}`, which is not a constant")
            return list(expected)
        port = template.port[name]
        value = site.ports[name]
        words = [constant_word(word) for word in (value if port.count else [value])]
        if len(words) != count:
            self.fail(site, f"`{name}` is not {count} words")
        if expected is not None:
            if None not in expected:
                self.fail(site, f"an input `{name}` that is a constant")
            for word, wanted in zip(words, expected):
                if word != wanted:
                    self.fail(site, f"a word of `{name}` is not the word of the hash")
        return words

    def blake2b(self, site):
        template = site.template
        bits = template.port["message"].width
        if bits % 8:
            self.fail(site, "not a hash of bytes")
        personal = PRF_EXPAND_PERSONALIZATION
        initial = list(BLAKE2B_IV)
        # The parameter block: a digest of 64 bytes, no key, fanout and depth 1.
        initial[0] ^= 0x01010040
        initial[6] ^= int.from_bytes(personal[:8], "little")
        initial[7] ^= int.from_bytes(personal[8:], "little")
        blocks = max(1, (bits + 1023) // 1024)
        if len(template.children) != blocks:
            self.fail(site, f"not {blocks} compressions")
        h = initial
        for j, name in enumerate(template.children):
            last = j + 1 == blocks
            t = bits // 8 if last else 128 * (j + 1)
            self.blake2b_compression(site.child(name), h, t, last)
            h = [None] * 8
        self.found[template.name].append({})

    def blake2b_compression(self, site, h, t, last):
        template = site.template
        if template.kind != "BLAKE2b compression" or len(template.children) != 12:
            self.fail(site, "not a compression of twelve rounds")
        h = self.given(site, "h", h, 8)
        m = self.given(site, "m", None, 16)
        v = h + list(BLAKE2B_IV[:4]) + [
            BLAKE2B_IV[4] ^ (t & (1 << 64) - 1), BLAKE2B_IV[5] ^ (t >> 64),
            BLAKE2B_IV[6] ^ ((1 << 64) - 1 if last else 0), BLAKE2B_IV[7]]
        for r, name in enumerate(template.children):
            schedule = [m[i] for i in BLAKE2B_SIGMA[r % 10]]
            v = self.round(site.child(name), "BLAKE2b round", 64, v, schedule)
        self.found[template.name].append({
            "h": None if "h" in template.port else tuple(h), "t": t, "last": last})

    def derive_key_block(self, site):
        template = site.template
        children = list(template.children)
        if len(children) != 8:
            self.fail(site, "not seven rounds and a chaining value")
        m = self.given(site, "m", None, 16)
        # The key is in the gates of the four `mix` of the columns of the first round.
        first = site.child(children[0])
        mixes = list(first.template.children)
        columns = [mix_constants(self.model, first.template.children[name].template)
                   for name in mixes[:4]]
        key = [column[0] for column in columns] + [column[1] for column in columns]
        v = key + list(BLAKE3_IV) + [0, 0, BLAKE3_BLOCK_BYTES, BLAKE3_DERIVE_KEY_FLAGS]
        schedule = m
        for name in children[:7]:
            v = self.round(site.child(name), "BLAKE3 round", 32, v, schedule)
            schedule = [schedule[i] for i in BLAKE3_PERMUTATION]
        last = site.child(children[7])
        if last.template.kind != "BLAKE3 chaining value":
            self.fail(site, "the last child is not the chaining value")
        self.given(last, "v", v, 16)
        self.found[last.template.name].append({})
        self.found[template.name].append({"key": tuple(key)})

    def round(self, site, kind, width, v, schedule):
        template = site.template
        if template.kind != kind:
            self.fail(site, f"not a `{kind}`")
        v = self.given(site, "v", v, 16)
        m = self.given(site, "scheduled m", schedule, 16)
        plan, after = round_plan(width, v, m, template.children)
        for given, _, child in plan:
            if child is None:
                continue
            mix = site.child(child)
            if mix.template.kind != "mix":
                self.fail(mix, "not a `mix`")
            folded = {}
            for name, word in zip(MIX_NAMES, given):
                if (name in mix.template.port) != (word is None):
                    self.fail(mix, f"`{name}` is an input exactly when it is a constant")
                if word is None:
                    port = mix.ports[name]
                    if port != site.eval(_assigned(template.children[child], name),
                                         width):
                        self.fail(mix, f"`{name}` is not the word of the round")
                else:
                    folded[name] = word
            self.found[mix.template.name].append(folded)
        self.found[template.name].append(
            {"v": None if "v" in template.port else tuple(v)})
        return after


def _assigned(child, port):
    for name, expr, _ in child.assigns:
        if name == port:
            return expr
    raise ReadingError(f"the child {child.name} is not given `{port}`")


def mix_constants(model, name):
    """The words `a`, `b`, `c`, and `d` that the builder folded into a `mix` of BLAKE3
    whose inputs are `x` and `y` alone, read from its gates: `a + b` from the first
    addition, `b` and `d` from the constants of the two rotations, and `c` from the
    second addition."""
    template = model.templates[name]

    def fail(what):
        raise ReadingError(f"{name}: {what}")

    if template.kind != "mix" or [p.name for p in template.ports] != ["x", "y"]:
        fail("not a `mix` of two message words")
    width = template.port["x"].width
    mask = (1 << width) - 1
    r = ROTATIONS[width]
    children = list(template.children.values())
    if [model.templates[c.template].kind for c in children] != [
            "add three", "add", "add three", "add"]:
        fail("unexpected children")
    first = read_add_three(model, children[0].template)
    if [o.port for o in first.addends] != [None, None, "c"]:
        fail("the first addition does not fold `a` and `b`")
    total = (first.addends[0].value + first.addends[1].value) & mask

    def rotation(step, by, read):
        expr = template.defs[step].expr
        constant = 0
        if expr[0] == "bin" and expr[1] == "^^^" and expr[3][0] == "const":
            constant, expr = expr[3][1], expr[2]
        if expr != ("rot", ("field", ("s",), read), by):
            fail(f"`{step}` is not a rotation of `{read}`")
        return rotate_right(constant, width - by, width)

    d = rotation(MIX_STEPS[1], r[0], MIX_STEPS[0])
    b = rotation(MIX_STEPS[3], r[1], MIX_STEPS[2])
    second = read_add(model, children[1].template)
    if second.x.port is not None or second.y.port != "b":
        fail("the second addition does not fold `c`")
    return (total - b) & mask, b, second.x.value, d


# ---------------------------------------------------------------------------
# The model.
# ---------------------------------------------------------------------------


class Model:
    """The transcription, parsed, with every place where each template is used.

    - `templates`: `name -> Template`, in the order of the transcription.
    - `sites[name]`: the `Instance`s of the template, in the order of the circuit; the
      bits of an `Instance` are forms over the slots and the derived forms of the
      whole circuit.
    - `local(name)`: the `Instance` of the template alone, whose slots start at zero and
      whose input bits are the atoms `Template.bit_atom`; its children are evaluated
      with the forms that the template gives them.
    - `relations(name)`: the `Relations` of the template.
    - `read_bits(name)`: the indices of the input bits that the template reads.
    - `copied_bits()`: what each copy slot of an `add three` copies.
    - `check()`: the checks of the whole circuit.

    `read_add(model, name)` and `read_add_three(model, name)` read a template as the
    adder that it is, and `site_statements(instance)` gives what a template states of
    each of its own slots and derived forms at a place or alone.
    """

    def __init__(self, path=BINARY):
        self.templates = parse_module(Path(path).read_text())
        resolve_layouts(self.templates)
        self.sites = defaultdict(list)
        self.root = Instance(self, self.templates["circuit"], 0, 0, {}, ())
        self._walk(self.root)
        for template in self.templates.values():
            if len(self.sites[template.name]) != template.places:
                raise ParseError(f"{template.name} is at {len(self.sites[template.name])} "
                                 f"places, not {template.places}")
        self._locals = {}
        self._relations = {}
        self._read = {}
        self._copied = None
        self._word_copies = None
        self._local_copies = {}
        self._folded = None

    def _walk(self, instance):
        self.sites[instance.template.name].append(instance)
        for item in instance.template.items:
            if isinstance(item, Child):
                self._walk(instance.child(item.name))

    def local(self, name):
        if name not in self._locals:
            template = self.templates[name]
            ports, at = {}, 0
            for port in template.ports:
                bits = tuple(frozenset((template.bit_atom(at + i),)) for i in range(port.bits))
                at += port.bits
                if port.count:
                    ports[port.name] = [bits[port.width * i : port.width * (i + 1)]
                                        for i in range(port.count)]
                else:
                    ports[port.name] = bits
            self._locals[name] = Instance(self, template, 0, 0, ports, ())
        return self._locals[name]

    def read_bits(self, name):
        """The indices of the input bits that a constraint, a defined name, or an input
        of a child of the template reads."""
        if name not in self._read:
            template = self.templates[name]
            local = self.local(name)
            read = set()

            def note(value):
                if isinstance(value, frozenset):
                    read.update(-2 - a for a in value if a <= -2)
                else:
                    for part in value:
                        note(part)

            for item in template.items:
                if isinstance(item, Child):
                    for value in local.child(item.name).ports.values():
                        note(value)
                else:
                    note(local.lookup(item.name))
            for field in template.fields:
                if field.kind in ("slot", "slots"):
                    for gate in local.gate(field):
                        note(gate[1:])
                elif field.kind in ("derived", "deriveds"):
                    note(local.forms(field))
                elif field.kind == "addition":
                    note(local.operands(field))
                elif field.kind == "binding":
                    note(local.eval(field.rhs[-1]))
            self._read[name] = read
        return self._read[name]

    def relations(self, name):
        if name not in self._relations:
            template = self.templates[name]
            sites = self.sites[name]
            count = len(template.port_bits())
            read = self.read_bits(name)
            order = sorted(read) + [i for i in range(count) if i not in read]
            first = [self.expand(form) for form in sites[0].port_forms()]
            found = kernel(order, lambda i: ONE if i is None else first[i])
            if found and len(sites) > 1:
                # A bit at every place at once: the atoms of place `k` are moved apart
                # from those of every other place.
                stride = 4 * self.templates["circuit"].n_slots + 8
                columns = [set() for _ in range(count)]
                constant = set()
                for k, site in enumerate(sites):
                    constant.add(ONE_ATOM + 2 + k * stride)
                    for i, form in enumerate(site.port_forms()):
                        columns[i].update(a + 2 + k * stride for a in self.expand(form))
                columns = [frozenset(c) for c in columns]
                constant = frozenset(constant)
                found = kernel(order, lambda i: constant if i is None else columns[i])
            solved = {}
            for index, combination in found.items():
                solved[index] = frozenset(
                    ONE_ATOM if i is None else template.bit_atom(i) for i in combination)
            self._relations[name] = Relations(template, solved)
        return self._relations[name]

    def word_copies(self):
        """The slots that an `add three` with an addition builds to hold the bits of an
        addend that are not single slots, each with the form that its gate states it to
        be: `slot -> form`, over the whole circuit. The builder makes one such copy of
        a form, and every later addition of the same form reads the same slots."""
        if self._word_copies is None:
            self._word_copies = {}
            for name, sites in self.sites.items():
                template = self.templates[name]
                if template.kind != "add three" or not any(
                        f.kind == "addition" for f in template.fields):
                    continue
                for site in sites:
                    for field in template.fields:
                        if field.kind in ("slot", "slots"):
                            for i, gate in enumerate(site.gate(field)):
                                if gate[0] != "aff":
                                    raise ReadingError(f"{name}: {field.name} is not a copy")
                                self._word_copies[site.slots + field.index + i] = gate[1]
        return self._word_copies

    def expand(self, form):
        """A bit of the whole circuit with each slot of `word_copies` replaced by the
        form that it copies. A relation among the bits of the inputs of a template
        that holds between the expanded bits at every place holds where the
        constraints of the segments that made the copies hold, and is not a relation
        among the wires: that an input is the copy of another is such a relation."""
        copies = self.word_copies()
        if not any(a >= 0 and not a & 1 and a >> 1 in copies for a in form):
            return form
        out = ZERO
        for atom in form:
            if atom >= 0 and not atom & 1 and atom >> 1 in copies:
                out ^= self.expand(copies[atom >> 1])
            else:
                out ^= frozenset((atom,))
        return out

    def local_copies(self, name):
        """The slots of `word_copies` among those of the template alone, its children
        included: `slot -> (form, path, word, bit)`, where `form` is what the slot
        copies, over the template alone, `path` the names of the children down to the
        `add three` that builds the slot, and `word` the name that the `add three`
        defines for the addend, of which the slot is bit `bit`."""
        if name not in self._local_copies:
            found = {}

            def walk(instance, path):
                template = instance.template
                if template.kind == "add three" and any(
                        f.kind == "addition" for f in template.fields):
                    where = {}
                    for item in template.defs.values():
                        if item.name == "sum":
                            continue
                        for bit, form in enumerate(instance.lookup(item.name)):
                            if len(form) == 1 and min(form) >= 0 and not min(form) & 1:
                                where[min(form) >> 1] = (item.name, bit)
                    for field in template.fields:
                        if field.kind in ("slot", "slots"):
                            for i, gate in enumerate(instance.gate(field)):
                                slot = instance.slots + field.index + i
                                if slot not in where:
                                    raise ReadingError(
                                        f"{template.name}: slot {field.index + i} is a copy "
                                        "that no addend names")
                                found[slot] = (gate[1], path) + where[slot]
                for child in template.children:
                    walk(instance.child(child), path + (child,))

            walk(self.local(name), ())
            self._local_copies[name] = found
        return self._local_copies[name]

    def folded(self, name):
        """The words of the hash that the builder folded into a template, because they
        are constants at each place where the circuit uses it.

        - `mix`: `{name: word}` for each of `a`, `b`, `c`, `d`, `x`, and `y` that is
          not an input.
        - `BLAKE2b round`, `BLAKE3 round`: `{"v": words}`, the sixteen words that the
          round is on, or `None` if they are an input.
        - `BLAKE2b compression`: `{"h": words, "t": bytes, "last": bool}`, where `h`
          is `None` if the chaining value is an input.
        - `BLAKE3 derive-key block`: `{"key": words}`.

        They are found by evaluating the hashes down the tree of templates (`Folding`)
        on words that are integers or unknown: the chaining value, the counter, and
        the flags of each compression are those of the definition of the hash (for
        BLAKE2b, with the personalization of `PRF^expand`, which the builder folds into
        the gates and no template states; for BLAKE3, with the key that the gates of the
        first round hold, `mix_constants`), a message word is known exactly when all of
        its bits are constants at the place, and a word that is computed is known exactly
        when the words that it is computed from are. A template has an input exactly
        where the word is unknown, which is checked. The Lean proofs check the values.

        Fails if two places of one template give different words: the template would
        then need one statement for each.
        """
        if self._folded is None:
            self._folded = {}
            for template, found in Folding(self).found.items():
                if any(other != found[0] for other in found):
                    raise ReadingError(f"{template}: the folded words differ between places")
                if len(found) != self.templates[template].places:
                    raise ReadingError(f"{template}: not every place is in a hash")
                self._folded[template] = found[0]
        return self._folded[name]

    def at(self, path):
        """The `Instance` at a path of child names from `circuit`."""
        instance = self.root
        for name in path:
            instance = instance.child(name)
        return instance

    def copied_bits(self):
        """What each slot of the circuit that an `add three` builds to copy a bit of an
        addend is stated to be: `slot -> form`, over the whole circuit."""
        if self._copied is None:
            self._copied = {}
            for name, sites in self.sites.items():
                template = self.templates[name]
                if template.kind != "add three":
                    continue
                for site in sites:
                    for field in template.fields:
                        if field.kind in ("slot", "slots"):
                            for i, gate in enumerate(site.gate(field)):
                                if gate[0] == "aff":
                                    self._copied[site.slots + field.index + i] = gate[1]
        return self._copied

    def check(self):
        """Checks what the constraints let the model check of the whole circuit: every
        slot is an input, the output of one gate, or a slot of one addition; every
        derived form is defined once, by a form that reads only earlier derived forms;
        and every gate, addition, and binding reads only earlier slots, and derived
        forms that read only earlier slots. Returns the numbers of inputs, gates,
        slots of additions, derived forms, and bindings."""
        circuit = self.templates["circuit"]
        slot_seen = bytearray(circuit.n_slots)
        derived_seen = bytearray(circuit.n_derived)
        # The last slot that each derived form reads, itself or through others.
        derived_last = [-1] * circuit.n_derived
        derived_forms = [None] * circuit.n_derived
        readers = []  # (slot, the atoms that its gate reads)
        counts = defaultdict(int)

        def claim(seen, index, what):
            if seen[index]:
                raise ReadingError(f"{what} {index} is stated twice")
            seen[index] = 1

        for name, sites in self.sites.items():
            template = self.templates[name]
            for site in sites:
                for start, number in template.inputs:
                    for i in range(number):
                        claim(slot_seen, site.slots + start + i, "slot")
                    counts["inputs"] += number
                for field in template.fields:
                    if field.kind in ("slot", "slots"):
                        for i, gate in enumerate(site.gate(field)):
                            slot = site.slots + field.index + i
                            claim(slot_seen, slot, "slot")
                            readers.append((slot, atoms_of(gate)))
                        counts["gates"] += field.width
                    elif field.kind in ("derived", "deriveds"):
                        for i, form in enumerate(site.forms(field)):
                            index = site.derived + field.index + i
                            claim(derived_seen, index, "derived form")
                            derived_forms[index] = form
                    elif field.kind == "addition":
                        first = site.slots + field.index
                        read = set()
                        for word in site.operands(field):
                            for bit in word:
                                read |= bit
                        read.discard(ONE_ATOM)
                        for i in range(field.width):
                            claim(slot_seen, first + i, "slot")
                        readers.append((first, read))
                        counts["slots of additions"] += field.width
                        counts["additions"] += 1
                    elif field.kind == "binding":
                        bits = site.eval(field.rhs[-1])
                        for bit in bits:
                            if len(bit) != 1 or min(bit) < 0 or min(bit) & 1:
                                raise ReadingError(f"{field.name} of {name} binds a bit "
                                                   "that is not a slot")
                        cells = 1 if field.rhs[0] == "binding" else len(bits) // field.rhs[2]
                        counts["bindings"] += cells
        if not all(slot_seen):
            raise ReadingError(f"slot {slot_seen.index(0)} is not stated")
        if not all(derived_seen):
            raise ReadingError(f"derived form {derived_seen.index(0)} is not stated")
        for index, form in enumerate(derived_forms):
            last = -1
            for atom in form:
                if atom == ONE_ATOM:
                    continue
                if atom & 1:
                    if atom >> 1 >= index:
                        raise ReadingError(f"derived form {index} reads a later one")
                    last = max(last, derived_last[atom >> 1])
                else:
                    last = max(last, atom >> 1)
            derived_last[index] = last
        for slot, read in readers:
            for atom in read:
                last = derived_last[atom >> 1] if atom & 1 else atom >> 1
                if last >= slot:
                    raise ReadingError(f"the gate of slot {slot} reads a later slot")
        counts["derived forms"] = circuit.n_derived
        return dict(counts)


def main():
    model = Model()
    templates = model.templates
    by_kind = defaultdict(list)
    for template in templates.values():
        by_kind[template.kind].append(template)
    print(f"{len(templates)} templates, {sum(t.places for t in templates.values())} places")
    print("checking the circuit ...", flush=True)
    for what, number in model.check().items():
        print(f"  {what}: {number}")
    print("relations among the inputs, by kind:")
    for kind, group in sorted(by_kind.items(), key=lambda kv: -len(kv[1])):
        sizes = [len(model.relations(t.name)) for t in group]
        needing = [s for s in sizes if s]
        line = f"  {kind}: {len(group)} templates, {len(needing)} with relations"
        if needing:
            line += f" ({sum(needing)} in all, at most {max(needing)})"
        print(line, flush=True)
    print("the adders, each read and checked at every place:")
    shapes = defaultdict(int)
    for template in by_kind["add"]:
        reading = read_add(model, template.name)
        folded = reading.x.port is None or reading.y.port is None
        shapes["add, with a folded operand" if folded else "add, of two inputs"] += 1
        shapes["carries that are slots"] += sum(s is not None for s in reading.carry_slot)
        shapes["carries that the builder folded"] += sum(
            s is None for s in reading.carry_slot[1:])
    for template in by_kind["add three"]:
        reading = read_add_three(model, template.name)
        constants = sum(a.port is None for a in reading.addends)
        shapes[f"add three, {reading.shape}, {constants} folded addends"] += 1
        if reading.ambiguous:
            shapes["add three, with two constants determined up to exchanging bits"] += 1
        if any(reading.elsewhere):
            shapes["add three, with an addend copied by an earlier segment"] += 1
        shapes["copy slots"] += len(reading.copies)
    for what, number in shapes.items():
        print(f"  {what}: {number}")
    print("the fields of the relations, by kind of field:")
    fields = defaultdict(int)
    for template in templates.values():
        for field in model.relations(template.name).fields:
            fields[f"{template.kind}, {field.kind}"] += 1
    for what, number in sorted(fields.items()):
        print(f"  {what}: {number}")
    print(f"  slots that copy a word: {len(model.word_copies())}")
    print("the words that the builder folded, checked at every place:")
    folded = defaultdict(int)
    for template in templates.values():
        if template.kind == "mix":
            names = "".join(name for name in MIX_NAMES if name in model.folded(template.name))
            folded[f"mix, with {names or 'nothing'} folded"] += 1
        elif template.kind in ("BLAKE2b round", "BLAKE3 round"):
            given = model.folded(template.name)["v"] is None
            what = "it is given" if given else "are folded"
            folded[f"{template.kind}, on words that {what}"] += 1
        elif template.kind == "BLAKE2b compression":
            given = model.folded(template.name)["h"] is None
            folded["BLAKE2b compression, "
                   + ("of a chaining value" if given else "of the first block")] += 1
        elif template.kind == "BLAKE3 derive-key block":
            folded["BLAKE3 derive-key block"] += 1
    for what, number in sorted(folded.items()):
        print(f"  {what}: {number}")


if __name__ == "__main__":
    main()
