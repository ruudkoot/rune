(* Parser and emitter for Graphviz `xdot` drawing operation streams
   (`E`, `e`, `P`, `p`, `L`, `B`, `b`, `T`, `t`, `C`, `c`, `F`, `S`, `I`, `H`).

   Area: Data formats *)
signature DOT_XDOT =
sig
  (* Horizontal text justification in `xdot` `T` operations. *)
  datatype text_align =
      TextLeft    (* `-1`: left-justified at `(x, y)`. *)
    | TextCenter  (* `0`: centered at `(x, y)`. *)
    | TextRight   (* `1`: right-justified at `(x, y)`. *)

  (* Single `xdot` drawing instruction. *)
  datatype op_item =
      FilledEllipse of {x : real, y : real, w : real, h : real}
    | UnfilledEllipse of {x : real, y : real, w : real, h : real}
    | FilledPolygon of DotAttr.point2 list
    | UnfilledPolygon of DotAttr.point2 list
    | Polyline of DotAttr.point2 list
    | UnfilledBezier of DotAttr.point2 list
    | FilledBezier of DotAttr.point2 list
    | Text of {x : real, y : real, align : text_align, width : real, text : string}
    | FontChar of int
    | FillColor of string
    | PenColor of string
    | Font of {size : real, name : string}
    | Style of string
    | Image of {x : real, y : real, w : real, h : real, path : string}
    | Hyperlink of {rect : (real * real * real * real) option, url : string}

  (* `parse s` parses an `xdot` operation string under `DotLimits.defaultLimits`.

     Raises: `DotError.DotError` with `XdotError` or `LimitExceeded`.

     Example: `length (DotXdot.parse "c 7 -#000000 e 27 18 27 18 ") = 2` *)
  val parse : string -> op_item list

  (* `parseWithLimits lim s` parses an `xdot` stream while enforcing `lim`.

     Raises: `DotError.DotError` with `XdotError` or `LimitExceeded`. *)
  val parseWithLimits : DotLimits.limits -> string -> op_item list

  (* `toString ops` serializes `ops` back into canonical Graphviz `xdot` syntax.

     Example: `DotXdot.toString [DotXdot.PenColor "#000000"] = "c 7 -#000000"` *)
  val toString : op_item list -> string
end
