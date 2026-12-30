module

public import Orchard.Proofs.Inhabitant
public import Orchard.Proofs.InsecurePreNu6_2
public import Orchard.Proofs.FixedPostNu6_2
public import Orchard.Proofs.PostNu6_3
import Halo2.Proofs.Axioms
-- `Sinsemilla.chunks` splits a message with `List.toChunks`, whose body Batteries does
-- not expose. The kernel needs it to evaluate a hash.
import all Batteries.Data.List.Basic

/-!
# An input that the circuit before NU6.2 accepts and the Action statement does not

`pub` and `aux` are the input of `Orchard/Proofs/Inhabitant.lean` with another
`pk_d_old`: the result of `[ivk] g_d_old` when the incomplete additions of the
multiplication add `-g_d_old`, which is `[flipped k + 2^254] g_d_old` for
`k = ivk + t_q`, and with `cm_old`, the root, `nf_old`, and `cm_x` recomputed from it.

- `accepts`: the circuit before NU6.2 accepts them (`Accepts.of_insecureUnanchored`).
- `not_statement`: they do not satisfy the Action statement, because `pk_d_old` is not
  `[ivk] g_d_old`.
- `InsecurePreNu6_2.not_sound`: so the circuit does not establish the statement.
- `fixedPostNu6_2_rejects` and `postNu6_3_rejects`: the circuits from NU6.2 and NU6.3
  accept no such input, by their soundness.

The kernel checks the conditions of the statement other than diversified address
integrity, and that `pk_d_old` is not `[ivk] g_d_old`, by evaluating them on these
numbers.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2.Counterexample
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec Orchard.Proofs
open Orchard.Proofs.Complete
open Orchard.Proofs.Inhabitant (point ivk commitIvk_eq)
open Halo2.Gadgets.Ecc.MulFixed.Cert (pt)
open Halo2.Gadgets.Ecc.Mul (scalar)
open Halo2.Gadgets.Ecc.Mul.InsecureUnanchored (flipped)

/-- The primary input. -/
def pub : PrimaryInput :=
  { Inhabitant.pub with
    rt := 6573641514950008775085893982932439225782638352374998893729164844322075791788
    nfOld := 20211539253868143542994582303434956193676974814498796512328067388223617329713
    cmx := 11082119746492449981522261056376419985906904220799442352057204715992759135288 }

/-- The auxiliary input. -/
def aux : AuxiliaryInput :=
  { Inhabitant.aux with
    pkdOld := point (910176044153179988715654243986809592222793423662679061472754723525678211238,
      22717336915799194441066446580048358397559115633940464805607916487313011415215)
      (by decide +kernel)
    cmOld := pt (885184027463809590817797783797639138741278038055046643963032892494293342196,
      8391379756233985339814319477614900311768496439274227305275035945839107726458) }

/-! ## What the kernel evaluates -/

/-- `pk_d_old` is what the multiplication gives when its incomplete additions add
`-g_d_old`. -/
theorem pkdOld_eq :
    (aux.pkdOld : Point) = (flipped (scalar ivk) + 2 ^ 254) • (aux.gdOld : Point) := by
  decide +kernel

/-- `pk_d_old` is not `[ivk] g_d_old`. -/
theorem pkdOld_ne : (aux.pkdOld : Point) ≠ ivk.val • (aux.gdOld : Point) := by
  decide +kernel

/-- The old note commitment is `cm_old`. -/
theorem oldNoteCommit_eq :
    noteCommit generators aux.rcmOld aux.gdOld aux.pkdOld aux.vOld aux.rhoOld aux.psiOld =
      some aux.cmOld := by
  decide +kernel

/-- The `x`-coordinate of the new note commitment is `cm_x`. -/
theorem newNoteCommit_eq :
    (noteCommit generators aux.rcmNew aux.gdNew aux.pkdNew aux.vNew pub.nfOld aux.psiNew).map
      extract = some pub.cmx := by
  decide +kernel

/-- The nodes of the path that an honest prover computes from `cm_old`, from the leaf
to the root. -/
def nodes : Vector Fp 33 := #v[
    885184027463809590817797783797639138741278038055046643963032892494293342196,
    7253473261922342058131115212443174820658761699126864588296288091947299207976,
    574485271503040474910863630854533964250248781876774975847157239863304301442,
    19647244126165087490004817882816541657378338663662571987913378964557844813092,
    1348967388380064207105002694144107776380814493925088031052671041255116965106,
    5206268378748018191904168526113912450456345024569281272962176366299153932311,
    10495419829201988120193681472532172007915473927089218593127673828582755373180,
    23006745016377254149561495425796949573130642660563808271194970826746712048986,
    8315234916174084580200866982595545340688913205651654316968799679134170706020,
    25093336932884757958100165332471523217921640092296985392612192972395245146332,
    2539952252483766189330720880271511413357379642726872781245694515174899750072,
    21560651069137432663603638085193378339987025631108806312524236943477096758990,
    27547328642079443219977145192782205678042529036975566472203842376714813652504,
    305906154236445761803109522242356590911648770135623081343419386442691055623,
    11447974087908006049970838902860608739953074874541244085733274824924774978740,
    2743774532848513687635198512121493594241211237170132024678838350835539924242,
    22298948080876991102508562389453547253186972336788763814379309167576127903667,
    16345367263320329301756410805454259731281209308492729440727597424882420357260,
    15517786582844993077905250289861922411012788338473154746241665403684614950253,
    19858827979547439542139332912483297009845400426759929039239332318230884358419,
    26242483624201494895029485096465062904228472225731759011723805811639755477,
    1410208499790400323422389199803561793438373542528972928482828844796346586329,
    19736127306713823692243075762127425926708623988613571620108074839063431159624,
    15753180126425116777948702255638862228092207728073475024019490654103043409349,
    21314387617343679798049137768690424307461812828973762406710277025815094342065,
    9951149362069543328360886811696199565610624793433340054943316608137824964047,
    6150252192496377016239579655651394109925098162358635322599957823857757755399,
    8898205738032826246694292126920479355981767154005729201621037954294781227288,
    17395199696678433385006797388489056737953680767229852538807570639305624443789,
    19975048056755965167929342697817293082191315993063086200160986363062139064904,
    7148163987679510186830617080975729304699834534565023730625943810316815096244,
    4428059477236405074436803463431317097587565955519395769622379311916243906783,
    6573641514950008775085893982932439225782638352374998893729164844322075791788]

-- The kernel evaluates each level while the theorem is elaborated, and that counts
-- toward the heartbeats of the theorem.
set_option maxHeartbeats 0 in
/-- The path an honest prover computes from `cm_old` has the root `rt`. The kernel
evaluates one level at a time. -/
theorem honestNode_eq :
    honestNode generators aux.path aux.pos (extract aux.cmOld) 32 = some pub.rt :=
  (honestNode_of_steps (leaf := extract aux.cmOld) (nodes := nodes) (by decide +kernel)
    (by intro i; fin_cases i <;> decide +kernel)).trans
    (congrArg some (by decide +kernel))

/-- `nf_old` is the nullifier. -/
theorem nfOld_eq :
    pub.nfOld = deriveNullifier generators aux.nk aux.rhoOld aux.psiOld aux.cmOld := by
  decide +kernel

/-! ## The input -/

/-- The input meets the conditions of the Action statement other than diversified
address integrity. -/
theorem exceptAddressIntegrity : ExceptAddressIntegrity generators pub aux where
  oldNoteCommitmentIntegrity := by rw [oldNoteCommit_eq]; exact List.mem_cons_self
  valueCommitmentIntegrity := Inhabitant.cvNet_eq
  nullifierIntegrity := nfOld_eq
  spendAuthority := Inhabitant.rk_eq
  newNoteCommitmentIntegrity := by rw [newNoteCommit_eq]; exact List.mem_cons_self
  enableSpend := .inr rfl
  enableOutput := .inr rfl

/-- The input meets no exceptional case of Sinsemilla. -/
theorem noExceptionalCase : NoExceptionalCase generators pub aux where
  oldNoteCommit := by rw [oldNoteCommit_eq]; exact Option.some_ne_none _
  newNoteCommit h := Option.some_ne_none pub.cmx (newNoteCommit_eq.symm.trans (by rw [h]; rfl))
  commitIvk h := Option.some_ne_none ivk (commitIvk_eq.symm.trans h)
  merklePath := ⟨pub.rt, MerklePathDefined.of_honestNode honestNode_eq, .inr rfl⟩

/-- The input does not satisfy the Action statement: `Commit^ivk` is `ivk`, and
`pk_d_old` is not `[ivk] g_d_old`. -/
theorem not_statement : ¬ ActionStatement generators pub aux :=
  fun h => pkdOld_ne (h.diversifiedAddressIntegrity ivk commitIvk_eq)

/-! ## The circuits -/

/-- The circuit before NU6.2 accepts the input. -/
theorem accepts : Accepts pub aux :=
  .of_insecureUnanchored exceptAddressIntegrity noExceptionalCase commitIvk_eq pkdOld_eq

/-- The circuit before NU6.2 does not establish the Action statement: it accepts an
input that does not satisfy it. -/
theorem _root_.Orchard.Circuit.InsecurePreNu6_2.not_sound :
    ¬ ∀ (pub : PrimaryInput) (aux : AuxiliaryInput),
      Accepts pub aux → ActionStatement generators pub aux :=
  fun h => not_statement (h pub aux accepts)

/-- The circuit from NU6.2 does not accept the input. -/
theorem fixedPostNu6_2_rejects : ¬ Orchard.Circuit.FixedPostNu6_2.Accepts pub aux :=
  fun h => not_statement h.statement

/-- The circuit from NU6.3 does not accept the input, with `disableCrossAddress`
false. -/
theorem postNu6_3_rejects :
    ¬ Orchard.Circuit.PostNu6_3.Accepts { pub with disableCrossAddress := false } aux :=
  fun h => not_statement h.statement.toActionStatement

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms not_statement accepts not_sound fixedPostNu6_2_rejects postNu6_3_rejects

end Orchard.Circuit.InsecurePreNu6_2.Counterexample
