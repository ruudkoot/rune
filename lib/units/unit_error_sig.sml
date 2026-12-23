(* Structured diagnostic error taxonomy, source spans, and caret-underlined
   formatting shared across `lib/units` and all sibling bridge libraries.

   Area: Science and engineering *)
signature UNIT_ERROR =
sig
  (* Machine-readable classification of unit, dimensional, parser, and resource errors. *)
  datatype code =
      DimensionMismatch    (* Incompatible physical dimensions in addition, comparison, or conversion. *)
    | KindMismatch         (* Incompatible ISO 80000 quantity kinds (e.g., Torque vs Energy, Gy vs Sv). *)
    | AffineScaleError     (* Disallowed affine operation such as adding two temperature points or scaling a point. *)
    | LogScaleError        (* Invalid logarithmic or non-linear scale operation or non-positive domain input. *)
    | UnknownUnit          (* Unrecognized unit symbol, alias, prefix, or constant identifier. *)
    | ParseError           (* Syntax error in UCUM, UDUNITS-2, human unit expression, or registry DSL. *)
    | CyclicDefinition     (* Circular unit or alias definition detected while loading a registry. *)
    | NonExactConversion   (* Exact rational operation attempted on an empirical or irrational conversion factor. *)
    | SingularSystem       (* Inconsistent or degenerate dimensional-analysis system. *)
    | Overflow             (* Numeric overflow, non-finite IEEE-754 result, or division by zero. *)
    | LimitExceeded        (* Pre-allocation or parse resource cap in `UnitLimits.t` exceeded. *)
    | InvalidArgument      (* Out-of-range parameter, empty sequence, or mismatched vector/tensor length. *)

  (* Structured diagnostic payload carried by `Error`. *)
  type detail = {
    code : code,
    message : string,
    span : SourcePos.span option,
    context : string option
  }

  (* Unified exception raised across `lib/units` and `lib/units/*`. *)
  exception Error of detail

  (* `codeToString c` renders `c` as a stable ASCII error code identifier. *)
  val codeToString : code -> string

  (* `make {code, message, span, context}` constructs a `detail` record. *)
  val make : {
    code : code,
    message : string,
    span : SourcePos.span option,
    context : string option
  } -> detail

  (* `fail (code, message)` raises `Error` with `span = NONE` and `context = NONE`. *)
  val fail : code * string -> 'a

  (* `failAt (code, span, message)` raises `Error` annotated with source `span`. *)
  val failAt : code * SourcePos.span * string -> 'a

  (* `format d` renders `d` as a single human-readable diagnostic line. *)
  val format : detail -> string

  (* `formatWithSource (src, d)` renders `d` with the offending source line and caret underline when `#span d` is present. *)
  val formatWithSource : string * detail -> string

  (* `toSourceDiagnostic d` converts `d` to a `code SourcePos.diagnostic` using `SourcePos.emptySpan` when `#span d` is `NONE`. *)
  val toSourceDiagnostic : detail -> code SourcePos.diagnostic
end
