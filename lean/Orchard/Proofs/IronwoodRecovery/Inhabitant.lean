module

public import Orchard.Proofs.Inhabitant
public import Orchard.Proofs.IronwoodRecovery
import Halo2.Proofs.Axioms
-- `Sinsemilla.chunks` splits a message with `List.toChunks`, whose body Batteries does
-- not expose. The kernel needs it to evaluate a hash.
import all Batteries.Data.List.Basic

/-!
# A primary and an auxiliary input that the IronwoodJoinSplit circuit accepts

Soundness would hold of a circuit that no assignment satisfies, and completeness of a
statement that no input satisfies. This module rules both out, as
`Orchard/Proofs/Inhabitant.lean` does for the Action statement and
`Orchard/Proofs/<version>/Inhabitant.lean` for each Action circuit. `joinSplitPub` and
`joinSplitAux` are a primary and an auxiliary input, given as numbers:

- `joinSplitStatement`: they satisfy the IronwoodJoinSplit statement of `parameters`.
- `accepts`: the circuit accepts them, so some assignment satisfies it.

The kernel checks the first by evaluating every BLAKE2b-512 hash, BLAKE3 hash,
commitment, and scalar multiplication of the statement on these numbers, with
`joinSplitDerived` for the values that the conditions define, and completeness gives
the second.

Both input notes and both output notes have a value other than zero. The address of the
first input note is of `ivk_ext`, and that of the second is of `ivk_int`. The positions
are `5` and `2^31 + 6`, so the two paths meet only at the root: the last sibling of each
path is the node that the other path computes below the root.

`g_d^old`, `g_d^new`, and `pk_d^new` were chosen as small multiples of `𝒢^Orchard`, and
`sk`, the seeds, the values, `ρ^old`, the other siblings, and `SigHash` as small
numbers. The rest of the primary input is what the statement computes from them.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery.Inhabitant
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec Orchard.Proofs
open Orchard.Proofs.Inhabitant (point)
open Halo2.Gadgets.Ecc.MulFixed.Cert (pt)

/-- The 256 bits of a number, the least significant first: a seed of 32 bytes. -/
def seed (n : ℕ) : Vector Bool 256 := Vector.ofFn fun i => n.testBit i.val

/-- The primary input of the IronwoodJoinSplit statement. -/
def joinSplitPub : JoinSplitPrimaryInput where
  rtRehashed := 95149637751686956098803093953507137674184283215174574262993959512453656346787
  nfOld := #v[10576455397629334463260978505913950968796113785639083025269746719866661014644,
    8895884119475182526003983028413316500538571535357496674845168322378082345824]
  cmxNew := #v[27862104578728349601059893044170518218896994531739885008609987275781485659082,
    8081541613539494326027137842911628115923511992776769256998352446429153243286]
  vNet := ⟨9, by decide⟩
  sigHash := 12345

/-- The auxiliary input of the IronwoodJoinSplit statement. -/
def joinSplitAux : JoinSplitAuxiliaryInput where
  sk := seed 42
  path := #v[
    Vector.ofFn fun i => if i.val = 31 then
      40024224454827635034482447299061401541074398496097961622952344082211640709231
      else Fin.ofNat _ (i.val + 1),
    Vector.ofFn fun i => if i.val = 31 then
      50414037070220285223153671125882743630403916993494379773581081556461009203958
      else Fin.ofNat _ (i.val + 101)]
  pos := #v[5, 2147483654]
  internal := #v[false, true]
  rseedOld := #v[seed 11, seed 22]
  gdOld := #v[
    point (4031947393970493075842764338518893584317728711915244248552424100776926358277,
      18314106190477930756923602410809704946223947147989857283737184251506813869721)
      (by decide +kernel),
    point (28851100625303243464392962462488200081968899535284314029896504187398298349810,
      13557732003920555618226345087059350152712523443140993347793258999315110134263)
      (by decide +kernel)]
  vOld := #v[7, 9]
  rhoOld := #v[99, 98]
  gdNew := #v[
    point (9053795852297958036554584176245059893179329657885561716564175298400168894195,
      3694048387337989418016230476330610035158788561889758230053042707580634369740)
      (by decide +kernel),
    point (27130499919388372497042434185857898435377097066987732707155446930838614573146,
      17055329514988247480457166198760311745952210717636686842684595305100012394351)
      (by decide +kernel)]
  pkdNew := #v[
    pt (10106666402039864681136971992692644641479174971384049631325127358922952288788,
      20635774917633599995120395118692794079350064097859600914502904010326678134614),
    pt (13125154662414751793952363430763873491971265488213853913530071457856848011334,
      20379759608454483113004621774641797452591237994893735464147729841005005774720)]
  vNew := #v[3, 4]
  rseedNew := #v[seed 33, seed 44]

/-- The values that the conditions of the IronwoodJoinSplit statement define from the
input. -/
def joinSplitDerived : JoinSplitDerived where
  ak := 26674529487226034755423197282341969820338984407540937208010969183678498424339
  nk := 14343162526541816352494215527353425813342826060824352672557392587472181293296
  ivkExt := 6545273562889279233169311938458006039494724259100777724208928392297350143041
  ivkInt := 3642933696220172017496461936753838003152179119865103540065995000232120619228
  cmOld := #v[
    pt (5940367210093861423790137011410628555694578915770681354237135753885657736076,
      24539168736947955121894061547821968381008777539350147560706682118594554073239),
    pt (8645448628380353013688504090840598374779188685891545215985675655604377812231,
      12395955572281656739839236089308623547567278798166401097716530692349597853573)]

/-- The nodes of the path of each input, from the leaf to the root. -/
def joinSplitNodes : Vector (Vector MerkleRehash 33) 2 := #v[
  #v[
    72138552429758439693373516028638773233409724240118173768474563631044719412726,
    9162651126862778834254141634459040644396716160730431571664584146113118131315,
    72482383128753653785817932090417370506355653097323654264087135166862158622185,
    52799029289639082508385482080810815670409778110039567561093803624162341823464,
    81073832728001788488332000407945736945041900404144232434776148438440930886733,
    28365592465587389243599348641487868174926977020182895468164869429818845247421,
    78614439752860268251246638623137291436650195763212580982746769554729615196455,
    46064158090545309396069614197155036802815595024989308316664346188461714144458,
    69609691142266805995961210656525785899357105633666153746802124230416054682046,
    52718615732405620312542678783236409630950850575144732157275155198182102229278,
    105653378252241833115187151422933981223097155995692486540551680018770249271565,
    82327178239287106038772030959709415084697683808342352593553548521776585364175,
    112385300969974036533402888548388257032409489442367225513310903484202987652856,
    10386436596924319014591907134856890723485118520687117030951062561609758286536,
    83451264469834175191788578484844498879607834875943452444455474308313348835367,
    21803439608444210517651009338911238027350509862991322616325416752095214435198,
    84045836943583097521409986823263926179777060513136262200074838823625691937833,
    28569439701931006729202354902450461587178842195603476233595732939258356442605,
    49509036033672800221332315517959160899443122553738489803023422284099926473206,
    21741623918743468959333659271145449590409973878067735929911118746344310080187,
    112524823628565189256497713555839458309577077792205497657927123431260827556470,
    1595907612182556955798107634042607208857818731932107664832990642899816563214,
    29076853711657419075943131442623450211937581371899696698174679608507090844563,
    85298884882471057416442296384013485844797785327983902829060899235765409409161,
    75148699095046738973471267031611801844719680898898091764299612097366710961595,
    57092156959010972557340621317220773671673864534284945401518075931844370550271,
    19070605298611249752685197585138932097259876633888991310919454358241925972187,
    96841696679896783869579321072198088442437337452798849301354974497486885977561,
    6447438251334355440263764212450038657387498284737174526016483520742711827418,
    100514873105032037919509030521600785754620572575144512911535869838064101325568,
    55434355633415102203865430194841911699856444607977907932944000346614406415410,
    50414037070220285223153671125882743630403916993494379773581081556461009203958,
    95149637751686956098803093953507137674184283215174574262993959512453656346787],
  #v[
    59250254276672407881456267533377462168373935430148618778169917148171665768176,
    55835636029038196363283429988030563434624270900110333888753639296577685219148,
    19148062728203524131586982930364389012775650237064389567280719097027523880836,
    90512842565185540609342285593208182920269104531551842293370535874394653343221,
    86889328636717462358780570648000048774583466914346285485353444626642550957198,
    60213573341214491708210872525632862201525250517871810982073350555701693376186,
    100005268214806523817833479530709048231416922794717933277793181629111513158548,
    111477778226912453853911448252362493077683037978747455307284560464810665497228,
    114695348076905682961430339103778438667766659153586897770017662798470749344985,
    32681674275977500871620821308328613378966604400801744731690566190976639168294,
    54615994098807729797237597291685146848732657033451808235528012711264808207751,
    103691060225066520309518615157245236807995478511351117098575007508867571209614,
    32221299834074062491894935818190032906320632771274196103151106875080336081382,
    109749894148665555427173302482614143222582268120200706752327158469949002944125,
    76755134318348381793447755049779561465587415662634522026259755551095327498184,
    86786246114335989656079581253628837345572837617876529783006284716815182372702,
    55024249203184045463603742219675036081992644471183190251468837914959559892680,
    13714764463457549489874197083949647435984263513442183851409225006773443299398,
    77864906132555272856070530897804284956762594551282085571826743845368351968766,
    104253260933025546064099258909670931404609001488358495175278929320491779713910,
    34300873536004062256878201049114209825597085828926871135208493519139932650799,
    13980788640104310994786401817582206274931135961632095121697481393140184978262,
    84125026791914819343663278535685662975496060669256556436392496867390295589136,
    20823655906598662742063175505483133692592729037763003388680559088844529753597,
    105943076220955643782695826973135640573630080690819510936119311075039781113429,
    87731632208312528101843678565488183837249426814302104650593101135832100217748,
    37321108144994093976830511788550306306631096759019528984871866702564777273322,
    15791135985702536331740446104261938773616786098328572067319029006707427316414,
    78967752737601007972280634245391021757124972285992986112445369576994193278690,
    33932878890639900918902129436816058625392079212781604598906382175375976237498,
    80312415261784351131553955534220568920567197365938767515810657439229165301105,
    40024224454827635034482447299061401541074398496097961622952344082211640709231,
    95149637751686956098803093953507137674184283215174574262993959512453656346787]]

/-! ## What the kernel evaluates

Each theorem below is one evaluation, of a hash, a commitment, or a scalar
multiplication of the statement, except `rehashedRoot_of_steps`. -/

/-- The root of a path of the rehashed tree is the last of `nodes` when the first is the
leaf and each hash gives the next. Each hash is a hypothesis of its own, so that the
kernel can evaluate them one at a time. -/
theorem rehashedRoot_of_steps {params : JoinSplitParams} {path : Vector MerkleRehash 32}
    {pos : ℕ} {leaf : MerkleRehash} {nodes : Vector MerkleRehash 33} (h0 : nodes[0] = leaf)
    (steps : ∀ i : Fin 32,
      (if pos.testBit i.val then params.rehashNode i.val path[i] nodes[i.val]
        else params.rehashNode i.val nodes[i.val] path[i]) = nodes[i.val + 1]) :
    rehashedRoot params path pos leaf = nodes[32] := by
  have h : ∀ n (hn : n ≤ 32), ((List.finRange 32).take n).foldl
      (fun node (i : Fin 32) =>
        if pos.testBit i.val then params.rehashNode i.val path[i] node
        else params.rehashNode i.val node path[i]) leaf = nodes[n] := by
    intro n
    induction n with
    | zero => intro _; simpa using h0.symm
    | succ n ih =>
      intro hn
      rw [List.take_succ_eq_append_getElem (by simp; omega), List.foldl_append, ih (by omega)]
      simpa using steps ⟨n, by omega⟩
  have h32 := h 32 le_rfl
  rwa [List.take_of_length_le (by simp)] at h32

/-- `H^ask(sk)`. -/
theorem hAsk_eq : hAsk joinSplitAux.sk.toList =
    3762488071957710267440575867374394198939300663777321294578572106587602725564 := by
  decide +kernel

/-- `ak^ℙ`. -/
theorem akP_eq : akP parameters joinSplitAux =
    pt (26674529487226034755423197282341969820338984407540937208010969183678498424339,
      10289138020518300501495710265256640876801020868893646643751935827083756973144) := by
  rw [akP, hAsk_eq]
  decide +kernel

/-- `H^nk(sk)` is `nk`. -/
theorem hNk_eq : hNk joinSplitAux.sk.toList = joinSplitDerived.nk := by
  decide +kernel

/-- `rivk_ext`. -/
theorem rivkExt_eq : rivkExt joinSplitAux =
    15716677271233447044585142127561534109431956676373735838184247652677566889576 := by
  decide +kernel

/-- `Commit^ivk` under `rivk_ext` is `ivk_ext`. -/
theorem ivkExt_eq :
    commitIvk parameters.toParams (rivkExt joinSplitAux) joinSplitDerived.ak
      joinSplitDerived.nk = some joinSplitDerived.ivkExt := by
  rw [rivkExt_eq]
  decide +kernel

/-- `rivk_int`. -/
theorem rivkInt_eq : rivkInt joinSplitAux joinSplitDerived =
    12092157374209454419008497687900447183366342783970834144240645477168437354994 := by
  rw [rivkInt, rivkExt_eq]
  decide +kernel

/-- `Commit^ivk` under `rivk_int` is `ivk_int`. -/
theorem ivkInt_eq :
    commitIvk parameters.toParams (rivkInt joinSplitAux joinSplitDerived) joinSplitDerived.ak
      joinSplitDerived.nk = some joinSplitDerived.ivkInt := by
  rw [rivkInt_eq]
  decide +kernel

/-- `pk_d^old` of the first input, which is `[ivk_ext] g_d^old`. -/
theorem pkdOld_zero : pkdOld joinSplitAux joinSplitDerived 0 =
    pt (12613663910844512585649121272247570819839013465091666835235574314559702310196,
      22518535244631404794958136278159754301048388038477933976909788810785210846079) := by
  decide +kernel

/-- `ψ^old` of the first input. -/
theorem psiOld_zero : psiOld joinSplitAux 0 =
    17637807444305689746924212249524989287207960880495212912920358593890969604339 := by
  decide +kernel

/-- `rcm^old` of the first input. -/
theorem rcmOld_zero : rcmOld joinSplitAux joinSplitDerived 0 =
    23266348989333171147514842489720679737662768882406523750550615835453791853491 := by
  rw [rcmOld, pkdOld_zero, psiOld_zero]
  decide +kernel

/-- The note commitment of the first input is `cm^old`. -/
theorem oldNoteCommit_zero :
    noteCommit parameters.toParams (rcmOld joinSplitAux joinSplitDerived 0)
      joinSplitAux.gdOld[(0 : Fin 2)] (pkdOld joinSplitAux joinSplitDerived 0)
      joinSplitAux.vOld[(0 : Fin 2)] joinSplitAux.rhoOld[(0 : Fin 2)]
      (psiOld joinSplitAux 0) = some joinSplitDerived.cmOld[(0 : Fin 2)] := by
  rw [rcmOld_zero, pkdOld_zero, psiOld_zero]
  decide +kernel

-- The kernel evaluates each hash while the theorem is elaborated, and that counts
-- toward the heartbeats of the theorem.
set_option maxHeartbeats 0 in
/-- The path of the first input has the root `rt^rehashed`. The kernel evaluates one
hash at a time. -/
theorem rehashedRoot_zero :
    rehashedRoot parameters joinSplitAux.path[(0 : Fin 2)] joinSplitAux.pos[(0 : Fin 2)]
      (parameters.rehashLeaf (extract joinSplitDerived.cmOld[(0 : Fin 2)])
        joinSplitAux.rhoOld[(0 : Fin 2)]) = joinSplitPub.rtRehashed :=
  (rehashedRoot_of_steps (nodes := joinSplitNodes[(0 : Fin 2)]) (by decide +kernel)
    (by intro i; fin_cases i <;> decide +kernel)).trans (by decide +kernel)

/-- `nf^old` of the first input is the nullifier. -/
theorem nfOld_zero :
    joinSplitPub.nfOld[(0 : Fin 2)] =
      deriveNullifier parameters.toParams joinSplitDerived.nk joinSplitAux.rhoOld[(0 : Fin 2)]
        (psiOld joinSplitAux 0) joinSplitDerived.cmOld[(0 : Fin 2)] := by
  rw [psiOld_zero]
  decide +kernel

/-- `ψ^new` of the first output. -/
theorem psiNew_zero : psiNew joinSplitPub joinSplitAux 0 =
    15199844998276479160712153870614287201391021817672014635905346129833044666420 := by
  decide +kernel

/-- `rcm^new` of the first output. -/
theorem rcmNew_zero : rcmNew joinSplitPub joinSplitAux 0 =
    872067664409452118563712280737271164782505353825334650002038211085361912551 := by
  rw [rcmNew, psiNew_zero]
  decide +kernel

/-- The `x`-coordinate of the note commitment of the first output is `cm^new_x`. -/
theorem newNoteCommit_zero :
    (noteCommit parameters.toParams (rcmNew joinSplitPub joinSplitAux 0)
      joinSplitAux.gdNew[(0 : Fin 2)] joinSplitAux.pkdNew[(0 : Fin 2)]
      joinSplitAux.vNew[(0 : Fin 2)] joinSplitPub.nfOld[(0 : Fin 2)]
      (psiNew joinSplitPub joinSplitAux 0)).map extract =
        some joinSplitPub.cmxNew[(0 : Fin 2)] := by
  rw [rcmNew_zero, psiNew_zero]
  decide +kernel

/-- `pk_d^old` of the second input, which is `[ivk_int] g_d^old`. -/
theorem pkdOld_one : pkdOld joinSplitAux joinSplitDerived 1 =
    pt (26927328221843358907373246584976456772547941133241740347589949719027683822648,
      21389341416361109698415458605137250364707292093471859354036285876150744707984) := by
  decide +kernel

/-- `ψ^old` of the second input. -/
theorem psiOld_one : psiOld joinSplitAux 1 =
    19406043221764431366644123799315308126426429884374848531683973753464047246500 := by
  decide +kernel

/-- `rcm^old` of the second input. -/
theorem rcmOld_one : rcmOld joinSplitAux joinSplitDerived 1 =
    26669751572816144299568132344769359161730932873387108199624820197795632846280 := by
  rw [rcmOld, pkdOld_one, psiOld_one]
  decide +kernel

/-- The note commitment of the second input is `cm^old`. -/
theorem oldNoteCommit_one :
    noteCommit parameters.toParams (rcmOld joinSplitAux joinSplitDerived 1)
      joinSplitAux.gdOld[(1 : Fin 2)] (pkdOld joinSplitAux joinSplitDerived 1)
      joinSplitAux.vOld[(1 : Fin 2)] joinSplitAux.rhoOld[(1 : Fin 2)]
      (psiOld joinSplitAux 1) = some joinSplitDerived.cmOld[(1 : Fin 2)] := by
  rw [rcmOld_one, pkdOld_one, psiOld_one]
  decide +kernel

-- The kernel evaluates each hash while the theorem is elaborated, and that counts
-- toward the heartbeats of the theorem.
set_option maxHeartbeats 0 in
/-- The path of the second input has the root `rt^rehashed`. The kernel evaluates one
hash at a time. -/
theorem rehashedRoot_one :
    rehashedRoot parameters joinSplitAux.path[(1 : Fin 2)] joinSplitAux.pos[(1 : Fin 2)]
      (parameters.rehashLeaf (extract joinSplitDerived.cmOld[(1 : Fin 2)])
        joinSplitAux.rhoOld[(1 : Fin 2)]) = joinSplitPub.rtRehashed :=
  (rehashedRoot_of_steps (nodes := joinSplitNodes[(1 : Fin 2)]) (by decide +kernel)
    (by intro i; fin_cases i <;> decide +kernel)).trans (by decide +kernel)

/-- `nf^old` of the second input is the nullifier. -/
theorem nfOld_one :
    joinSplitPub.nfOld[(1 : Fin 2)] =
      deriveNullifier parameters.toParams joinSplitDerived.nk joinSplitAux.rhoOld[(1 : Fin 2)]
        (psiOld joinSplitAux 1) joinSplitDerived.cmOld[(1 : Fin 2)] := by
  rw [psiOld_one]
  decide +kernel

/-- `ψ^new` of the second output. -/
theorem psiNew_one : psiNew joinSplitPub joinSplitAux 1 =
    14385925790774094202208315076839552259304278135879676700104163959840555621012 := by
  decide +kernel

/-- `rcm^new` of the second output. -/
theorem rcmNew_one : rcmNew joinSplitPub joinSplitAux 1 =
    21540539121695296304080301563981823662916812395131674080354057029073478711798 := by
  rw [rcmNew, psiNew_one]
  decide +kernel

/-- The `x`-coordinate of the note commitment of the second output is `cm^new_x`. -/
theorem newNoteCommit_one :
    (noteCommit parameters.toParams (rcmNew joinSplitPub joinSplitAux 1)
      joinSplitAux.gdNew[(1 : Fin 2)] joinSplitAux.pkdNew[(1 : Fin 2)]
      joinSplitAux.vNew[(1 : Fin 2)] joinSplitPub.nfOld[(1 : Fin 2)]
      (psiNew joinSplitPub joinSplitAux 1)).map extract =
        some joinSplitPub.cmxNew[(1 : Fin 2)] := by
  rw [rcmNew_one, psiNew_one]
  decide +kernel

/-! ## The statement and the circuit -/

/-- The input satisfies the IronwoodJoinSplit statement. -/
theorem joinSplitStatement : JoinSplitStatement parameters joinSplitPub joinSplitAux :=
  ⟨joinSplitDerived, {
    spendValidatingKey := by rw [akP_eq]; decide +kernel
    ak := by rw [akP_eq]; decide +kernel
    nk := hNk_eq.symm
    ivkExt := ivkExt_eq
    ivkInt := ivkInt_eq
    ivkExtNonzero := by decide +kernel
    ivkIntNonzero := by decide +kernel
    oldNoteCommitment := Fin.forall_fin_two.2 ⟨oldNoteCommit_zero, oldNoteCommit_one⟩
    merklePath := Fin.forall_fin_two.2 ⟨.inr rehashedRoot_zero, .inr rehashedRoot_one⟩
    nullifier := Fin.forall_fin_two.2 ⟨nfOld_zero, nfOld_one⟩
    newNoteCommitment := Fin.forall_fin_two.2 ⟨newNoteCommit_zero, newNoteCommit_one⟩
    balance := by decide }⟩

/-- The IronwoodJoinSplit circuit accepts the input. -/
theorem accepts : Accepts joinSplitPub joinSplitAux :=
  .of_statement joinSplitStatement

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms
  Orchard.Circuit.IronwoodRecovery.Inhabitant.joinSplitStatement
  Orchard.Circuit.IronwoodRecovery.Inhabitant.accepts

end Orchard.Circuit.IronwoodRecovery.Inhabitant
