(* Structured error taxonomy, mathematical rigor markers, and proof-status
   types shared across all `lib/math/*` libraries. *)

structure MathError :> MATH_ERROR =
struct
  datatype kind =
      Domain
    | DivByZero
    | Singular
    | NotPrime
    | NotIrreducible
    | DimensionMismatch
    | RingMismatch
    | Precision
    | Budget
    | DataMissing
    | Unsupported

  exception Error of {kind : kind, oper : string, msg : string}

  datatype provenance =
      Proven
    | Probable

  datatype grh_status =
      Unconditional
    | AssumedGRH

  datatype rigor =
      Certified
    | Heuristic

  fun raiseError (kind : kind, oper : string, msg : string) : 'a =
    raise Error {kind = kind, oper = oper, msg = msg}

  fun kindToString (k : kind) : string =
    case k of
      Domain => "domain"
    | DivByZero => "div-by-zero"
    | Singular => "singular"
    | NotPrime => "not-prime"
    | NotIrreducible => "not-irreducible"
    | DimensionMismatch => "dimension-mismatch"
    | RingMismatch => "ring-mismatch"
    | Precision => "precision"
    | Budget => "budget"
    | DataMissing => "data-missing"
    | Unsupported => "unsupported"

  fun format ({kind, oper, msg} : {kind : kind, oper : string, msg : string}) : string =
    let
      val kStr = kindToString kind
    in
      if String.size oper = 0 then kStr ^ ": " ^ msg
      else oper ^ " [" ^ kStr ^ "]: " ^ msg
    end
end
