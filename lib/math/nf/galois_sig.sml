(* Galois group computation (Allombert weakly-super-solvable `galoisinit`,
   Stauduhar `polgalois` + `galdata`/`galpol` readers), group structure,
   character tables, Artin resolvents, fixed fields, and subgroup/subfield
   lattices.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `galoisinit`, `polgalois`, `galoisidentify`,
   `galoisgetgroup`, `galoisgetname`, `galoisgetpol`, `galoisisabelian`,
   `galoisisnormal`, `galoisorder`, `galoisconjclasses`, `galoischartable`,
   `galoischarpoly`, `galoischardet`, `galoissubgroups`, `galoissubfields`,
   `galoisfixedfield`, `galoispermtopol`, `galoissplittinginit`,
   `galoissubcyclo`, `galoisexport`, `nfresolvent`. *)
signature GALOIS =
sig
  (* ---- Types ---- *)

  (* Galois group handle for a weakly-super-solvable Galois extension (`galoisinit`). *)
  type t

  (* Subgroup represented by generators and relative orders. *)
  type subgroup = {
    gens : Perm.t list,
    orders : int list
  }

  (* Transitive group identification `(order, signature, indexInDeg, name)`. *)
  type group_id = {
    order : int,
    sign : int,
    index : int,
    name : string
  }

  (* Character table of finite group `G`: conjugacy class sizes and character values (as cyclotomic polynomials or `ComplexBall.t`). *)
  type char_table = {
    conjClasses : Perm.t list list,
    table : ComplexBall.t vector vector
  }

  (* Pure external table lookup hook for `galdata` (`polGalois`) and `galpol` (`getGroup`/`getName`/`getPol`). *)
  type gal_hook = {
    readBytes : string -> Word8Vector.vector option,
    readNames : int -> string vector option,
    readPolText : int * int * string -> string option
  }

  (* ---- Galois group computation and database queries ---- *)

  (* `init (poly, primeOpt)` computes the Galois group `t` of Galois polynomial `poly` via Allombert's p-adic algorithm.

     Returns `NONE` if `poly` is not Galois over `Q` or not weakly super-solvable.

     Equivalents: PARI/GP `galoisinit`. *)
  val init : IntPoly.t * IntInf.int option -> t option

  (* `splittingInit (poly, degBoundOpt)` computes the Galois group of the splitting field of arbitrary irreducible `poly`.

     Equivalents: PARI/GP `galoissplittinginit`. *)
  val splittingInit : IntPoly.t * int option -> t

  (* `polGalois (hookOpt, poly)` identifies the Galois group of irreducible `poly` (built-in for `deg <= 7`, `galdata` via `hookOpt` for `8 <= deg <= 11`).

     Equivalents: PARI/GP `polgalois`. *)
  val polGalois : gal_hook option * IntPoly.t -> group_id

  (* `identify g` returns the GAP/PARI abstract group ID `(order, index)` of `g`.

     Equivalents: PARI/GP `galoisidentify`. *)
  val identify : t -> int * int

  (* `getGroup (hookOpt, order, index)` retrieves generators of abstract group `(order, index)` from `galpol` via `hookOpt` or built-in tables.

     Equivalents: PARI/GP `galoisgetgroup`. *)
  val getGroup : gal_hook option * int * int -> Perm.t list

  (* `getName (hookOpt, order, index)` returns the human-readable name of group `(order, index)` from `galpol` via `hookOpt` or built-in tables.

     Equivalents: PARI/GP `galoisgetname`. *)
  val getName : gal_hook option * int * int -> string

  (* `getPol (hookOpt, order, index, subIndexOpt)` returns a realization polynomial for group `(order, index)` from `galpol` via `hookOpt` or built-in tables.

     Equivalents: PARI/GP `galoisgetpol`. *)
  val getPol : gal_hook option * int * int * int option -> IntPoly.t

  (* ---- Group structure, characters, subgroups, and fixed fields ---- *)

  (* `group g` returns the list of permutation elements of `g`.

     Equivalents: PARI/GP `.group`, `.gen`, `.orders`. *)
  val group : t -> Perm.t list

  (* `order g` returns `|g|`.

     Equivalents: PARI/GP `galoisorder`. *)
  val order : t -> int

  (* `isAbelian g` tests whether `g` is abelian.

     Equivalents: PARI/GP `galoisisabelian`. *)
  val isAbelian : t -> bool

  (* `isNormal (g, sub)` tests whether subgroup `sub` is normal in `g`.

     Equivalents: PARI/GP `galoisisnormal`. *)
  val isNormal : t * subgroup -> bool

  (* `conjClasses g` partitions `g` into conjugacy classes.

     Equivalents: PARI/GP `galoisconjclasses`. *)
  val conjClasses : t -> Perm.t list list

  (* `charTable prec g` computes the complex character table of `g` at `prec` bits.

     Equivalents: PARI/GP `galoischartable`. *)
  val charTable : int -> t -> char_table

  (* `charPoly prec (g, chi, elem)` computes the characteristic polynomial of `elem` in representation with character `chi`.

     Equivalents: PARI/GP `galoischarpoly`. *)
  val charPoly : int -> t * ComplexBall.t vector * Perm.t -> ComplexBall.t PolyCtx.poly

  (* `charDet prec (g, chi)` computes the determinant 1-dimensional character `det(chi)`.

     Equivalents: PARI/GP `galoischardet`. *)
  val charDet : int -> t * ComplexBall.t vector -> ComplexBall.t vector

  (* `subgroups g` enumerates all subgroups of `g`.

     Equivalents: PARI/GP `galoissubgroups`. *)
  val subgroups : t -> subgroup list

  (* `fixedField (g, sub)` computes a defining polynomial and embedding of the fixed field `K^sub`.

     Equivalents: PARI/GP `galoisfixedfield`. *)
  val fixedField : t * subgroup -> IntPoly.t * RatPoly.t

  (* `subfields g` returns defining polynomials and embeddings of all subfields of `K`.

     Equivalents: PARI/GP `galoissubfields`. *)
  val subfields : t -> (IntPoly.t * RatPoly.t) list

  (* `permToPol (g, perm)` converts Galois permutation `perm` into the corresponding automorphism polynomial in `Q[x]`.

     Equivalents: PARI/GP `galoispermtopol`. *)
  val permToPol : t * Perm.t -> RatPoly.t

  (* `subcyclo (znGroup, subgroup)` constructs the fixed subfield of `Q(zeta_n)` for subgroup `H <= (Z/nZ)^*`.

     Equivalents: PARI/GP `galoissubcyclo`. *)
  val subcyclo : ZnStar.group * AbelianGroup.subgroup -> IntPoly.t

  (* `export (g, format)` exports `g` as a GAP (`"gap"`) or Magma (`"magma"`) permutation group string.

     Equivalents: PARI/GP `galoisexport`. *)
  val export : t * string -> string

  (* `nfResolvent (poly, invariantSpec)` computes a Galois resolvent polynomial of `poly` (Stauduhar/absolute resolvents).

     Equivalents: PARI/GP `nfresolvent`. *)
  val nfResolvent : IntPoly.t * int -> IntPoly.t
end
