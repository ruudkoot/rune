(* Unified pre-allocation, parser, rational-growth, and matrix-size DoS
   limits shared across all parsers, registries, and solvers in `lib/units`.

   Area: Science and engineering *)
signature UNIT_LIMITS =
sig
  (* Resource bounds enforced before allocating or iterating on untrusted inputs. *)
  type t = {
    maxInputBytes : int,      (* Maximum UTF-8 byte length of a unit expression or definition source. *)
    maxTokens : int,          (* Maximum lexer tokens accepted per unit expression. *)
    maxDepth : int,           (* Maximum parenthesized nesting or recursive definition depth. *)
    maxTerms : int,           (* Maximum distinct unit or dimension factors in a compound expression. *)
    maxExponentNum : int,     (* Maximum absolute numerator of a rational dimension or unit exponent. *)
    maxExponentDen : int,     (* Maximum denominator of a rational dimension or unit exponent. *)
    maxFactorBits : int,      (* Maximum bit length of `IntInf` numerators/denominators in exact unit factors. *)
    maxRegistryUnits : int,   (* Maximum total unit definitions permitted in one `UnitRegistry.t`. *)
    maxDefinitionLines : int, (* Maximum lines accepted by `UnitRegistry.loadDefinitions`. *)
    maxPiVars : int,          (* Maximum physical variables accepted by `DimAnalysis.buckinghamPi`. *)
    maxVecLen : int           (* Maximum element count accepted by `QuantityVec` constructors. *)
  }

  (* Generous production defaults (`maxInputBytes = 1048576`, `maxTokens = 8192`, `maxDepth = 64`, `maxFactorBits = 4096`). *)
  val default : t

  (* Tight limits suitable for untrusted network or user-supplied unit strings (`maxInputBytes = 4096`, `maxDepth = 16`, `maxFactorBits = 512`). *)
  val strict : t

  (* `validate lim` verifies that every field of `lim` is strictly positive; raises `UnitError.Error` with `InvalidArgument` otherwise. *)
  val validate : t -> unit
end
