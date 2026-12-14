(* ODF Part 3 sections 16-20 Style Registry, Inheritance Cascade
   (`default-style -> parent-style -> automatic-style`), Master Pages,
   Page Layouts, List Styles, and Font Face Declarations.

   Area: Data formats *)
signature ODF_STYLE =
sig
  (* ODF `style:family` categories. *)
  datatype style_family =
      FamParagraph | FamText | FamSection | FamTable | FamTableColumn
    | FamTableRow | FamTableCell | FamGraphic | FamPresentation
    | FamDrawingPage | FamChart | FamRuby | FamOther of string

  (* Resolved text formatting properties (`<style:text-properties>`). *)
  type text_props = {
    fontName : string option,
    fontSizePt : real option,
    bold : bool option,
    italic : bool option,
    underline : string option,
    strike : string option,
    color : Color.t option,
    backgroundColor : Color.t option,
    language : string option,
    country : string option
  }

  (* Resolved paragraph formatting properties (`<style:paragraph-properties>`). *)
  type para_props = {
    align : string option,
    marginTopPt : real option,
    marginBottomPt : real option,
    marginLeftPt : real option,
    marginRightPt : real option,
    textIndentPt : real option,
    lineHeight : string option,
    breakBefore : string option,
    keepWithNext : bool option,
    backgroundColor : Color.t option
  }

  (* Parsed `<style:page-layout>` geometry in millimeters. *)
  type page_layout = {
    name : string,
    widthMm : real,
    heightMm : real,
    landscape : bool,
    marginTopMm : real,
    marginBottomMm : real,
    marginLeftMm : real,
    marginRightMm : real
  }

  (* Parsed `<style:master-page>` entry with optional header/footer XML. *)
  type master_page = {
    name : string,
    pageLayoutName : string option,
    nextStyleName : string option,
    headerXml : Xml.element option,
    footerXml : Xml.element option
  }

  (* One named, automatic, or default `<style:style>` / `<style:default-style>` definition. *)
  type style_def = {
    name : string,
    displayName : string option,
    family : style_family,
    parentStyleName : string option,
    dataStyleName : string option,
    masterPageName : string option,
    isDefault : bool,
    isAutomatic : bool,
    textProps : text_props,
    paraProps : para_props,
    raw : Xml.element option
  }

  (* Combined immutable stylesheet indexed across styles.xml and content.xml. *)
  type style_sheet

  (* Empty text properties record. *)
  val emptyTextProps : text_props

  (* Empty paragraph properties record. *)
  val emptyParaProps : para_props

  (* Empty stylesheet with no styles, page layouts, or master pages.

     Example: `null (pageLayouts emptyStyleSheet) andalso null (masterPages emptyStyleSheet)` *)
  val emptyStyleSheet : style_sheet

  (* `parseStyleSheet {stylesXml, contentXml}` parses all styles, default styles,
     page layouts, and master pages from styles.xml and content.xml. *)
  val parseStyleSheet : {stylesXml : Xml.document option, contentXml : Xml.document option} -> style_sheet

  (* `findStyle (sheet, fam, name)` looks up a named or automatic style in family `fam`. *)
  val findStyle : style_sheet * style_family * string -> style_def option

  (* `resolveTextProps (sheet, fam, nameOpt)` resolves the full inheritance cascade
     `default-style -> parent-style* -> style` for text properties. *)
  val resolveTextProps : style_sheet * style_family * string option -> text_props

  (* `resolveParaProps (sheet, nameOpt)` resolves the full inheritance cascade
     for paragraph properties. *)
  val resolveParaProps : style_sheet * string option -> para_props

  (* `pageLayouts sheet` returns all parsed `<style:page-layout>` definitions. *)
  val pageLayouts : style_sheet -> page_layout list

  (* `masterPages sheet` returns all parsed `<style:master-page>` definitions. *)
  val masterPages : style_sheet -> master_page list

  (* `familyToString f` formats `f` as its ODF `style:family` attribute string.

     Example: `familyToString FamParagraph = "paragraph"` *)
  val familyToString : style_family -> string
end
