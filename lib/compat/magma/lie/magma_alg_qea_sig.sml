(* Typed Magma V2.30 quantum group compatibility facade (`H112`: `MagmaAlgQEA`),
   wrapping `QUANTUM_GRP` for `U_q(g)` over `Q(q)`, Lusztig PBW and canonical
   bases, bar involution, braid actions `T_i`, crystals, and `R`-matrices.

   Area: Mathematics

   Equivalents: Magma V2.30 `H112` (`Quantum Groups`), `QuantizedUEA`,
   `BarMap`, `BraidGroupAction`, `CanonicalElements`,
   `HighestWeightRepresentation`, `CrystalGraph`, `RMatrix`. *)
signature MAGMA_ALG_QEA =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_dtm

  (* Quantized UEA handle (`QUANTUM_GRP.t`, refined via `where type`). *)
  type qea

  (* Quantized UEA element handle (`QUANTUM_GRP.elt`, refined via `where type`). *)
  type elt

  (* Canonical basis element handle (`QUANTUM_GRP.canonical_elt`, refined via `where type`). *)
  type canonical_elt

  (* Quantum highest-weight representation handle (`QUANTUM_GRP.q_rep`, refined via `where type`). *)
  type q_rep

  (* Crystal basis graph handle (`QUANTUM_GRP.crystal_graph`, refined via `where type`). *)
  type crystal_graph

  (* Quantum scalar in `Q(q)` matching `QUANTUM_GRP.q_scalar`. *)
  type q_scalar = Rational.t RatFunc.rfrac

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Construction, PBW arithmetic, canonical bases, crystals, and R-matrices ---- *)

  (* `QuantizedUEA bdg rd` constructs `U_q(g)` for semisimple root datum `rd` over `Q(q)`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `QuantizedUEA`. *)
  val QuantizedUEA : budget -> root_dtm -> qea

  (* `QuantizedUEAWithWord bdg (rd, w0Word)` constructs `U_q(g)` using reduced expression `w0Word` of `w_0`. *)
  val QuantizedUEAWithWord : budget -> root_dtm * int vector -> qea

  (* `QuantizedUEAFromName bdg name` constructs `U_q(g)` for finite semisimple Cartan name `name`. *)
  val QuantizedUEAFromName : budget -> string -> qea

  (* `RootDatum uq` returns the `ROOT_DATUM.t` of `uq`. *)
  val RootDatum : qea -> root_dtm

  (* `Rank uq` returns the semisimple rank of `uq`. *)
  val Rank : qea -> int

  (* `Generators uq` returns `(fGens, kGens, eGens)` for simple generators `F_i`, `K_i`, `E_i`. *)
  val Generators : qea -> elt list * elt list * elt list

  (* `Mul bdg (uq, x, y)` multiplies `x * y` in `uq` via Lusztig PBW straightening. *)
  val Mul : budget -> qea * elt * elt -> elt

  (* `BarMap bdg (uq, x)` applies the bar involution `q |-> q^-1`, `E_i |-> E_i`, `F_i |-> F_i`, `K_i |-> K_i^-1`. *)
  val BarMap : budget -> qea * elt -> elt

  (* `BraidGroupAction bdg (uq, i, x)` applies Lusztig braid automorphism `T_i` (`1 <= i <= Rank uq`) to `x`. *)
  val BraidGroupAction : budget -> qea * int * elt -> elt

  (* `CanonicalElements bdg (uq, beta)` returns Lusztig's canonical basis of `U_q^-(g)` at weight `beta`. *)
  val CanonicalElements :
      budget -> qea * IntInf.int vector -> (canonical_elt list, canonical_elt list) MathError.decision

  (* `HighestWeightRepresentation bdg (uq, lambda)` builds finite-dimensional irreducible `V_q(lambda)` over `Q(q)`. *)
  val HighestWeightRepresentation : budget -> qea * IntInf.int vector -> (q_rep, int) MathError.decision

  (* `CrystalGraph bdg (uq, lambda)` computes the Kashiwara crystal basis graph `B(lambda)` from canonical basis elements. *)
  val CrystalGraph : budget -> qea * IntInf.int vector -> (crystal_graph, int) MathError.decision

  (* `RMatrix bdg (uq, r1, r2)` computes the quantum `R`-matrix on `r1 (x) r2` over `Q(q)`. *)
  val RMatrix : budget -> qea * q_rep * q_rep -> (q_scalar MatCtx.mat, int) MathError.decision

  (* `CheckYangBaxter bdg (uq, r1, r2, r3)` verifies the quantum Yang-Baxter identity on `r1 (x) r2 (x) r3`. *)
  val CheckYangBaxter : budget -> qea * q_rep * q_rep * q_rep -> bool
end
