(* Structured diagnostic error codes, payload type, exception, and failure
   helpers for `lib/autograd`.

   Implements: AUTOGRAD_ERROR *)
structure AutogradError :> AUTOGRAD_ERROR =
struct
  datatype error_code =
      NotScalarLoss
    | TapeClosed
    | DtypeMismatch
    | UnsupportedDtype
    | ShapeMismatch
    | NonFiniteGradient
    | DegenerateSpectrum
    | GradCheckFailed
    | InvalidArgument

  type info = {code : error_code, message : string}

  exception Error of info
  exception AutogradError = Error

  fun codeToString (c : error_code) : string =
    case c of
      NotScalarLoss => "NotScalarLoss"
    | TapeClosed => "TapeClosed"
    | DtypeMismatch => "DtypeMismatch"
    | UnsupportedDtype => "UnsupportedDtype"
    | ShapeMismatch => "ShapeMismatch"
    | NonFiniteGradient => "NonFiniteGradient"
    | DegenerateSpectrum => "DegenerateSpectrum"
    | GradCheckFailed => "GradCheckFailed"
    | InvalidArgument => "InvalidArgument"

  fun message ({message = msg, ...} : info) : string = msg

  fun format ({code, message = msg} : info) : string =
    "[" ^ codeToString code ^ "] " ^ msg

  fun fail (code : error_code, msg : string) : 'a =
    raise Error {code = code, message = msg}
end
