(* Unified high-level facade over `lib/opc` and `lib/ooxml` for auto-detecting,
   inspecting, extracting text from, converting conformance classes, and
   pretty-printing `.docx`, `.xlsx`, `.pptx`, macro-enabled, template, and
   Flat OPC packages.

   Area: Data formats *)
signature OOXML =
sig
  (* Detected OOXML document family and macro/template kind. *)
  datatype doc_kind =
      WordDocument
    | WordMacroDocument
    | WordTemplate
    | WordMacroTemplate
    | ExcelWorkbook
    | ExcelMacroWorkbook
    | ExcelTemplate
    | ExcelMacroTemplate
    | PowerPointPresentation
    | PowerPointMacroPresentation
    | PowerPointTemplate
    | PowerPointSlideshow
    | OtherOpc of string

  (* High-level package summary returned by `summarize`. *)
  type summary = {
    kind : doc_kind,
    conformance : OoxmlNs.conformance,
    hasMacros : bool,
    signed : bool,
    partCount : int,
    coreProperties : OpcProps.core_properties option,
    appProperties : OpcProps.app_properties option
  }

  (* `detectKind pkg` inspects the main document part's Content Type to classify `pkg`. *)
  val detectKind : Opc.package -> doc_kind

  (* `kindName k` returns a readable label for `k`. *)
  val kindName : doc_kind -> string

  (* `summarize pkg` returns a structured overview of `pkg`. *)
  val summarize : Opc.package -> summary

  (* `extractText pkg` extracts readable plain text from any `.docx`, `.xlsx`, or `.pptx` package. *)
  val extractText : Opc.package -> string

  (* `convertConformance target pkg` converts `pkg` between Strict and Transitional conformance.

     Rewrites all OOXML namespace and relationship URIs to `target` and returns the new ZIP bytes. *)
  val convertConformance : OoxmlNs.conformance -> Opc.package -> Word8Vector.vector

  (* `toPretty pkg` renders a readable summary and content overview as a `unit Pretty.doc`. *)
  val toPretty : Opc.package -> unit Pretty.doc
end
