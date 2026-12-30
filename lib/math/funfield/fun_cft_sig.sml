(* Global function field class field theory: ray divisor class groups
   `Cl_m(F)` modulo effective modulus `m`, norm groups, conductors, Artin
   reciprocity, cyclic Kummer and Artin-Schreier extensions, and explicit
   abelian extensions of global function fields.

   Area: Mathematics

   Equivalents: Magma V2.30 H47 `RayClassGroup`, `RayResidueRing`,
   `AbelianExtension`, `Conductor`, `NormGroup`, `ArtinMap`, `KummerExtension`,
   `ArtinSchreierExtension`, `DegreeOfExactConstantField`, `Genus`. *)
signature FUN_CFT =
sig
  (* ---- Types ---- *)

  (* Ray divisor class group `Cl_m(F)` modulo effective modulus divisor `m`. *)
  type 'a ray_class_group = {
    field : 'a AlgFunField.field,                            (* Parent global function field `F / F_q`. *)
    modulus : 'a Divisor.divisor,                            (* Effective modulus divisor `m >= 0`. *)
    group : AbelianGroup.t,                                  (* Abelian group `Z (+) Cl_m^0(F)` (or finite quotient). *)
    finitePart : AbelianGroup.t,                             (* Degree-0 ray class group `Cl_m^0(F)`. *)
    fromDivisor : ('a Divisor.divisor, AbelianGroup.elt) MathMap.hom, (* Ray class map on divisors coprime to `m`. *)
    toDivisor : (AbelianGroup.elt, 'a Divisor.divisor) MathMap.hom    (* Representative lift into `Div_m(F)`. *)
  }

  (* Abelian extension `E / F` described by a finite-index subgroup of `Cl_m(F)`. *)
  type 'a abelian_ext = {
    baseField : 'a AlgFunField.field,                        (* Base global function field `F`. *)
    modulus : 'a Divisor.divisor,                            (* Defining modulus `m`. *)
    conductor : 'a Divisor.divisor,                          (* Exact minimal conductor `f(E / F) <= m`. *)
    galoisGroup : AbelianGroup.t,                            (* Abelian Galois group `Gal(E / F) = Cl_m(F) / U`. *)
    degree : int,                                            (* Extension degree `[E : F]`. *)
    exactConstDeg : int,                                     (* Constant field extension degree `[K_E : K_F]`. *)
    genus : int,                                             (* Exact genus `g(E)` via conductor-discriminant formula. *)
    artinMap : ('a Divisor.divisor, AbelianGroup.elt) MathMap.hom (* Artin reciprocity map `Div_f(F) -> Gal(E / F)`. *)
  }

  (* ---- Ray class groups and reciprocity ---- *)

  (* `rayResidueRing (f, m)` computes the multiplicative unit group `(O_m / m)^*` for effective modulus divisor `m`.

     Raises: `MathError.Error` with `Domain`, `Unsupported`, or `Budget` if `m` is not effective or `f` is not global.

     Equivalents: Magma V2.30 H47 `RayResidueRing`. *)
  val rayResidueRing : 'a AlgFunField.field * 'a Divisor.divisor -> AbelianGroup.t

  (* `rayClassGroup (f, m)` computes the ray divisor group `Cl_m(F)` and degree-0 ray class group `Cl_m^0(F)` modulo effective `m`.

     Raises: `MathError.Error` with `Domain`, `Unsupported`, or `Budget` on invalid `m`, non-global `f`, or budget overflow.

     Equivalents: Magma V2.30 H47 `RayClassGroup`. *)
  val rayClassGroup : 'a AlgFunField.field * 'a Divisor.divisor -> 'a ray_class_group

  (* `abelianExtension (rcg, subgroupGens)` builds the class-field descriptor `E / F` corresponding to `rcg / <subgroupGens>`.

     Raises: `MathError.Error` with `Domain` if the quotient is infinite.

     Equivalents: Magma V2.30 H47 `AbelianExtension`. *)
  val abelianExtension : 'a ray_class_group * AbelianGroup.elt list -> 'a abelian_ext

  (* `conductor ext` returns the exact minimal conductor divisor `f(E / F)` of `ext`.

     Equivalents: Magma V2.30 H47 `Conductor`. *)
  val conductor : 'a abelian_ext -> 'a Divisor.divisor

  (* `artinMap (ext, d)` evaluates the Artin reciprocity symbol `(d, E/F)` in `Gal(E/F)` for divisor `d` coprime to `conductor ext`.

     Raises: `MathError.Error` with `Domain` if support of `d` meets `conductor ext`. *)
  val artinMap : 'a abelian_ext * 'a Divisor.divisor -> AbelianGroup.elt

  (* `normGroup (tower, m)` computes the norm subgroup `N_{E/F}(Cl_{m_E}(E))` inside `Cl_m(F)` for finite abelian tower `E / F`.

     Equivalents: Magma V2.30 H47 `NormGroup`. *)
  val normGroup : 'a AlgFunField.tower_ext * 'a Divisor.divisor -> {rcg : 'a ray_class_group, normSubgroup : AbelianGroup.subgroup}

  (* ---- Explicit cyclic Kummer, Artin-Schreier, and abelian realizations ---- *)

  (* `kummerExtension (f, n, a, genName)` constructs the cyclic Kummer extension `F(a^(1/n))` when `gcd(n, char F) = 1` and `F` contains `mu_n`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Unsupported` on invalid `n` or `a`.

     Equivalents: Magma V2.30 H47 `KummerExtension`. *)
  val kummerExtension : 'a AlgFunField.field * int * 'a AlgFunField.elt * string -> 'a AlgFunField.tower_ext

  (* `artinSchreierExtension (f, a, genName)` constructs the cyclic degree-`p` Artin-Schreier extension `F[z]/(z^p - z - a)` in char `p`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Unsupported` if `char F = 0` or `z^p - z - a` splits over `F`.

     Equivalents: Magma V2.30 H47 `ArtinSchreierExtension`. *)
  val artinSchreierExtension : 'a AlgFunField.field * 'a AlgFunField.elt * string -> 'a AlgFunField.tower_ext

  (* `explicitAbelianField (ext, genName)` computes an explicit defining tower `E / F` realizing class field `ext`.

     Raises: `MathError.Error` with `Unsupported` or `Budget` if realization exceeds budget.

     Equivalents: Magma V2.30 H47 `FunctionField(A)`. *)
  val explicitAbelianField : 'a abelian_ext * string -> 'a AlgFunField.tower_ext
end
