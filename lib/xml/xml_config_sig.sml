(* Parser and validator configuration for `lib/xml`.

   `config` is abstract with composable `with*` modifiers so future parsing
   modes (such as lenient error recovery) can extend options without breaking
   existing callers. By default, parsing is strict, auto-detects XML 1.0 5e
   vs XML 1.1 2e (rejecting `1.2+` per XML 1.1 section 2.8), enables
   Namespaces, disables implicit external entity I/O (`Deny`), and applies
   resource limits guarding against Billion Laughs and unbounded nesting.

   Area: XML and Web *)
signature XML_CONFIG =
sig
  (* Parsing strictness mode; reserved for future lenient recovery. *)
  datatype mode = Strict

  (* How the XML declaration version number is dispatched.

     `Auto` handles `1.0` (or omitted XMLDecl) as XML 1.0 5e, `1.1` as XML
     1.1 2e and rejects `1.2+` per XML 1.1 section 2.8; `Strict1_0_5e`
     implements pure XML 1.0 Fifth Edition `1.x` fallback; `Force1_0` and
     `Force1_1` require a single version. *)
  datatype version_mode =
      Auto
    | Force1_0
    | Force1_1
    | Strict1_0_5e

  (* Whether DTD Validity Constraints are enforced. Even `NonValidating`
     processes internal DTD subsets per XML section 5.1. *)
  datatype validation =
      NonValidating
    | Validating

  (* Identifies an external entity or external DTD subset requested by a
     document. *)
  type external_id = {
    publicId : string option,
    systemId : string,
    baseUri : string option
  }

  (* Input supplied by an external entity resolver. *)
  datatype external_input =
      Bytes of {
        bytes : Word8Vector.vector,
        encoding : Encoding.scheme option,
        systemId : string option
      }
    | Stream of {
        stream : BinIO.instream,
        close : bool,
        encoding : Encoding.scheme option,
        systemId : string option
      }

  (* Policy for resolving external entities and external DTD subsets. *)
  datatype resolver =
      Deny
    | W3cCatalog
    | Custom of external_id -> external_input option

  (* Configurable resource limits preventing Billion Laughs and unbounded
     memory growth. `NONE` disables the corresponding limit. *)
  type limits = {
    maxInputBytes : int option,
    maxElementDepth : int option,
    maxEntityDepth : int option,
    maxEntityExpansions : int option,
    maxExpandedBytes : int option,
    maxAttributes : int option,
    maxTokenBytes : int option,
    maxDtdStates : int option
  }

  (* An immutable parser configuration. *)
  type config

  (* The default strict, non-validating, XXE-safe configuration.

     Example: `modeOf default = Strict andalso versionModeOf default = Auto andalso namespacesOf default` *)
  val default : config

  (* Default resource bounds applied by `default`. *)
  val defaultLimits : limits

  (* Resource limits with every cap disabled (`NONE`), for trusted inputs. *)
  val unlimited : limits

  (* `withMode m cfg` sets the parsing mode to `m`. *)
  val withMode : mode -> config -> config

  (* `withVersionMode vm cfg` sets the XML version dispatch mode to `vm`. *)
  val withVersionMode : version_mode -> config -> config

  (* `withValidation v cfg` enables or disables DTD validation. *)
  val withValidation : validation -> config -> config

  (* `withNamespaces b cfg` enables or disables Namespaces in XML 1.0 / 1.1. *)
  val withNamespaces : bool -> config -> config

  (* `withCheckNamespaceUris b cfg` enables or disables strict RFC 3986 / 3987
     URI/IRI syntax validation on `xmlns` values.

     Defaults to `false` per W3C Namespaces section 7. *)
  val withCheckNamespaceUris : bool -> config -> config

  (* `withXmlId b cfg` enables or disables `xml:id` 1.0 processing (default `true`). *)
  val withXmlId : bool -> config -> config

  (* `withCheckNormalization b cfg` enables or disables XML 1.1 section 2.13
     Unicode full-normalization checking (default `false`). *)
  val withCheckNormalization : bool -> config -> config

  (* `withCoalesceText b cfg` controls whether `XmlStream` coalesces adjacent
     character runs into one `Characters` event.

     Defaults to `false` for bounded streaming; `Xml.parse` always coalesces
     text in the document tree. *)
  val withCoalesceText : bool -> config -> config

  (* `withReportComments b cfg` controls whether comments are emitted (default `true`). *)
  val withReportComments : bool -> config -> config

  (* `withReportPIs b cfg` controls whether processing instructions are emitted (default `true`). *)
  val withReportPIs : bool -> config -> config

  (* `withReportDtd b cfg` controls whether `Doctype` events are emitted (default `true`). *)
  val withReportDtd : bool -> config -> config

  (* `withBaseUri u cfg` sets the document's initial base URI. *)
  val withBaseUri : string option -> config -> config

  (* `withSourceName s cfg` sets the diagnostic file or stream label. *)
  val withSourceName : string option -> config -> config

  (* `withEncoding e cfg` overrides byte-stream encoding autodetection with an
     explicit transport encoding (RFC 7303). *)
  val withEncoding : Encoding.scheme option -> config -> config

  (* `withResolver r cfg` sets the external entity resolution policy. *)
  val withResolver : resolver -> config -> config

  (* `withPredefinedEntities es cfg` adds opt-in general entity definitions
     beyond the five standard XML entities (default `[]`). *)
  val withPredefinedEntities : (string * string) list -> config -> config

  (* `withLimits l cfg` sets the resource bounds `l`. *)
  val withLimits : limits -> config -> config

  (* ---- Configuration accessors ---- *)

  (* `modeOf cfg` is the parsing mode of `cfg`. *)
  val modeOf : config -> mode

  (* `versionModeOf cfg` is the XML version mode of `cfg`. *)
  val versionModeOf : config -> version_mode

  (* `validationOf cfg` is the DTD validation mode of `cfg`. *)
  val validationOf : config -> validation

  (* `namespacesOf cfg` is whether namespace processing is enabled. *)
  val namespacesOf : config -> bool

  (* `checkNamespaceUrisOf cfg` is whether namespace URI/IRI syntax checking is enabled. *)
  val checkNamespaceUrisOf : config -> bool

  (* `xmlIdOf cfg` is whether `xml:id` processing is enabled. *)
  val xmlIdOf : config -> bool

  (* `checkNormalizationOf cfg` is whether XML 1.1 normalization checking is enabled. *)
  val checkNormalizationOf : config -> bool

  (* `coalesceTextOf cfg` is whether `XmlStream` coalesces text events. *)
  val coalesceTextOf : config -> bool

  (* `reportCommentsOf cfg` is whether comment events are reported. *)
  val reportCommentsOf : config -> bool

  (* `reportPIsOf cfg` is whether processing instruction events are reported. *)
  val reportPIsOf : config -> bool

  (* `reportDtdOf cfg` is whether `Doctype` events are reported. *)
  val reportDtdOf : config -> bool

  (* `baseUriOf cfg` is the configured initial base URI. *)
  val baseUriOf : config -> string option

  (* `sourceNameOf cfg` is the diagnostic source name. *)
  val sourceNameOf : config -> string option

  (* `encodingOf cfg` is the explicit transport encoding override, if any. *)
  val encodingOf : config -> Encoding.scheme option

  (* `resolverOf cfg` is the external entity resolution policy. *)
  val resolverOf : config -> resolver

  (* `predefinedEntitiesOf cfg` is the opt-in extra predefined entities list. *)
  val predefinedEntitiesOf : config -> (string * string) list

  (* `limitsOf cfg` is the resource limit record of `cfg`. *)
  val limitsOf : config -> limits
end
