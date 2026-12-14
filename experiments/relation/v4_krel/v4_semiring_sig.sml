(* Semiring signatures for K-relations (Green, Karvounarakis, Tannen PODS 2007)
   and signed DBSP Z-sets (Budiu et al. VLDB 2023). *)
signature SEMIRING =
sig
  type w
  val zero : w
  val one : w
  val isZero : w -> bool
  val add : w * w -> w
  val mul : w * w -> w
  val equal : w * w -> bool
  val show : w -> string
end

signature SIGNED_SEMIRING =
sig
  include SEMIRING
  val neg : w -> w
  val sub : w * w -> w
end

signature TROPICAL_SEMIRING =
sig
  datatype w = Inf | Fin of real
  val zero : w
  val one : w
  val isZero : w -> bool
  val add : w * w -> w
  val mul : w * w -> w
  val equal : w * w -> bool
  val show : w -> string
  val inf : w
  val fin : real -> w
  val toRealOption : w -> real option
end

signature WHY_SEMIRING =
sig
  include SEMIRING
  val atom : string -> w
  val singleton : string list -> w
  val fromSets : string list list -> w
  val toSets : w -> string list list
  val minimize : w -> w
end
