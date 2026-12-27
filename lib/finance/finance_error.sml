(* Structured diagnostic error codes and exception for `lib/finance`.

   Implements: FINANCE_ERROR *)
structure FinanceError :> FINANCE_ERROR =
struct
  datatype error_code =
      InvalidCurrency
    | InvalidAmount
    | InvalidDate
    | InvalidCurve
    | InvalidSurface
    | MissingMarketData
    | InvalidContract
    | ConvergenceFailure
    | LimitExceeded
    | UnsupportedOperation

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString (c : error_code) : string =
    case c of
      InvalidCurrency => "InvalidCurrency"
    | InvalidAmount => "InvalidAmount"
    | InvalidDate => "InvalidDate"
    | InvalidCurve => "InvalidCurve"
    | InvalidSurface => "InvalidSurface"
    | MissingMarketData => "MissingMarketData"
    | InvalidContract => "InvalidContract"
    | ConvergenceFailure => "ConvergenceFailure"
    | LimitExceeded => "LimitExceeded"
    | UnsupportedOperation => "UnsupportedOperation"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, msg : string) : 'a =
    raise Error {code = code, message = msg}
end
