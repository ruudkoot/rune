(* Abstract parser, validator, and entity-resolution configuration for `lib/sgml`.

   By default, external entity fetching is disabled (`Deny`) for XXE safety and
   configurable DoS limits guard entity expansion, nesting, and DFA compilation.

   Area: XML and Web *)
signature SGML_CONFIG =
sig
  (* Role of an entity being requested or recorded in an entity inventory. *)
  datatype entity_kind =
      DocumentEntity
    | DtdEntity
    | LpdEntity
    | GeneralEntity
    | ParameterEntity
    | SubdocEntity
    | DataEntity

  (* FSI-ready external entity request (ISO 8879 + future ISO/IEC 10744 A.6). *)
  type external_request = {
    kind : entity_kind,
    name : string option,
    publicId : string option,
    systemId : string option,
    baseUri : string option
  }

  (* Input payload returned by an external entity resolver. *)
  datatype external_input =
      Bytes of {
        bytes : Word8Vector.vector,
        encoding : Encoding.scheme option,
        systemId : string option
      }
    | Text of {
        text : string,
        systemId : string option
      }
    | Stream of {
        stream : BinIO.instream,
        close : bool,
        encoding : Encoding.scheme option,
        systemId : string option
      }

  (* External entity resolution policy. `Deny` is the XXE-safe default;
     `InMemory` directly supports isolated tests and future SDIF unpacking. *)
  datatype resolver =
      Deny
    | Catalog of {
        catalog : SgmlCatalog.catalog,
        allowFilesystem : bool,
        offlineIsoEntities : bool
      }
    | InMemory of {
        byPublic : (string * string) list,
        bySystem : (string * string) list,
        byEntity : (string * string) list
      }
    | Custom of external_request -> external_input option

  (* Resource caps preventing entity/AND-model/recursion DoS attacks. *)
  type limits = {
    maxInputBytes : int option,
    maxElementDepth : int option,
    maxEntityDepth : int option,
    maxEntityExpansions : int option,
    maxExpandedBytes : int option,
    maxAttributes : int option,
    maxTokenBytes : int option,
    maxDtdStates : int option,
    maxSubdocDepth : int option,
    maxConcurInstances : int option,
    maxCatalogDepth : int option
  }

  (* Immutable parser and validator configuration. *)
  type config

  (* Default configuration (`openspImplied` declaration, `Deny` resolver,
     `defaultLimits`).

     Example: `SgmlDecl.isoVersionOf (SgmlConfig.declOf SgmlConfig.default) = "ISO 8879:1986"` *)
  val default : config

  (* Strict ISO 8879:1986 Reference Concrete Syntax preset with `CAPACITY`/
     `QUANTITY` checking enabled. *)
  val strictIso8879 : config

  (* ISO 8879 TC2 Annex K WebSGML preset (`IMPLYDEF` enabled). *)
  val webSgml : config

  (* W3C HTML 4.01 SGML preset (`SgmlDecl.html4`). *)
  val html4 : config

  (* OASIS DocBook 4.5 SGML preset (`SgmlDecl.docbook4`). *)
  val docbook4 : config

  (* ISO/IEC 15445:2000 (ISO-HTML) SGML preset (`SgmlDecl.iso15445`). *)
  val iso15445 : config

  (* XML 1.0 as a WebSGML profile (`SgmlDecl.xml10`). *)
  val xml10 : config

  (* Default bounded resource caps. *)
  val defaultLimits : limits

  (* All resource caps disabled (`NONE`), for trusted inputs only. *)
  val unlimited : limits

  (* `withDecl d cfg` sets the implied SGML declaration to `d`. *)
  val withDecl : SgmlDecl.decl -> config -> config

  (* `withAllowInlineDecl b cfg` allows or forbids an inline `<!SGML ...>`
     declaration at the start of the document entity (default `true`). *)
  val withAllowInlineDecl : bool -> config -> config

  (* `withResolver r cfg` sets the external entity resolver to `r`. *)
  val withResolver : resolver -> config -> config

  (* `withCatalog cat cfg` enables filesystem + offline ISO entity resolution
     through OASIS TR 9401 catalog `cat`. *)
  val withCatalog : SgmlCatalog.catalog -> config -> config

  (* `withBaseUri u cfg` sets the initial base URI for relative `SYSTEM` IDs. *)
  val withBaseUri : string option -> config -> config

  (* `withSourceName s cfg` sets the diagnostic label for the document entity. *)
  val withSourceName : string option -> config -> config

  (* `withEncoding e cfg` overrides input byte-stream encoding detection. *)
  val withEncoding : Encoding.scheme option -> config -> config

  (* `withActiveDoctypes names cfg` activates concurrent DTDs (`CONCUR`,
     mirroring `onsgmls -a`). *)
  val withActiveDoctypes : string list -> config -> config

  (* `withActiveLinktypes names cfg` activates Link Process Definitions
     (`LINK`, mirroring `onsgmls -a`). *)
  val withActiveLinktypes : string list -> config -> config

  (* `withIncludeEntities names cfg` predeclares parameter entities as
     `"INCLUDE"` (mirroring `onsgmls -i`). *)
  val withIncludeEntities : string list -> config -> config

  (* `withCheckCapacity b cfg` enables strict Clause 13.2 `CAPACITY` checking. *)
  val withCheckCapacity : bool -> config -> config

  (* `withCheckQuantity b cfg` enables strict `QUANTITY` enforcement. *)
  val withCheckQuantity : bool -> config -> config

  (* `withReportComments b cfg` controls comment event emission (default `true`). *)
  val withReportComments : bool -> config -> config

  (* `withReportPIs b cfg` controls PI event emission (default `true`). *)
  val withReportPIs : bool -> config -> config

  (* `withReportLexical b cfg` emits `EntityRefStart`/`End` and
     `MarkedSectionStart`/`End` events (default `false`). *)
  val withReportLexical : bool -> config -> config

  (* `withCoalesceText b cfg` coalesces adjacent character runs in `SgmlStream`. *)
  val withCoalesceText : bool -> config -> config

  (* `withLimits l cfg` sets DoS resource limits `l`. *)
  val withLimits : limits -> config -> config

  (* `declOf cfg` returns the implied SGML declaration of `cfg`. *)
  val declOf : config -> SgmlDecl.decl

  (* `allowInlineDeclOf cfg` returns whether inline `<!SGML>` is permitted. *)
  val allowInlineDeclOf : config -> bool

  (* `resolverOf cfg` returns the external entity resolver of `cfg`. *)
  val resolverOf : config -> resolver

  (* `baseUriOf cfg` returns the configured initial base URI, if any. *)
  val baseUriOf : config -> string option

  (* `sourceNameOf cfg` returns the configured diagnostic source label. *)
  val sourceNameOf : config -> string option

  (* `encodingOf cfg` returns any forced transport encoding. *)
  val encodingOf : config -> Encoding.scheme option

  (* `activeDoctypesOf cfg` returns active `CONCUR` doctype names. *)
  val activeDoctypesOf : config -> string list

  (* `activeLinktypesOf cfg` returns active `LINK` linktype names. *)
  val activeLinktypesOf : config -> string list

  (* `includeEntitiesOf cfg` returns predeclared `"INCLUDE"` parameter entities. *)
  val includeEntitiesOf : config -> string list

  (* `checkCapacityOf cfg` returns whether strict `CAPACITY` checking is active. *)
  val checkCapacityOf : config -> bool

  (* `checkQuantityOf cfg` returns whether strict `QUANTITY` checking is active. *)
  val checkQuantityOf : config -> bool

  (* `reportCommentsOf cfg` returns whether comments are emitted in streams. *)
  val reportCommentsOf : config -> bool

  (* `reportPIsOf cfg` returns whether PIs are emitted in streams. *)
  val reportPIsOf : config -> bool

  (* `reportLexicalOf cfg` returns whether entity/marked-section boundaries are emitted. *)
  val reportLexicalOf : config -> bool

  (* `coalesceTextOf cfg` returns whether `SgmlStream` coalesces adjacent text. *)
  val coalesceTextOf : config -> bool

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
