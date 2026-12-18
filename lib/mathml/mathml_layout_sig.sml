(* W3C MathML Core and MathML 3.0 OpenType `MATH` layout engine built over
   `OpenTypeMath`, `FontBook`, `MathmlCss.mathmlRegistry`, and
   `MathmlOpDict`.

   Area: XML and Web

   See also: `MATHML_DRAW`, `MATHML_TYPES`, `OPENTYPE_MATH`, `FONT_BOOK` *)
signature MATHML_LAYOUT =
sig
  (* Configuration for laying out a MathML document. *)
  type layout_config = {
    typeface : FontBook.typeface_pair,
    fontSizePt : real,
    maxWidthPt : real option,
    cssSheets : CssSheet.t list,
    defaultColor : Color.t,
    limits : MathmlLimits.limits
  }

  (* Positioned drawing primitive inside a `layout_box` in baseline-relative Y-up points. *)
  datatype prim =
      LGlyph of {
        font : OpenType.font,
        glyphId : int,
        codepoint : int option,
        sizePt : real,
        xPt : real,
        yPt : real,
        color : Color.t
      }
    | LRule of {
        xPt : real,
        yPt : real,
        widthPt : real,
        heightPt : real,
        color : Color.t
      }
    | LPath of {
        contours : Geom2d.segment list list,
        stroke : DrawPath.stroke_style option,
        strokeColor : Color.t option,
        fillColor : Color.t option
      }
    | LBackground of {
        xPt : real,
        yPt : real,
        widthPt : real,
        heightPt : real,
        color : Color.t
      }
    | LTag of {
        nodeId : int,
        role : string,
        xPt : real,
        yPt : real,
        widthPt : real,
        heightPt : real,
        children : prim list
      }

  (* Measured MathML formula box aligned to baseline `y = 0` (Y-up points). *)
  type layout_box = {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    italicCorrPt : real,
    prims : prim list
  }

  (* Default layout configuration (`FontBook.latinModernPair`, `12.0` pt, `Color.black`, `MathmlLimits.defaults`). *)
  val defaultConfig : layout_config

  (* `layout (book, cfg) doc` measures and positions every Presentation, Content (via `ctop`), and elementary math element in `doc`. *)
  val layout : FontBook.t * layout_config -> MathmlTypes.document -> layout_box

  (* `layoutNode (book, cfg, display) node` lays out a single MathML node. *)
  val layoutNode : FontBook.t * layout_config * MathmlTypes.display_mode -> MathmlTypes.node -> layout_box
end
