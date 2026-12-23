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
      val sign = if Real.< (im, 0.0) andalso not (Real.isNan im) then "-" else "+"
      val iStr = fmtReal opts (Real.abs im)
    in
      rStr ^ sign ^ iStr ^ "j"
    end

  (* Format element with precision for float/complex via single-element cast,
     falling back to `TensorDtype.formatElem` for integers, bools, and boxed dtypes. *)

  fun fmtElem (opts : print_options) (dt : 'a TensorDtype.dtype) (v : 'a) : string =
    let
      val id = TensorDtype.id dt
    in
      if TensorDtype.isFloat id then
        let
          val x = Tensor.item (Tensor.cast TensorDtype.f64 (Tensor.scalar dt v))
        in
          fmtReal opts x
        end
      else if TensorDtype.isComplex id then
        let
          val z = Tensor.item (Tensor.cast TensorDtype.c128 (Tensor.scalar dt v))
        in
          fmtComplex opts z
        end
      else
        String.map (fn #"~" => #"-" | c => c) (TensorDtype.formatElem dt v)
    end

  (* ---- Axis Index Sampling (Threshold & EdgeItems) ---- *)

  datatype axis_sel =
      IdxSel of int
    | EllipsisSel

  fun selectAxisIndices (summarize : bool, edgeItems : int, len : int) : axis_sel list =
    let
      val e = Int.max (1, edgeItems)
    in
      if not summarize orelse len <= 2 * e then
        List.tabulate (len, IdxSel)
      else
        List.tabulate (e, IdxSel) @ [EllipsisSel] @ List.tabulate (e, fn i => IdxSel (len - e + i))
    end

  fun padLeft (w : int, s : string) : string =
    let val k = w - String.size s
    in if k <= 0 then s else CharVector.tabulate (k, fn _ => #" ") ^ s end

  fun padRight (w : int, s : string) : string =
    let val k = w - String.size s
    in if k <= 0 then s else s ^ CharVector.tabulate (k, fn _ => #" ") end

  fun buildBodyDoc (opts : print_options, shp : int list, dt : 'a TensorDtype.dtype,
                    summarize : bool, getElem : int list -> 'a) : unit Pretty.doc =
    let
      val rk = List.length shp
      val edge = #edgeItems opts
      val ellText = if #unicode opts then "..." else "..."
    in
      if rk = 0 then
        Pretty.text (fmtElem opts dt (getElem []))
      else if List.exists (fn d => d = 0) shp then
        Pretty.text "[]"
      else
        let
          (* First pass: collect formatted strings for all displayed leaves so we can
             compute a uniform column width for clean alignment. *)
          val maxWidthRef = ref 0
          fun collectStrs (axis, revCoords) =
            if axis = rk then
              let
                val s = fmtElem opts dt (getElem (List.rev revCoords))
                val w = String.size s
                val () = if w > !maxWidthRef then maxWidthRef := w else ()
              in
                ()
              end
            else
              let
                val len = List.nth (shp, axis)
                val sels = selectAxisIndices (summarize, edge, len)
              in
                List.app (fn IdxSel idx => collectStrs (axis + 1, idx :: revCoords)
                           | EllipsisSel => ()) sels
              end
          val () = collectStrs (0, [])
          val colW = !maxWidthRef
          val isFloat = TensorDtype.isFloat (TensorDtype.id dt) orelse TensorDtype.isComplex (TensorDtype.id dt)

          fun renderAxis (axis : int, revCoords : int list) : unit Pretty.doc =
            let
              val len = List.nth (shp, axis)
              val sels = selectAxisIndices (summarize, edge, len)
            in
              if axis = rk - 1 then
                let
                  val items =
                    List.map (fn IdxSel idx =>
                                 let
                                   val s = fmtElem opts dt (getElem (List.rev (idx :: revCoords)))
                                   val aligned = if isFloat then padLeft (colW, s) else padLeft (colW, s)
                                   val _ = padRight
                                 in
                                   Pretty.text aligned
                                 end
                               | EllipsisSel => Pretty.text ellText) sels
                in
                  Pretty.sequence {opening = "[", closing = "]", separator = ","} items
                end
              else
                let
                  val innerDocs =
                    List.map (fn IdxSel idx => renderAxis (axis + 1, idx :: revCoords)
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
          renderAxis (0, [])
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
      val body =
        case TensorDtype.id dt of
          TensorDtype.Boxed _ =>
            if Tensor.rank t = 0 then
              Pretty.text (TensorDtype.formatElem dt (Tensor.item t))
            else
              buildBodyDoc (opts, shp, dt, summarize, fn coords => Tensor.get (t, coords))
        | _ =>
            buildBodyDoc (opts, shp, dt, summarize, fn coords => Tensor.get (t, coords))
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
