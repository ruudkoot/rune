(* ISO/IEC 29500-2 section 11 Core Properties (`docProps/core.xml`),
   Extended/App Properties (`docProps/app.xml`), and Custom Properties
   (`docProps/custom.xml` with `vt:` Variant Types).

   Area: Data formats *)
signature OPC_PROPS =
sig
  (* ISO/IEC 29500-2 section 11.1 Core Properties (`docProps/core.xml`). *)
  type core_properties = {
    category : string option,
    contentStatus : string option,
    created : DateTime.instant option,
    creator : string option,
    description : string option,
    identifier : string option,
    keywords : string option,
    language : string option,
    lastModifiedBy : string option,
    lastPrinted : DateTime.instant option,
    modified : DateTime.instant option,
    revision : string option,
    subject : string option,
    title : string option,
    version : string option
  }

  (* Empty `core_properties` record with all fields `NONE`. *)
  val emptyCore : core_properties

  (* Extended / Application Properties (`docProps/app.xml`). *)
  type app_properties = {
    application : string option,
    appVersion : string option,
    company : string option,
    manager : string option,
    template : string option,
    totalTime : int option,
    pages : int option,
    words : int option,
    characters : int option,
    charactersWithSpaces : int option,
    lines : int option,
    paragraphs : int option,
    slides : int option,
    notes : int option,
    hiddenSlides : int option,
    docSecurity : int option,
    extraElements : Xml.element list
  }

  (* Empty `app_properties` record. *)
  val emptyApp : app_properties

  (* ISO/IEC 29500-1 section 22.4 Variant Types (`vt:*`). *)
  datatype variant =
      VtEmpty
    | VtNull
    | VtLpwstr of string
    | VtBstr of string
    | VtBool of bool
    | VtI1 of int
    | VtI2 of int
    | VtI4 of IntInf.int
    | VtI8 of IntInf.int
    | VtUi1 of int
    | VtUi2 of int
    | VtUi4 of IntInf.int
    | VtUi8 of IntInf.int
    | VtR4 of real
    | VtR8 of real
    | VtDecimal of string
    | VtFiletime of DateTime.instant
    | VtBlob of Word8Vector.vector
    | VtClsid of string
    | VtVector of variant list
    | VtOther of Xml.element

  (* One property entry in `docProps/custom.xml`. *)
  type custom_property = {
    fmtid : string,
    pid : int,
    name : string,
    value : variant
  }

  (* Standard FMTID for custom properties (`"{D5CDD505-2E9C-101B-9397-08002B2CF9AE}"`). *)
  val defaultCustomFmtid : string

  (* `parseCore doc` parses `docProps/core.xml` into `core_properties`. *)
  val parseCore : Xml.document -> core_properties

  (* `writeCore props` serializes `props` into a schema-valid `docProps/core.xml`.

     Example: `#title (parseCore (writeCore {category = NONE, contentStatus = NONE, created = NONE, creator = SOME "Rune", description = NONE, identifier = NONE, keywords = NONE, language = NONE, lastModifiedBy = NONE, lastPrinted = NONE, modified = NONE, revision = NONE, subject = NONE, title = SOME "Doc", version = NONE})) = SOME "Doc"` *)
  val writeCore : core_properties -> Xml.document

  (* `parseApp doc` parses `docProps/app.xml` into `app_properties`. *)
  val parseApp : Xml.document -> app_properties

  (* `writeApp props` serializes `props` into `docProps/app.xml`. *)
  val writeApp : app_properties -> Xml.document

  (* `parseCustom doc` parses `docProps/custom.xml` into `custom_property list`. *)
  val parseCustom : Xml.document -> custom_property list

  (* `writeCustom props` serializes `props` into `docProps/custom.xml`. *)
  val writeCustom : custom_property list -> Xml.document
end
