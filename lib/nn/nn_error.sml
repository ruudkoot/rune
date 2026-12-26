(* Structured error codes, exception payload, and diagnostic helpers for `lib/nn`.

   Implements: NN_ERROR *)
structure NnError :> NN_ERROR =
struct
  datatype error_code =
      ShapeMismatch
    | DtypeMismatch
    | InvalidArgument
    | MissingParameter
    | FormatError
    | LimitExceeded
    | UnsupportedOp
    | NumericalError
    | IoError

  type info = {code : error_code, opName : string, message : string}

  exception Error of info
  exception NnError = Error

  fun codeToString (c : error_code) : string =
    case c of
      ShapeMismatch => "ShapeMismatch"
    | DtypeMismatch => "DtypeMismatch"
    | InvalidArgument => "InvalidArgument"
    | MissingParameter => "MissingParameter"
    | FormatError => "FormatError"
    | LimitExceeded => "LimitExceeded"
    | UnsupportedOp => "UnsupportedOp"
    | NumericalError => "NumericalError"
    | IoError => "IoError"

  fun opName ({opName = name, ...} : info) : string = name

  fun message ({message = msg, ...} : info) : string = msg

  fun format ({code, opName = name, message = msg} : info) : string =
    if name = "" then "[" ^ codeToString code ^ "] " ^ msg
    else "[" ^ codeToString code ^ "] " ^ name ^ ": " ^ msg

  fun fail (code : error_code, name : string, msg : string) : 'a =
    raise Error {code = code, opName = name, message = msg}

  fun shapeError (name : string, msg : string) : 'a =
    fail (ShapeMismatch, name, msg)

  fun dtypeError (name : string, msg : string) : 'a =
    fail (DtypeMismatch, name, msg)

  fun argError (name : string, msg : string) : 'a =
    fail (InvalidArgument, name, msg)

  fun paramError (name : string, msg : string) : 'a =
    fail (MissingParameter, name, msg)

  fun formatError (name : string, msg : string) : 'a =
    fail (FormatError, name, msg)

  fun limitError (name : string, msg : string) : 'a =
    fail (LimitExceeded, name, msg)

  fun unsupportedError (name : string, msg : string) : 'a =
    fail (UnsupportedOp, name, msg)

  fun numericalError (name : string, msg : string) : 'a =
    fail (NumericalError, name, msg)

  fun ioError (name : string, msg : string) : 'a =
    fail (IoError, name, msg)
end
