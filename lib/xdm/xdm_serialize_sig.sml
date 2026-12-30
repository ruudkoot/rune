(* XSLT and XQuery Serialization 3.1 across all six standard output methods.

   Implements sequence normalization, character maps, Unicode normalization
   (`NFC`/`NFD`/`fully-normalized`), target character encoding with numeric
   character reference fallback and optional BOM, and the `xml`, `xhtml`,
   `html` (4.01 and 5.0), `text`, `json` and `adaptive` output methods.

   Area: XML and Web *)
signature XDM_SERIALIZE =
sig
  (* The six W3C Serialization 3.1 output methods. *)
  datatype method = Xml | Xhtml | Html | Text | Json | Adaptive

  (* Immutable serialization parameter bundle configured via `with*` modifiers. *)
  type params

  (* Default serialization parameters (`Xml`, version `"1.0"`, UTF-8, unindented).

     Example: `serializeString (withOmitXmlDecl true default) (Xdm.singleton (Xdm.Node (Xdm.fromDocument (Xml.parse "<a/>")))) = "<a/>"` *)
  val default : params

  (* `withMethod m p` sets the serialization output method to `m`.

     Example: `serializeString (withMethod Text default) (Xdm.fromList [Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "1")), Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "2"))]) = "1 2"` *)
  val withMethod : method -> params -> params

  (* `withVersion v p` sets the output specification version (e.g. `"1.0"`, `"1.1"`). *)
  val withVersion : string -> params -> params

  (* `withHtmlVersion v p` sets the HTML version for `Html` and `Xhtml` (e.g. `"5.0"`, `"4.01"`). *)
  val withHtmlVersion : string -> params -> params

  (* `withEncoding enc p` sets the target character encoding scheme. *)
  val withEncoding : Encoding.scheme -> params -> params

  (* `withIndent b p` enables or disables whitespace indentation of output. *)
  val withIndent : bool -> params -> params

  (* `withOmitXmlDecl b p` controls whether the XML declaration is omitted. *)
  val withOmitXmlDecl : bool -> params -> params

  (* `withStandalone s p` sets the `standalone` XML declaration flag (`SOME true/false` or `NONE`). *)
  val withStandalone : bool option -> params -> params

  (* `withDoctype dt p` sets optional DOCTYPE public and system identifiers. *)
  val withDoctype : {publicId : string option, systemId : string option} option -> params -> params

  (* `withCdataElements qs p` lists element QNames whose text children use CDATA sections. *)
  val withCdataElements : XmlName.qname list -> params -> params

  (* `withSuppressIndentation qs p` lists element QNames exempt from indentation. *)
  val withSuppressIndentation : XmlName.qname list -> params -> params

  (* `withCharacterMap pairs p` sets raw `(codePoint, replacement)` character-map entries. *)
  val withCharacterMap : (int * string) list -> params -> params

  (* `withItemSeparator sep p` sets the separator inserted between serialized items. *)
  val withItemSeparator : string option -> params -> params

  (* `withAllowDuplicateNames b p` controls whether duplicate JSON object keys are permitted. *)
  val withAllowDuplicateNames : bool -> params -> params

  (* `withNormalizationForm nf p` sets Unicode normalization (`"NFC"`, `"NFD"`, `"NFKC"`, `"NFKD"`, `"fully-normalized"` or `"none"`). *)
  val withNormalizationForm : string option -> params -> params

  (* `withByteOrderMark b p` controls whether `serializeBytes` prepends a BOM. *)
  val withByteOrderMark : bool -> params -> params

  (* `withUndeclarePrefixes b p` enables XML 1.1 `xmlns:p=""` prefix undeclaration. *)
  val withUndeclarePrefixes : bool -> params -> params

  (* `withIncludeContentType b p` controls `<meta>` Content-Type injection in `Xhtml`/`Html`. *)
  val withIncludeContentType : bool -> params -> params

  (* `withJsonNodeOutputMethod m p` sets the output method used to serialize nodes inside `Json`. *)
  val withJsonNodeOutputMethod : method -> params -> params

  (* `methodFromString s` parses a W3C Serialization 3.1 output method name case-insensitively.

     Accepts `"xml"`, `"xhtml"`, `"html"`, `"text"`, `"json"`, or `"adaptive"`,
     returning `NONE` if unrecognized.

     Example: `methodFromString "HTML" = SOME Html andalso methodFromString "unknown" = NONE` *)
  val methodFromString : string -> method option

  (* `applyParam ((name, value), p)` applies one W3C Serialization 3.1 parameter pair onto `p`.

     Supports `method`, `version`, `html-version`, `encoding`, `indent`,
     `omit-xml-declaration`, `standalone`, `doctype-public`, `doctype-system`,
     `cdata-section-elements`, `suppress-indentation`, `item-separator`,
     `allow-duplicate-names`, `normalization-form`, `byte-order-mark`,
     `undeclare-prefixes`, `include-content-type`, `json-node-output-method`,
     and `media-type`.

     Raises: `SerializationError` (`SEPM0016`, `SESU0007`) on invalid method,
     boolean, or encoding values.

     Example: `serializeString (applyParam (("omit-xml-declaration", "yes"), default)) (Xdm.singleton (Xdm.Node (Xdm.fromDocument (Xml.parse "<a/>")))) = "<a/>"` *)
  val applyParam : (string * string) * params -> params

  (* `fromPairs kvs` constructs a `params` bundle by folding `applyParam` over
     `kvs` starting from `default`.

     Raises: `SerializationError` (`SEPM0016`, `SESU0007`) on invalid parameter values.

     Example: `serializeString (fromPairs [("method", "xml"), ("omit-xml-declaration", "yes")]) (Xdm.singleton (Xdm.Node (Xdm.fromDocument (Xml.parse "<x/>")))) = "<x/>"` *)
  val fromPairs : (string * string) list -> params

  (* Raised on serialization parameter conflicts or unserializable items.

     Carries standard W3C Serialization 3.1 error codes (`SENR0001`,
     `SEPM0009`, `SEPM0010`, `SERE0003`, `SERE0006`, `SERE0008`, `SERE0012`,
     `SERE0020`..`SERE0023`, `SESU0011`, `SESU0013`). *)
  exception SerializationError of {code : string, message : string}

  (* `serializeString p seq` serializes `seq` to a UTF-8 string under `p`.

     Raises: `SerializationError` on invalid parameters or unserializable items.

     Example: `serializeString (withMethod Json default) Xdm.empty = "null"` *)
  val serializeString : params -> Xdm.seq -> string

  (* `serializeBytes p seq` serializes `seq` and encodes it under `#encoding` of `p`.

     Raises: `SerializationError` if serialization or target encoding fails. *)
  val serializeBytes : params -> Xdm.seq -> Word8Vector.vector

  (* `serializeToStream (p, outs, seq)` writes `serializeBytes p seq` to `outs`.

     Raises: `SerializationError` if serialization or target encoding fails. *)
  val serializeToStream : params * BinIO.outstream * Xdm.seq -> unit
end
