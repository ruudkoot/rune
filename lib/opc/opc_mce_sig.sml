(* ISO/IEC 29500-3:2015 Markup Compatibility and Extensibility (MCE)
   non-destructive tree and bounded-memory streaming preprocessor.

   Supports `mc:Ignorable`, `mc:ProcessContent` (qualified names and `prefix:*`
   wildcards), `mc:MustUnderstand`, `mc:PreserveElements`, `mc:PreserveAttributes`,
   and `<mc:AlternateContent>` / `<mc:Choice Requires="...">` / `<mc:Fallback>`.

   Area: Data formats *)
signature OPC_MCE =
sig
  (* MCE namespace URI: `"http://schemas.openxmlformats.org/markup-compatibility/2006"`. *)
  val mceNamespace : string

  (* Failure categories for ISO/IEC 29500-3 structural and compatibility checks. *)
  datatype mce_error_kind =
      MustUnderstandUnsupported of string
    | InvalidAlternateContent
    | InvalidPrefixList of string
    | UnboundPrefix of string
    | MisplacedMceAttribute of string

  (* Raised when `mc:MustUnderstand` requires an unsupported namespace or MCE
     markup violates ISO/IEC 29500-3. *)
  exception MceError of {
    kind : mce_error_kind,
    message : string
  }

  (* Preprocessor configuration naming understood namespaces and preservation behavior. *)
  type config = {
    understoodNamespaces : string list,
    applicationDefinedExtElements : {uri : string, localName : string} list,
    preserveIgnorableWhenMarked : bool,
    strictStructuralChecks : bool
  }

  (* `defaultConfig understood` constructs an ISO/IEC 29500-3 config for `understood` namespace URIs.

     Example: `length (#understoodNamespaces (defaultConfig ["urn:a"])) = 1` *)
  val defaultConfig : string list -> config

  (* `preprocessDocument cfg doc` returns a new `Xml.document` with MCE
     evaluated non-destructively (leaving `doc` untouched).

     Example: `let val d = Xml.parse "<r xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:x=\"urn:x\" mc:Ignorable=\"x\"><x:drop/><keep/></r>" in length (Xml.childElements (#root (preprocessDocument (defaultConfig []) d))) = 1 end` *)
  val preprocessDocument : config -> Xml.document -> Xml.document

  (* `preprocessElement (cfg, inheritedNs) elem` evaluates MCE on subtree `elem`
     given inherited `(prefixOpt, uri)` namespace bindings. *)
  val preprocessElement : config * (string option * string) list -> Xml.element -> Xml.node list

  (* Bounded-memory streaming MCE pull reader wrapping `XmlStream.reader`. *)
  type stream_reader

  (* `filterStream cfg reader` wraps `reader` in an $O(\text{depth})$-memory MCE stream filter. *)
  val filterStream : config -> XmlStream.reader -> stream_reader

  (* `nextEvent sr` returns the next MCE-preprocessed `(event, span)`, or `NONE` at EOF. *)
  val nextEvent : stream_reader -> (XmlStream.event * XmlPos.span) option

  (* `foldStream f init sr` folds `f (ev, span, acc)` over every filtered event of `sr`. *)
  val foldStream : (XmlStream.event * XmlPos.span * 'a -> 'a) -> 'a -> stream_reader -> 'a
end
