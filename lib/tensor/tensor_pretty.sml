(* NumPy-style Pretty-printing for statically-typed `'a Tensor.t` and
   dynamically-typed `DynTensor.t` using `lib/pretty` layout documents.

   Implements: TENSOR_PRETTY *)
structure TensorPretty :> TENSOR_PRETTY =
struct
  type print_options = {
    precision : int,
    threshold : int,
    edgeItems : int,
    lineWidth : int,
    suppressSmall : bool,
    showShape : bool,
    showDtype : bool,
    unicode : bool
  }

  val defaultOptions : print_options = {
    precision = 4,
    threshold = 1000,
    edgeItems = 3,
    lineWidth = 80,
    suppressSmall = true,
    showShape = true,
    showDtype = true,
    unicode = true
  }

  (* ---- Scalar Formatting ---- *)

  fun fmtReal (opts : print_options) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if Real.< (x, 0.0) then "-inf" else "inf"
    else
      let
        val p = Int.max (0, Int.min (17, #precision opts))
        val ax = Real.abs x
        val eff =
          if #suppressSmall opts andalso Real.> (ax, 0.0) andalso Real.< (ax, 1.0E~4) then 0.0
          else x
        val raw =
          if Real.== (eff, 0.0) then
            if p = 0 then "0." else "0." ^ CharVector.tabulate (p, fn _ => #"0")
          else if Real.>= (Real.abs eff, 1.0E8) orelse (not (#suppressSmall opts) andalso Real.< (Real.abs eff, 1.0E~4)) then
            Real.fmt (StringCvt.SCI (SOME p)) eff
          else
            Real.fmt (StringCvt.FIX (SOME p)) eff
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun fmtComplex (opts : print_options) ({re, im} : TensorDtype.complex128) : string =
    let
      val rStr = fmtReal opts re
      val suppressedIm =
        #suppressSmall opts andalso Real.isFinite im andalso Real.< (Real.abs im, 1.0E~4)
      val sign =
        if Real.< (im, 0.0) andalso not (Real.isNan im) andalso not suppressedIm then "-"
        else "+"
      val iStr = fmtReal opts (Real.abs im)
    in
      rStr ^ sign ^ iStr ^ "j"
    end

  (* Format element with precision for float/complex via direct internal scalar
     converters, falling back to `TensorDtype.formatElem` for integers, bools,
     and boxed dtypes (preserving custom boxed formatter characters verbatim). *)

  fun mkElemFormatter (opts : print_options) (dt : 'a TensorDtype.dtype) : 'a -> string =
    let
      val id = TensorDtype.id dt
    in
      if TensorDtype.isFloat id then
        case TensorDtypeInternal.toRealOpt dt of
          SOME toR => (fn v => fmtReal opts (toR v))
        | NONE => TensorDtype.formatElem dt
      else if TensorDtype.isComplex id then
        case TensorDtypeInternal.toC128Opt dt of
          SOME toC => (fn v => fmtComplex opts (toC v))
        | NONE => TensorDtype.formatElem dt
      else
        case id of
          TensorDtype.Boxed _ => TensorDtype.formatElem dt
        | _ => (fn v => String.map (fn #"~" => #"-" | c => c) (TensorDtype.formatElem dt v))
    end

  (* ---- Axis Index Sampling (Threshold & EdgeItems) ---- *)

  datatype axis_sel =
      IdxSel of int
    | EllipsisSel

  fun selectAxisIndices (summarize : bool, edgeItems : int, len : int) : axis_sel list =
    let
      val e = Int.max (1, edgeItems)
    in
      if not summarize orelse e >= len orelse len - e <= e then
        List.tabulate (len, IdxSel)
      else
        List.tabulate (e, IdxSel) @ [EllipsisSel] @ List.tabulate (e, fn i => IdxSel (len - e + i))
    end

  fun padLeft (w : int, s : string) : string =
    let val k = w - String.size s
    in if k <= 0 then s else CharVector.tabulate (k, fn _ => #" ") ^ s end

  fun displayedLeaves (shp : int list, summarize : bool, edgeItems : int) : IntInf.int =
    let
      val e = Int.max (1, edgeItems)
    in
      List.foldl (fn (d, acc) =>
        let
          val k =
            if not summarize orelse e >= d orelse d - e <= e then d
            else 2 * e
        in
          IntInf.* (acc, IntInf.fromInt k)
        end) (IntInf.fromInt 1) shp
    end

  fun buildBodyDoc (opts : print_options, shp : int list, dt : 'a TensorDtype.dtype,
                    summarize : bool, getElem : int list -> 'a) : unit Pretty.doc =
    let
      val rk = List.length shp
      val fmt = mkElemFormatter opts dt
      val ellText = if #unicode opts then "..." else "..."
    in
      if rk = 0 then
        Pretty.text (fmt (getElem []))
      else if List.exists (fn d => d = 0) shp then
        Pretty.text "[]"
      else
        let
          val reqEdge = Int.max (1, #edgeItems opts)
          val leafCap = IntInf.fromInt (Int.max (4096, Int.max (0, #threshold opts)))
          val effEdgeOpt =
            if not summarize then SOME reqEdge
            else if IntInf.<= (displayedLeaves (shp, true, reqEdge), leafCap) then SOME reqEdge
            else if IntInf.<= (displayedLeaves (shp, true, 1), leafCap) then SOME 1
            else NONE
        in
          case effEdgeOpt of
            NONE =>
              (* High-rank tensor whose summarized corner grid still exceeds `leafCap`:
                 emit a bounded O(rank) first/last summary without exponential traversal. *)
              let
                val firstStr = fmt (getElem (List.map (fn _ => 0) shp))
                val lastStr = fmt (getElem (List.map (fn d => d - 1) shp))
              in
                Pretty.sequence {opening = "[", closing = "]", separator = ","}
                  [Pretty.text firstStr, Pretty.text ellText, Pretty.text lastStr]
              end
          | SOME edge =>
              let
                val axisSels =
                  Vector.fromList (List.map (fn len => selectAxisIndices (summarize, edge, len)) shp)
                (* First pass: format each displayed leaf once, recording max column width. *)
                val maxWidthRef = ref 0
                val revStrsRef = ref ([] : string list)
                fun collectStrs (axis, revCoords) =
                  if axis = rk then
                    let
                      val s = fmt (getElem (List.rev revCoords))
                      val w = String.size s
                      val () = if w > !maxWidthRef then maxWidthRef := w else ()
                      val () = revStrsRef := s :: !revStrsRef
                    in
                      ()
                    end
                  else
                    List.app (fn IdxSel idx => collectStrs (axis + 1, idx :: revCoords)
                               | EllipsisSel => ())
                             (Vector.sub (axisSels, axis))
                val () = collectStrs (0, [])
                val colW = !maxWidthRef
                val strs = Vector.fromList (List.rev (!revStrsRef))
                val posRef = ref 0
                fun nextStr () =
                  let
                    val i = !posRef
                    val () = posRef := i + 1
                  in
                    Vector.sub (strs, i)
                  end

                fun renderAxis (axis : int) : unit Pretty.doc =
                  let
                    val sels = Vector.sub (axisSels, axis)
                  in
                    if axis = rk - 1 then
                      let
                        val items =
                          List.map (fn IdxSel _ => Pretty.text (padLeft (colW, nextStr ()))
                                     | EllipsisSel => Pretty.text ellText) sels
                      in
                        Pretty.sequence {opening = "[", closing = "]", separator = ","} items
                      end
                    else
                      let
                        val innerDocs =
                          List.map (fn IdxSel _ => renderAxis (axis + 1)
                                     | EllipsisSel => Pretty.text ellText) sels
                        val blankLines = rk - 1 - axis
                        fun interleave [] = []
                          | interleave [d] = [d]
                          | interleave (d :: ds) =
                              let
                                val sepBreaks =
                                  if blankLines >= 2 then
                                    [Pretty.text ",", Pretty.hardline, Pretty.hardline]
                                  else
                                    [Pretty.text ",", Pretty.hardline]
                              in
                                d :: sepBreaks @ interleave ds
                              end
                      in
                        Pretty.concat [Pretty.text "[", Pretty.align (Pretty.concat (interleave innerDocs)), Pretty.text "]"]
                      end
                  end
              in
                renderAxis 0
              end
        end
    end

  fun shapeString (shp : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString shp) ^ "]"

  fun docCore (opts : print_options) (t : 'a Tensor.t) : unit Pretty.doc =
    let
      val shp = Tensor.shape t
      val dt = Tensor.dtype t
      val sz = Tensor.size t
      val summarize = sz > #threshold opts
      val body = buildBodyDoc (opts, shp, dt, summarize, fn coords => Tensor.get (t, coords))
      val metaParts =
        (if #showShape opts then ["shape=" ^ shapeString shp] else []) @
        (if #showDtype opts then ["dtype=" ^ TensorDtype.name dt] else [])
    in
      if List.null metaParts then
        Pretty.concat [Pretty.text "tensor(", Pretty.align body, Pretty.text ")"]
      else
        let
          val metaStr = String.concatWith ", " metaParts
        in
          Pretty.group (Pretty.concat [
            Pretty.text "tensor(",
            Pretty.align body,
            Pretty.text ",",
            Pretty.line,
            Pretty.text (metaStr ^ ")")
          ])
        end
    end

  fun doc (opts : print_options) (t : 'a Tensor.t) : unit Pretty.doc =
    docCore opts t

  fun docDyn (opts : print_options) (dyn : DynTensor.t) : unit Pretty.doc =
    case dyn of
      DynTensor.F64 t => doc opts t
    | DynTensor.F32 t => doc opts t
    | DynTensor.F16 t => doc opts t
    | DynTensor.BF16 t => doc opts t
    | DynTensor.C128 t => doc opts t
    | DynTensor.C64 t => doc opts t
    | DynTensor.I64 t => doc opts t
    | DynTensor.I32 t => doc opts t
    | DynTensor.I16 t => doc opts t
    | DynTensor.I8 t => doc opts t
    | DynTensor.U64 t => doc opts t
    | DynTensor.U32 t => doc opts t
    | DynTensor.U16 t => doc opts t
    | DynTensor.U8 t => doc opts t
    | DynTensor.Bool t => doc opts t
    | DynTensor.IntInf t => doc opts t
    | DynTensor.Rational t => doc opts t
    | DynTensor.Boxed _ =>
        let
          val shp = DynTensor.shape dyn
          val dtId = DynTensor.dtypeId dyn
          val metaParts =
            (if #showShape opts then ["shape=" ^ shapeString shp] else []) @
            (if #showDtype opts then ["dtype=" ^ TensorDtype.idName dtId] else [])
        in
          Pretty.text ("tensor(<boxed>" ^
            (if List.null metaParts then "" else ", " ^ String.concatWith ", " metaParts) ^ ")")
        end

  fun toStringWith (opts : print_options) (t : 'a Tensor.t) : string =
    Pretty.render (Int.max (20, #lineWidth opts)) (doc opts t)

  fun toString (t : 'a Tensor.t) : string =
    toStringWith defaultOptions t

  fun dynToString (dyn : DynTensor.t) : string =
    Pretty.render (Int.max (20, #lineWidth defaultOptions)) (docDyn defaultOptions dyn)
end
