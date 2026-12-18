module

public import Orchard.Proofs.InsecurePreNu6_2
public import Orchard.Proofs.FixedPostNu6_2
public import Orchard.Proofs.PostNu6_3
public import Orchard.Proofs.Complete.HonestPath
import Halo2.Proofs.Axioms
-- `Sinsemilla.chunks` splits a message with `List.toChunks`, whose body Batteries does
-- not expose. The kernel needs it to evaluate a hash.
import all Batteries.Data.List.Basic

/-!
# A primary and an auxiliary input that every circuit accepts

Soundness would hold of a circuit that no assignment satisfies, and completeness of a
statement or a `NoExceptionalCase` that no input satisfies. This module rules both
out. `pub` and `aux` are a primary and an auxiliary input, given as numbers:

- `statement`: they satisfy the Action statement, and `statementNu6_3` the statement
  from NU6.3, with `disableCrossAddress` false.
- `noExceptionalCase`: they meet no exceptional case of Sinsemilla.
- `insecurePreNu6_2_accepts`, `fixedPostNu6_2_accepts`, and `postNu6_3_accepts`: each
  circuit accepts them, so some assignment satisfies it.

The kernel checks the first two by evaluating every hash, commitment, and scalar
multiplication of the statement on these numbers, and completeness gives the rest.

`g_d_old`, `ak`, `g_d_new`, and `pk_d_new` were chosen as small multiples of
`𝒢^Orchard`, and the scalars, the field elements, the values, the path, and the
position as small numbers. `pk_d_old`, `cm_old`, and the primary input are what the
statement computes from them.
-/

@[expose] public section

namespace Orchard.Proofs.Inhabitant
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec Orchard.Proofs
open Orchard.Proofs.Complete
open Halo2.Gadgets.Ecc.MulFixed.Cert (onCurve pt pt_ne_zero)

/-- The point with the coordinates `a`, which are on the curve. -/
def point (a : ℕ × ℕ) (h : onCurve a = true) : PointStar := ⟨pt a, pt_ne_zero h⟩

/-- The primary input. -/
def pub : PrimaryInput where
  rt := 15982719301679006515575420925274019063327623980724034824106622213468505664828
  cvNet := pt (6536475952796132787995934539431760048890997789499669975750613196036117520514,
    11707783108231944139354244759465105052771477296609298427054590487420958484605)
  nfOld := 17973159458984024488792887208054731926151743949837953232811315115030040669928
  rk := pt (2239903278621974986484093877172687200812155587012491047200501095587324751152,
    10185834539850837457927982596053938796977408463471632904680911289494247116605)
  cmx := 27205138132781337432796718522659514793952426748713584762142614572672401338119
  enableSpends := true
  enableOutputs := true

/-- The auxiliary input. -/
def aux : AuxiliaryInput where
  path := Vector.ofFn fun i => ((i.val + 1 : ℕ) : Fp)
  pos := 5
  gdOld := point (28851100625303243464392962462488200081968899535284314029896504187398298349810,
    13557732003920555618226345087059350152712523443140993347793258999315110134263)
    (by decide +kernel)
  pkdOld := point (6839126517934353435849281781411870582371387437986216798582114863031971846688,
    712205010516910130554083131970763855141877355799037513499653149153933343638)
    (by decide +kernel)
  vOld := 7
  rhoOld := 99
  psiOld := 77
  rcmOld := 31337
  cmOld := pt (255005756531074029109201439869599313741670632917976561131624768070537379079,
    13841009207996563301435046688576077610641244746930346840422138721452057154256)
  alpha := 555
  ak := point (9053795852297958036554584176245059893179329657885561716564175298400168894195,
    3694048387337989418016230476330610035158788561889758230053042707580634369740)
    (by decide +kernel)
  nk := 42
  rivk := 1234567
  gdNew := point (10106666402039864681136971992692644641479174971384049631325127358922952288788,
    20635774917633599995120395118692794079350064097859600914502904010326678134614)
    (by decide +kernel)
  pkdNew := point (13125154662414751793952363430763873491971265488213853913530071457856848011334,
    20379759608454483113004621774641797452591237994893735464147729841005005774720)
    (by decide +kernel)
  vNew := 3
  psiNew := 88
  rcmNew := 4242
  rcv := 9999

/-- `ivk` of `aux`. -/
def ivk : Fp := 6061845149949173027708048282565018955734587441341168325669583163642855534659

/-! ## What the kernel evaluates

Each theorem below is one evaluation, of a hash, a commitment, or a scalar
multiplication of the statement. -/

/-- `Commit^ivk` of `aux` is `ivk`. -/
theorem commitIvk_eq : commitIvk generators aux.rivk (extract aux.ak) aux.nk = some ivk := by
  decide +kernel

/-- `pk_d_old` is `[ivk] g_d_old`. -/
theorem pkdOld_eq : (aux.pkdOld : Point) = ivk.val • (aux.gdOld : Point) := by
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
    255005756531074029109201439869599313741670632917976561131624768070537379079,
    2949695894511791877990657910575021413858961466084016350745912454073773117635,
    9629951878852495055147812945385358908203279531546531392269252856596195092662,
    19925258558708378021958320889999904272905729260293129774003758822299968126370,
    2633653529966843621114059576676133845324652891652358456479584120813433054244,
    1424482049131048870803967329713129835921603131382237781088723422966403287688,
    19944968943332611573550562613834025622797103559163651942306085981331614424605,
    23026348460099096598554782439442302947014821469004805020695588088094750622232,
    25391472964152107872329850696536787613917806346550466031286840338322385459650,
    14246732477247936378505557952108675563013333010381330155623655768154420668875,
    7541051942503011699513589574092224306669424237888152073792561764290951579198,
    22248156081415098149024928797392152432983961226059944499802494391509379816415,
    15335594613173406880914015728205953575167097214668538234355969172271275445130,
    14858966099888677435514158212856059810093121186827746816574185766466984926120,
    18966846856545031624896036792441574089558606386514720100606021890398023906685,
    19017239571735233012622633271718420718680389014779097342750874614720948131081,
    7562986346890844923140912605795770391628528697485638908889116518239880535593,
    7707289938083638724254253158124421473393133822650575484375703642558200629008,
    22711556213397875896819767274066383076878196006852844472735770302583414612938,
    25649363393829548676948571262745916611227201774217002573269109128351401242544,
    24029229523483240859976664013291072807387225881741200675807801111812197898569,
    9567529487344291096153060584199446126558564104212475410936621852284018578121,
    11980854417066867073122050938977317262558451202556122342159906034370091690809,
    23015962375615300561245247321225215858639387437006118203470039814133850939963,
    10496588913852270696910976609199521359924760221220171236570895882500513844760,
    4301247563616280264790387467006190179183716986953052899989945179243550941575,
    10448061447113270754259537808392067843860669587984175965700682438419179060551,
    17826748393749150760616546384468687955835065640571558543971621450483879704875,
    8463922962028608277353859332019739881148823855795755258959103383990280752929,
    13587859726459978751255502306266790368523408524174475028325936130076823402774,
    8378494966261042427936542895700400758922102568855974517538768253777145825339,
    24760659036294632889769334386881770639478929271868013207224504191279274427023,
    15982719301679006515575420925274019063327623980724034824106622213468505664828]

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

/-- `cv_net` is the value commitment. -/
theorem cvNet_eq :
    pub.cvNet = valueCommit generators aux.rcv ((aux.vOld : ℤ) - (aux.vNew : ℤ)) := by
  decide +kernel

/-- `nf_old` is the nullifier. -/
theorem nfOld_eq :
    pub.nfOld = deriveNullifier generators aux.nk aux.rhoOld aux.psiOld aux.cmOld := by
  decide +kernel

/-- `rk` is the randomized key. -/
theorem rk_eq : pub.rk = randomizePublic generators aux.alpha aux.ak := by
  decide +kernel

/-! ## The statement and the hypothesis of completeness -/

/-- The input satisfies the Action statement. -/
theorem statement : ActionStatement generators pub aux where
  oldNoteCommitmentIntegrity := by rw [oldNoteCommit_eq]; exact List.mem_cons_self
  merklePathValidity := .inr (MerklePathDefined.of_honestNode honestNode_eq).merklePath
  valueCommitmentIntegrity := cvNet_eq
  nullifierIntegrity := nfOld_eq
  spendAuthority := rk_eq
  diversifiedAddressIntegrity := fun ivk' h => by
    obtain rfl : ivk' = ivk := Option.some.inj (h.symm.trans commitIvk_eq)
    exact pkdOld_eq
  newNoteCommitmentIntegrity := by rw [newNoteCommit_eq]; exact List.mem_cons_self
  enableSpend := .inr rfl
  enableOutput := .inr rfl

/-- The primary input from NU6.3, with `disableCrossAddress` false. -/
def pubNu6_3 : PrimaryInputNu6_3 := { pub with disableCrossAddress := false }

/-- The input satisfies the Action statement from NU6.3. -/
theorem statementNu6_3 : ActionStatementNu6_3 generators pubNu6_3 aux :=
  { statement with crossAddressRestriction := .inl rfl }

/-- The input meets no exceptional case of Sinsemilla. -/
theorem noExceptionalCase : NoExceptionalCase generators pub aux where
  oldNoteCommit := by rw [oldNoteCommit_eq]; exact Option.some_ne_none _
  newNoteCommit h := Option.some_ne_none pub.cmx (newNoteCommit_eq.symm.trans (by rw [h]; rfl))
  commitIvk := by rw [commitIvk_eq]; exact Option.some_ne_none _
  merklePath := ⟨pub.rt, MerklePathDefined.of_honestNode honestNode_eq, .inr rfl⟩

/-- The circuit before NU6.2 accepts the input, with an assignment that also
satisfies the constraint it lacks. -/
theorem insecurePreNu6_2_accepts : Orchard.Circuit.InsecurePreNu6_2.AcceptsAnchored pub aux :=
  .of_statement statement noExceptionalCase

/-- The circuit from NU6.2 accepts the input. -/
theorem fixedPostNu6_2_accepts : Orchard.Circuit.FixedPostNu6_2.Accepts pub aux :=
  .of_statement statement noExceptionalCase

/-- The circuit from NU6.3 accepts the input. -/
theorem postNu6_3_accepts : Orchard.Circuit.PostNu6_3.Accepts pubNu6_3 aux :=
  .of_statement statementNu6_3 noExceptionalCase

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms statement statementNu6_3 noExceptionalCase insecurePreNu6_2_accepts
  fixedPostNu6_2_accepts postNu6_3_accepts

end Orchard.Proofs.Inhabitant
