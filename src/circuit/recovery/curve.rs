//! Complete point operations for commitments reconstructed during recovery.

use alloc::vec::Vec;

use super::{
    witness::{self, Witness},
    Cell, Fp,
};
use crate::constants::{OrchardCommitDomains, OrchardFixedBases};
use ff::PrimeField;
use group::{Curve, CurveAffine as _, Group};
use halo2_gadgets::{
    ecc::{
        chip::{CircuitVersion, EccChip, EccConfig, FixedPoint as _},
        Point,
    },
    sinsemilla::{CommitDomains, HashDomains},
    utilities::lookup_range_check::{LookupRangeCheck, PallasLookupRangeCheckConfig},
};
use halo2_proofs::{
    circuit::{Layouter, Value},
    plonk::{Advice, Column, ConstraintSystem, Error, Fixed, Selector, TableColumn},
    poly::Rotation,
};
use pasta_curves::{arithmetic::CurveAffine as _, pallas};
use sinsemilla::{K, SINSEMILLA_S};

const FIXED_WINDOW_BITS: usize = 4;
const FIXED_WINDOW_ENTRIES: usize = 1 << FIXED_WINDOW_BITS;

pub(super) type CurvePoint = Point<pallas::Affine, EccChip<OrchardFixedBases>>;

#[derive(Clone)]
pub(super) struct CompleteCurve {
    ecc: EccConfig<OrchardFixedBases>,
    generator_table: [TableColumn; 4],
    pack_columns: [Column<Advice>; K],
    pack: Selector,
    lookup: Selector,
    select_variable: Selector,
    bit: Column<Advice>,
    point: [Column<Advice>; 2],
    window_bits: [Column<Advice>; FIXED_WINDOW_BITS],
    window_coefficients: [[Column<Fixed>; FIXED_WINDOW_ENTRIES - 1]; 2],
    select: Selector,
}

impl CompleteCurve {
    pub(super) fn configure(meta: &mut ConstraintSystem<Fp>) -> Self {
        let advices = core::array::from_fn(|_| meta.advice_column());
        for column in advices {
            meta.enable_equality(column);
        }
        let ecc_fixed = core::array::from_fn(|_| meta.fixed_column());
        let generator_table = core::array::from_fn(|_| meta.lookup_table_column());
        let range = PallasLookupRangeCheckConfig::configure(meta, advices[9], generator_table[1]);
        let ecc = EccChip::<OrchardFixedBases>::configure(meta, advices, ecc_fixed, range);
        let bit = advices[0];
        let point = [advices[1], advices[2]];
        let window_bits = core::array::from_fn(|i| advices[5 + i]);
        let window_coefficients =
            core::array::from_fn(|_| core::array::from_fn(|_| meta.fixed_column()));
        let select = meta.selector();
        meta.create_gate("select a fixed-base window point", |meta| {
            let q = meta.query_selector(select);
            let bits = window_bits.map(|column| meta.query_advice(column, Rotation::cur()));
            let mut monomials = Vec::with_capacity(FIXED_WINDOW_ENTRIES);
            monomials.push(halo2_proofs::plonk::Expression::Constant(Fp::one()));
            for (i, bit) in bits.into_iter().enumerate() {
                for mask in 0..1 << i {
                    monomials.push(monomials[mask].clone() * bit.clone());
                }
            }
            point
                .into_iter()
                .zip(window_coefficients)
                .map(|(result, coefficients)| {
                    let difference = coefficients.into_iter().zip(&monomials[1..]).fold(
                        meta.query_advice(result, Rotation::cur()),
                        |difference, (coefficient, monomial)| {
                            difference - meta.query_fixed(coefficient) * monomial.clone()
                        },
                    );
                    q.clone() * difference
                })
                .collect::<Vec<_>>()
        });
        let pack = meta.selector();
        let lookup = meta.complex_selector();
        meta.create_gate("pack Sinsemilla symbol", |meta| {
            let q = meta.query_selector(pack);
            let word = meta.query_advice(advices[0], Rotation::next());
            let sum = advices
                .into_iter()
                .enumerate()
                .fold(word, |acc, (bit, col)| {
                    acc - meta.query_advice(col, Rotation::cur()) * Fp::from(1 << bit)
                });
            [q * sum]
        });
        meta.lookup(|meta| {
            let q = meta.query_selector(lookup);
            [q.clone()]
                .into_iter()
                .chain(
                    [bit, point[0], point[1]]
                        .map(|c| q.clone() * meta.query_advice(c, Rotation::cur())),
                )
                .zip(generator_table)
                .collect::<Vec<_>>()
        });
        let select_variable = meta.selector();
        meta.create_gate("select variable point or identity", |meta| {
            let q = meta.query_selector(select_variable);
            let bit = meta.query_advice(bit, Rotation::cur());
            point
                .into_iter()
                .zip([advices[3], advices[4]])
                .map(|(result, base)| {
                    q.clone()
                        * (meta.query_advice(result, Rotation::cur())
                            - bit.clone() * meta.query_advice(base, Rotation::cur()))
                })
                .collect::<Vec<_>>()
        });
        Self {
            ecc,
            generator_table,
            pack_columns: advices,
            pack,
            lookup,
            select_variable,
            bit,
            point,
            window_bits,
            window_coefficients,
            select,
        }
    }

    /// Coordinate and hint columns of the complete-addition gate.
    pub(super) fn addition_columns(&self) -> ([Column<Advice>; 4], [Column<Advice>; 5]) {
        (
            core::array::from_fn(|coordinate| self.pack_columns[coordinate]),
            core::array::from_fn(|hint| self.pack_columns[4 + hint]),
        )
    }

    pub(super) fn load(&self, layouter: &mut impl Layouter<Fp>) -> Result<(), Error> {
        layouter.assign_table(
            || "Sinsemilla generators",
            |mut table| {
                let mut assign = |row, values: [Fp; 4]| -> Result<(), Error> {
                    for (column, value) in self.generator_table.into_iter().zip(values) {
                        table.assign_cell(
                            || "generator table entry",
                            column,
                            row,
                            || Value::known(value),
                        )?;
                    }
                    Ok(())
                };
                assign(0, [Fp::zero(); 4])?;
                for (index, (x, y)) in SINSEMILLA_S.iter().enumerate() {
                    assign(index + 1, [Fp::one(), Fp::from(index as u64), *x, *y])?;
                }
                Ok(())
            },
        )
    }

    /// Evaluate the two additions of every Sinsemilla step completely.
    pub(super) fn sinsemilla_hash(
        &self,
        mut layouter: impl Layouter<Fp>,
        domain: &OrchardCommitDomains,
        message: &[Cell],
    ) -> Result<CurvePoint, Error> {
        let chip = EccChip::construct(self.ecc.clone(), CircuitVersion::AnchoredBase);
        let mut acc = CurvePoint::new_from_constant(
            chip.clone(),
            layouter.namespace(|| "Sinsemilla Q"),
            domain.hash_domain().Q(),
        )?;
        for bits in message.chunks(K) {
            let index = layouter.assign_region(
                || "Sinsemilla symbol",
                |mut region| {
                    self.pack.enable(&mut region, 0)?;
                    let mut value = Value::known(Fp::zero());
                    for (i, column) in self.pack_columns.iter().copied().enumerate() {
                        if let Some(bit) = bits.get(i) {
                            bit.copy_advice(|| "message bit", &mut region, column, 0)?;
                            value = value + bit.value().map(|bit| *bit * Fp::from(1 << i));
                        } else {
                            region.assign_advice_from_constant(
                                || "padding bit",
                                column,
                                0,
                                Fp::zero(),
                            )?;
                        }
                    }
                    region.witness(|| "symbol", self.bit, 1, || value)
                },
            )?;
            let generator = CurvePoint::new(
                chip.clone(),
                layouter.namespace(|| "Sinsemilla generator"),
                witness::point(
                    "Sinsemilla generator",
                    index.value().map(|value| {
                        let repr = value.to_repr();
                        let index = usize::from(u16::from_le_bytes(repr[..2].try_into().unwrap()));
                        let (x, y) = SINSEMILLA_S[index];
                        pallas::Affine::from_xy(x, y).unwrap()
                    }),
                ),
            )?;
            layouter.assign_region(
                || "bind Sinsemilla generator lookup",
                |mut region| {
                    self.lookup.enable(&mut region, 0)?;
                    index.copy_advice(|| "symbol", &mut region, self.bit, 0)?;
                    for (cell, column) in [generator.inner().x(), generator.inner().y()]
                        .iter()
                        .zip(self.point)
                    {
                        cell.copy_advice(|| "generator coordinate", &mut region, column, 0)?;
                    }
                    Ok(())
                },
            )?;
            acc = acc
                .add(
                    layouter.namespace(|| "add Sinsemilla generator"),
                    &generator,
                )?
                .add(layouter.namespace(|| "add prior accumulator"), &acc)?;
        }
        Ok(acc)
    }

    /// Blind a previously computed Sinsemilla hash with a complete addition.
    pub(super) fn blind_sinsemilla(
        &self,
        mut layouter: impl Layouter<Fp>,
        domain: &OrchardCommitDomains,
        hash: &CurvePoint,
        randomness: &[Cell],
    ) -> Result<CurvePoint, Error> {
        let blind = self.multiply(
            layouter.namespace(|| "Sinsemilla blinding"),
            domain.r().generator(),
            randomness,
        )?;
        hash.add(layouter.namespace(|| "blind Sinsemilla commitment"), &blind)
    }

    pub(super) fn sinsemilla_commit(
        &self,
        mut layouter: impl Layouter<Fp>,
        domain: OrchardCommitDomains,
        message: &[Cell],
        randomness: &[Cell],
    ) -> Result<CurvePoint, Error> {
        let hash =
            self.sinsemilla_hash(layouter.namespace(|| "Sinsemilla hash"), &domain, message)?;
        self.blind_sinsemilla(layouter, &domain, &hash, randomness)
    }

    pub(super) fn point(
        &self,
        layouter: impl Layouter<Fp>,
        value: Value<pallas::Affine>,
    ) -> Result<CurvePoint, Error> {
        CurvePoint::new(
            EccChip::construct(self.ecc.clone(), CircuitVersion::AnchoredBase),
            layouter,
            value,
        )
    }

    /// Complete double-and-add using the already constrained binary scalar.
    pub(super) fn multiply_variable(
        &self,
        mut layouter: impl Layouter<Fp>,
        base: &CurvePoint,
        bits: &[Cell],
    ) -> Result<CurvePoint, Error> {
        let chip = EccChip::construct(self.ecc.clone(), CircuitVersion::AnchoredBase);
        let mut acc = CurvePoint::new_from_constant(
            chip.clone(),
            layouter.namespace(|| "identity"),
            pallas::Affine::identity(),
        )?;
        for bit in bits.iter().rev() {
            let selected = self.point(
                layouter.namespace(|| "select variable base"),
                witness::point(
                    "selected variable base",
                    bit.value().zip(base.inner().point()).map(|(bit, base)| {
                        if *bit == Fp::one() {
                            base
                        } else {
                            pallas::Affine::identity()
                        }
                    }),
                ),
            )?;
            layouter.assign_region(
                || "bind selected point",
                |mut region| {
                    self.select_variable.enable(&mut region, 0)?;
                    bit.copy_advice(|| "bit", &mut region, self.bit, 0)?;
                    for ((selected, out_col), (base, base_col)) in
                        [selected.inner().x(), selected.inner().y()]
                            .iter()
                            .zip(self.point)
                            .zip(
                                [base.inner().x(), base.inner().y()]
                                    .iter()
                                    .zip([self.pack_columns[3], self.pack_columns[4]]),
                            )
                    {
                        selected.copy_advice(|| "selected coordinate", &mut region, out_col, 0)?;
                        base.copy_advice(|| "base coordinate", &mut region, base_col, 0)?;
                    }
                    Ok(())
                },
            )?;
            acc = acc
                .add(layouter.namespace(|| "double"), &acc)?
                .add(layouter.namespace(|| "add"), &selected)?;
        }
        Ok(acc)
    }

    /// Multiply a fixed generator by the bound little-endian scalar bits.
    pub(super) fn multiply(
        &self,
        mut layouter: impl Layouter<Fp>,
        generator: pallas::Affine,
        bits: &[Cell],
    ) -> Result<CurvePoint, Error> {
        let chip = EccChip::construct(self.ecc.clone(), CircuitVersion::AnchoredBase);
        let mut acc = CurvePoint::new_from_constant(
            chip.clone(),
            layouter.namespace(|| "identity"),
            pallas::Affine::identity(),
        )?;
        let mut power = pallas::Point::from(generator);
        for window in bits.chunks(FIXED_WINDOW_BITS) {
            let mut multiples = [pallas::Point::identity(); FIXED_WINDOW_ENTRIES];
            for i in 1..FIXED_WINDOW_ENTRIES {
                multiples[i] = multiples[i - 1] + power;
            }
            let mut table = [pallas::Affine::identity(); FIXED_WINDOW_ENTRIES];
            pallas::Point::batch_normalize(&multiples, &mut table);

            // The empty subset gives the identity (0, 0). Convert the
            // coordinates at Boolean inputs to multilinear coefficients.
            let mut coefficients = table.map(|point| {
                let coordinates = point.coordinates();
                if bool::from(coordinates.is_some()) {
                    let xy = coordinates.unwrap();
                    [*xy.x(), *xy.y()]
                } else {
                    [Fp::zero(); 2]
                }
            });
            for i in 0..FIXED_WINDOW_BITS {
                for mask in 0..FIXED_WINDOW_ENTRIES {
                    if mask & (1 << i) != 0 {
                        let lower = coefficients[mask ^ (1 << i)];
                        for (coefficient, lower) in coefficients[mask].iter_mut().zip(lower) {
                            *coefficient -= lower;
                        }
                    }
                }
            }
            let digit = window
                .iter()
                .enumerate()
                .fold(Value::known(0usize), |digit, (i, bit)| {
                    digit
                        .zip(bit.value())
                        .map(|(digit, bit)| digit + (usize::from(*bit == Fp::one()) << i))
                });
            let point = CurvePoint::new(
                chip.clone(),
                layouter.namespace(|| "selected fixed point"),
                witness::point("selected fixed point", digit.map(|digit| table[digit])),
            )?;
            layouter.assign_region(
                || "bind fixed-base window point",
                |mut region| {
                    self.select.enable(&mut region, 0)?;
                    for (i, column) in self.window_bits.into_iter().enumerate() {
                        if let Some(bit) = window.get(i) {
                            bit.copy_advice(|| "scalar bit", &mut region, column, 0)?;
                        } else {
                            region.assign_advice_from_constant(
                                || "padding bit",
                                column,
                                0,
                                Fp::zero(),
                            )?;
                        }
                    }
                    for (coordinate, (cell, column)) in [point.inner().x(), point.inner().y()]
                        .into_iter()
                        .zip(self.point)
                        .enumerate()
                    {
                        cell.copy_advice(|| "selected coordinate", &mut region, column, 0)?;
                        for (column, coefficients) in self.window_coefficients[coordinate]
                            .into_iter()
                            .zip(&coefficients[1..])
                        {
                            region.assign_fixed(
                                || "fixed-base window coefficient",
                                column,
                                0,
                                || Value::known(coefficients[coordinate]),
                            )?;
                        }
                    }
                    Ok(())
                },
            )?;
            acc = acc.add(layouter.namespace(|| "complete scalar addition"), &point)?;
            for _ in 0..FIXED_WINDOW_BITS {
                power = power.double();
            }
        }
        Ok(acc)
    }
}
