(* Unified pre-allocation, parser, rational-growth, and matrix-size DoS
   limits shared across all parsers, registries, and solvers in `lib/units`.

   Implements: UNIT_LIMITS *)
structure UnitLimits :> UNIT_LIMITS =
struct
  type t = {
    maxInputBytes : int,
    maxTokens : int,
    maxDepth : int,
    maxTerms : int,
    maxExponentNum : int,
    maxExponentDen : int,
    maxFactorBits : int,
    maxRegistryUnits : int,
    maxDefinitionLines : int,
    maxPiVars : int,
    maxVecLen : int
  }

  val default : t = {
    maxInputBytes = 1048576,
    maxTokens = 8192,
    maxDepth = 64,
    maxTerms = 256,
    maxExponentNum = 1000000,
    maxExponentDen = 10000,
    maxFactorBits = 4096,
    maxRegistryUnits = 65536,
    maxDefinitionLines = 100000,
    maxPiVars = 64,
    maxVecLen = 10000000
  }

  val strict : t = {
    maxInputBytes = 4096,
    maxTokens = 512,
    maxDepth = 16,
    maxTerms = 32,
    maxExponentNum = 1024,
    maxExponentDen = 64,
    maxFactorBits = 512,
    maxRegistryUnits = 2048,
    maxDefinitionLines = 2048,
    maxPiVars = 24,
    maxVecLen = 100000
  }

  fun validate (lim : t) =
    let
      fun check (name, v) =
        if v <= 0 then
          UnitError.fail (UnitError.InvalidArgument, name ^ " must be strictly positive")
        else ()
    in
      check ("maxInputBytes", #maxInputBytes lim);
      check ("maxTokens", #maxTokens lim);
      check ("maxDepth", #maxDepth lim);
      check ("maxTerms", #maxTerms lim);
      check ("maxExponentNum", #maxExponentNum lim);
      check ("maxExponentDen", #maxExponentDen lim);
      check ("maxFactorBits", #maxFactorBits lim);
      check ("maxRegistryUnits", #maxRegistryUnits lim);
      check ("maxDefinitionLines", #maxDefinitionLines lim);
      check ("maxPiVars", #maxPiVars lim);
      check ("maxVecLen", #maxVecLen lim)
    end
end
