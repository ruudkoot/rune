(* First-class immutable mathematical maps, structure-preserving homomorphisms,
   and bijective isomorphisms with optional preimage/section, kernel, and image
   witnesses across all `lib/math/*` algebraic domains.

   Area: Mathematics

   Equivalents: Magma `map`, `pmap`, `hom`, `Kernel`, `Image`, `Domain`,
   `Codomain`, `@@`; SageMath `Morphism`, `RingHomomorphism`,
   `GroupHomomorphism`. *)
signature MATH_MAP =
sig
  (* ---- Types ---- *)

  (* Algebraic category preserved by a homomorphism. *)
  datatype hom_kind =
      GeneralMap     (* Set-theoretic or partial map without algebraic structure. *)
    | GroupHom       (* Group homomorphism preserving product and identity. *)
    | RingHom        (* Unital ring homomorphism preserving `+`, `*`, `1`. *)
    | FieldHom       (* Field embedding preserving field operations. *)
    | ModuleHom      (* `R`-linear module homomorphism. *)
    | AlgebraHom     (* `R`-algebra homomorphism. *)
    | SchemeMap      (* Morphism or rational map of algebraic schemes. *)

  (* General (possibly partial) mathematical map `D -> C` with optional preimage. *)
  type ('a, 'b) map = {
    domainName : string,
    codomainName : string,
    applyOpt : 'a -> 'b option,
    preimageOpt : ('b -> 'a option) option
  }

  (* First-class homomorphism carrying structural metadata and optional witnesses. *)
  type ('a, 'b) hom = {
    kind : hom_kind,
    map : ('a, 'b) map,
    isInjectiveOpt : bool option,
    isSurjectiveOpt : bool option,
    kernelGensOpt : 'a list option,
    imageGensOpt : 'b list option
  }

  (* First-class bijective isomorphism with explicit forward and backward homomorphisms. *)
  type ('a, 'b) iso = {
    forward : ('a, 'b) hom,
    backward : ('b, 'a) hom
  }

  (* ---- Construction ---- *)

  (* `totalMap {domainName, codomainName, apply, preimageOpt}` builds a total mathematical map. *)
  val totalMap : {
    domainName : string,
    codomainName : string,
    apply : 'a -> 'b,
    preimageOpt : ('b -> 'a option) option
  } -> ('a, 'b) map

  (* `partialMap {domainName, codomainName, applyOpt, preimageOpt}` builds a partial mathematical map. *)
  val partialMap : {
    domainName : string,
    codomainName : string,
    applyOpt : 'a -> 'b option,
    preimageOpt : ('b -> 'a option) option
  } -> ('a, 'b) map

  (* `identityMap name` returns the identity map on domain `name`. *)
  val identityMap : string -> ('a, 'a) map

  (* `makeHom {kind, map, isInjectiveOpt, isSurjectiveOpt, kernelGensOpt, imageGensOpt}` builds a homomorphism. *)
  val makeHom : {
    kind : hom_kind,
    map : ('a, 'b) map,
    isInjectiveOpt : bool option,
    isSurjectiveOpt : bool option,
    kernelGensOpt : 'a list option,
    imageGensOpt : 'b list option
  } -> ('a, 'b) hom

  (* `identityHom (kind, name)` returns the identity homomorphism of category `kind` on `name`. *)
  val identityHom : hom_kind * string -> ('a, 'a) hom

  (* `makeIso (fwd, bwd)` constructs an isomorphism from mutually inverse homomorphisms `fwd` and `bwd`. *)
  val makeIso : ('a, 'b) hom * ('b, 'a) hom -> ('a, 'b) iso

  (* ---- Evaluation, preimage, and composition ---- *)

  (* `apply (m, x)` evaluates `m` at `x`.

     Raises: `MathError.Error` with `Domain` if `x` is outside the domain of definition. *)
  val apply : ('a, 'b) map * 'a -> 'b

  (* `applyHom (h, x)` evaluates homomorphism `h` at `x`.

     Raises: `MathError.Error` with `Domain` if `x` is outside the domain of definition. *)
  val applyHom : ('a, 'b) hom * 'a -> 'b

  (* `preimage (m, y)` computes a preimage of `y` under `m` when a section/preimage oracle is present.

     Raises: `MathError.Error` with `Unsupported` if `m` carries no preimage function. *)
  val preimage : ('a, 'b) map * 'b -> 'a option

  (* `preimageHom (h, y)` computes a preimage of `y` under homomorphism `h`.

     Raises: `MathError.Error` with `Unsupported` if `h` carries no preimage function. *)
  val preimageHom : ('a, 'b) hom * 'b -> 'a option

  (* `composeMap (f, g)` returns the sequential composition `x |-> g (f x)` (diagrammatic right-action order matching Magma `f * g`).

     Equivalents: Magma `*` on maps. *)
  val composeMap : ('a, 'b) map * ('b, 'c) map -> ('a, 'c) map

  (* `composeHom (f, g)` returns the diagrammatic composite homomorphism `x |-> g (f x)`. *)
  val composeHom : ('a, 'b) hom * ('b, 'c) hom -> ('a, 'c) hom

  (* `invertIso iso` swaps `forward` and `backward` of `iso`. *)
  val invertIso : ('a, 'b) iso -> ('b, 'a) iso

  (* `composeIso (i1, i2)` composes isomorphisms `i1 : A -> B` and `i2 : B -> C`. *)
  val composeIso : ('a, 'b) iso * ('b, 'c) iso -> ('a, 'c) iso

  (* `verifyIsoOn (eqA, eqB) (iso, sampleA, sampleB)` checks `bwd (fwd a) = a` and `fwd (bwd b) = b` on sample lists. *)
  val verifyIsoOn : (('a * 'a -> bool) * ('b * 'b -> bool)) -> ('a, 'b) iso * 'a list * 'b list -> bool
end
