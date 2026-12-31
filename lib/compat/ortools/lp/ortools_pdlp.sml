(* Shallow vendor-isolated Google OR-Tools v10.0 PDLP compatibility facade
   delegating 100% of matrix-free PDHG solving and Protobuf parameter codecs
   to `OptPdlp` and `OptProto`.

   Implements: ORTOOLS_PDLP *)
structure OrToolsPdlp :> ORTOOLS_PDLP =
struct
  structure E = OptError
  structure L = OptLimits
  structure M = OptModel

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense
  datatype optimality_norm = datatype OptPdlp.optimality_norm
  datatype step_rule = datatype OptPdlp.step_rule
  datatype restart_scheme = datatype OptPdlp.restart_scheme

  type params = OptPdlp.options
  type solution = OptPdlp.solution

  type quadratic_program = {
    name : string,
    sense : sense,
    objOffset : real,
    numVars : int,
    numCons : int,
    varNames : string IntMap.map,
    varLo : real IntMap.map,
    varHi : real IntMap.map,
    varObj : real IntMap.map,
    varQuad : real IntMap.map,
    conNames : string IntMap.map,
    conLo : real IntMap.map,
    conHi : real IntMap.map,
    rows : real IntMap.map IntMap.map
  }

  val defaultParams : params = OptPdlp.defaultOptions

  fun isPosInf (x : real) : bool =
    not (Real.isNan x) andalso not (Real.isFinite x) andalso x > 0.0

  fun isNegInf (x : real) : bool =
    not (Real.isNan x) andalso not (Real.isFinite x) andalso x < 0.0

  fun checkFinite (ctx : string, x : real) : unit =
    if Real.isFinite x then ()
    else E.fail (E.NonFiniteInput, ctx ^ " must be finite")

  fun checkBounds (ctx : string, lo : real, hi : real) : unit =
    if Real.isNan lo orelse Real.isNan hi then
      E.fail (E.NonFiniteInput, ctx ^ " bound contains NaN")
    else if isPosInf lo then
      E.fail (E.InvalidModel, ctx ^ " lower bound cannot be +inf")
    else if isNegInf hi then
      E.fail (E.InvalidModel, ctx ^ " upper bound cannot be -inf")
    else ()

  fun getOr (m : 'a IntMap.map, k : int, def : 'a) : 'a =
    case IntMap.find (m, k) of
      SOME v => v
    | NONE => def

  fun empty () : quadratic_program = {
    name = "pdlp_qp",
    sense = OptLp.Minimize,
    objOffset = 0.0,
    numVars = 0,
    numCons = 0,
    varNames = IntMap.empty,
    varLo = IntMap.empty,
    varHi = IntMap.empty,
    varObj = IntMap.empty,
    varQuad = IntMap.empty,
    conNames = IntMap.empty,
    conLo = IntMap.empty,
    conHi = IntMap.empty,
    rows = IntMap.empty
  }

  fun withName (name : string, qp : quadratic_program) : quadratic_program = {
    name = name,
    sense = #sense qp,
    objOffset = #objOffset qp,
    numVars = #numVars qp,
    numCons = #numCons qp,
    varNames = #varNames qp,
    varLo = #varLo qp,
    varHi = #varHi qp,
    varObj = #varObj qp,
    varQuad = #varQuad qp,
    conNames = #conNames qp,
    conLo = #conLo qp,
    conHi = #conHi qp,
    rows = #rows qp
  }

  fun numVariables (qp : quadratic_program) : int = #numVars qp
  fun numConstraints (qp : quadratic_program) : int = #numCons qp

  fun addVariable ({name, lower, upper} : {name : string, lower : real, upper : real})
                  (qp : quadratic_program) : int * quadratic_program =
    let
      val col = #numVars qp
      val vname = if name = "" then "x" ^ Int.toString col else name
      val () = checkBounds ("variable " ^ vname, lower, upper)
    in
      (col,
       {name = #name qp,
        sense = #sense qp,
        objOffset = #objOffset qp,
        numVars = col + 1,
        numCons = #numCons qp,
        varNames = IntMap.insert (#varNames qp, col, vname),
        varLo = IntMap.insert (#varLo qp, col, lower),
        varHi = IntMap.insert (#varHi qp, col, upper),
        varObj = #varObj qp,
        varQuad = #varQuad qp,
        conNames = #conNames qp,
        conLo = #conLo qp,
        conHi = #conHi qp,
        rows = #rows qp})
    end

  fun addConstraint ({name, lower, upper} : {name : string, lower : real, upper : real})
                    (qp : quadratic_program) : int * quadratic_program =
    let
      val row = #numCons qp
      val cname = if name = "" then "c" ^ Int.toString row else name
      val () = checkBounds ("constraint " ^ cname, lower, upper)
    in
      (row,
       {name = #name qp,
        sense = #sense qp,
        objOffset = #objOffset qp,
        numVars = #numVars qp,
        numCons = row + 1,
        varNames = #varNames qp,
        varLo = #varLo qp,
        varHi = #varHi qp,
        varObj = #varObj qp,
        varQuad = #varQuad qp,
        conNames = IntMap.insert (#conNames qp, row, cname),
        conLo = IntMap.insert (#conLo qp, row, lower),
        conHi = IntMap.insert (#conHi qp, row, upper),
        rows = #rows qp})
    end

  fun setVariableBounds ({col, lower, upper} : {col : int, lower : real, upper : real})
                        (qp : quadratic_program) : quadratic_program =
    let
      val () =
        if col < 0 orelse col >= #numVars qp then
          E.fail (E.ShapeMismatch, "setVariableBounds: variable index out of range")
        else checkBounds ("variable " ^ Int.toString col, lower, upper)
    in
      {name = #name qp,
       sense = #sense qp,
       objOffset = #objOffset qp,
       numVars = #numVars qp,
       numCons = #numCons qp,
       varNames = #varNames qp,
       varLo = IntMap.insert (#varLo qp, col, lower),
       varHi = IntMap.insert (#varHi qp, col, upper),
       varObj = #varObj qp,
       varQuad = #varQuad qp,
       conNames = #conNames qp,
       conLo = #conLo qp,
       conHi = #conHi qp,
       rows = #rows qp}
    end

  fun setConstraintBounds ({row, lower, upper} : {row : int, lower : real, upper : real})
                          (qp : quadratic_program) : quadratic_program =
    let
      val () =
        if row < 0 orelse row >= #numCons qp then
          E.fail (E.ShapeMismatch, "setConstraintBounds: constraint index out of range")
        else checkBounds ("constraint " ^ Int.toString row, lower, upper)
    in
      {name = #name qp,
       sense = #sense qp,
       objOffset = #objOffset qp,
       numVars = #numVars qp,
       numCons = #numCons qp,
       varNames = #varNames qp,
       varLo = #varLo qp,
       varHi = #varHi qp,
       varObj = #varObj qp,
       varQuad = #varQuad qp,
       conNames = #conNames qp,
       conLo = IntMap.insert (#conLo qp, row, lower),
       conHi = IntMap.insert (#conHi qp, row, upper),
       rows = #rows qp}
    end

  fun setCoefficient ({row, col, coeff} : {row : int, col : int, coeff : real})
                     (qp : quadratic_program) : quadratic_program =
    let
      val () =
        if row < 0 orelse row >= #numCons qp then
          E.fail (E.ShapeMismatch, "setCoefficient: constraint index out of range")
        else if col < 0 orelse col >= #numVars qp then
          E.fail (E.ShapeMismatch, "setCoefficient: variable index out of range")
        else checkFinite ("setCoefficient", coeff)
      val rowMap = getOr (#rows qp, row, IntMap.empty)
      val rowMap' =
        if Real.== (coeff, 0.0) then IntMap.remove (rowMap, col)
        else IntMap.insert (rowMap, col, coeff)
      val rows' =
        if IntMap.isEmpty rowMap' then IntMap.remove (#rows qp, row)
        else IntMap.insert (#rows qp, row, rowMap')
    in
      {name = #name qp,
       sense = #sense qp,
       objOffset = #objOffset qp,
       numVars = #numVars qp,
       numCons = #numCons qp,
       varNames = #varNames qp,
       varLo = #varLo qp,
       varHi = #varHi qp,
       varObj = #varObj qp,
       varQuad = #varQuad qp,
       conNames = #conNames qp,
       conLo = #conLo qp,
       conHi = #conHi qp,
       rows = rows'}
    end

  fun setObjectiveCoefficient ({col, coeff} : {col : int, coeff : real})
                              (qp : quadratic_program) : quadratic_program =
    let
      val () =
        if col < 0 orelse col >= #numVars qp then
          E.fail (E.ShapeMismatch, "setObjectiveCoefficient: variable index out of range")
        else checkFinite ("setObjectiveCoefficient", coeff)
      val varObj' =
        if Real.== (coeff, 0.0) then IntMap.remove (#varObj qp, col)
        else IntMap.insert (#varObj qp, col, coeff)
    in
      {name = #name qp,
       sense = #sense qp,
       objOffset = #objOffset qp,
       numVars = #numVars qp,
       numCons = #numCons qp,
       varNames = #varNames qp,
       varLo = #varLo qp,
       varHi = #varHi qp,
       varObj = varObj',
       varQuad = #varQuad qp,
       conNames = #conNames qp,
       conLo = #conLo qp,
       conHi = #conHi qp,
       rows = #rows qp}
    end

  fun setObjectiveDiagonalQuad ({col, coeff} : {col : int, coeff : real})
                               (qp : quadratic_program) : quadratic_program =
    let
      val () =
        if col < 0 orelse col >= #numVars qp then
          E.fail (E.ShapeMismatch, "setObjectiveDiagonalQuad: variable index out of range")
        else checkFinite ("setObjectiveDiagonalQuad", coeff)
      val varQuad' =
        if Real.== (coeff, 0.0) then IntMap.remove (#varQuad qp, col)
        else IntMap.insert (#varQuad qp, col, coeff)
    in
      {name = #name qp,
       sense = #sense qp,
       objOffset = #objOffset qp,
       numVars = #numVars qp,
       numCons = #numCons qp,
       varNames = #varNames qp,
       varLo = #varLo qp,
       varHi = #varHi qp,
       varObj = #varObj qp,
       varQuad = varQuad',
       conNames = #conNames qp,
       conLo = #conLo qp,
       conHi = #conHi qp,
       rows = #rows qp}
    end

  fun setObjectiveOffset (offset : real) (qp : quadratic_program) : quadratic_program =
    let
      val () = checkFinite ("setObjectiveOffset", offset)
    in
      {name = #name qp,
       sense = #sense qp,
       objOffset = offset,
       numVars = #numVars qp,
       numCons = #numCons qp,
       varNames = #varNames qp,
       varLo = #varLo qp,
       varHi = #varHi qp,
       varObj = #varObj qp,
       varQuad = #varQuad qp,
       conNames = #conNames qp,
       conLo = #conLo qp,
       conHi = #conHi qp,
       rows = #rows qp}
    end

  fun setMaximization (isMax : bool) (qp : quadratic_program) : quadratic_program = {
    name = #name qp,
    sense = if isMax then OptLp.Maximize else OptLp.Minimize,
    objOffset = #objOffset qp,
    numVars = #numVars qp,
    numCons = #numCons qp,
    varNames = #varNames qp,
    varLo = #varLo qp,
    varHi = #varHi qp,
    varObj = #varObj qp,
    varQuad = #varQuad qp,
    conNames = #conNames qp,
    conLo = #conLo qp,
    conHi = #conHi qp,
    rows = #rows qp
  }

  fun toOptPdlpProblem (qp : quadratic_program) : OptPdlp.problem =
    let
      val m = #numCons qp
      val n = #numVars qp
      val trips =
        IntMap.foldli (fn (r, rowMap, acc) =>
          IntMap.foldli (fn (c, v, a2) => (r, c, v) :: a2) acc rowMap) [] (#rows qp)
      val aMat =
        if List.null trips then SparseMat.empty TensorDtype.f64 (m, n)
        else SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = n, entries = trips}
      val qOpt =
        if IntMap.isEmpty (#varQuad qp) then NONE
        else SOME (RealVector.tabulate (n, fn j => getOr (#varQuad qp, j, 0.0)))
    in
      {sense = #sense qp,
       q = qOpt,
       c = RealVector.tabulate (n, fn j => getOr (#varObj qp, j, 0.0)),
       objOffset = #objOffset qp,
       a = aMat,
       rowLower = RealVector.tabulate (m, fn i => getOr (#conLo qp, i, Real.negInf)),
       rowUpper = RealVector.tabulate (m, fn i => getOr (#conHi qp, i, Real.posInf)),
       colLower = RealVector.tabulate (n, fn j => getOr (#varLo qp, j, Real.negInf)),
       colUpper = RealVector.tabulate (n, fn j => getOr (#varHi qp, j, Real.posInf))}
    end

  fun fromOptPdlpProblem (prob : OptPdlp.problem) : quadratic_program =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val csr = SparseMat.toCsr (#a prob)
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val vv = SparseMat.valuesReal csr

      fun buildVars (j, vn, vl, vh, vo, vq) =
        if j >= n then (vn, vl, vh, vo, vq)
        else
          let
            val cj = RealVector.sub (#c prob, j)
            val vo' = if Real.== (cj, 0.0) then vo else IntMap.insert (vo, j, cj)
            val vq' =
              case #q prob of
                NONE => vq
              | SOME qv =>
                  let val qj = RealVector.sub (qv, j)
                  in if Real.== (qj, 0.0) then vq else IntMap.insert (vq, j, qj) end
          in
            buildVars (j + 1,
              IntMap.insert (vn, j, "x" ^ Int.toString j),
              IntMap.insert (vl, j, RealVector.sub (#colLower prob, j)),
              IntMap.insert (vh, j, RealVector.sub (#colUpper prob, j)),
              vo', vq')
          end
      val (varNames, varLo, varHi, varObj, varQuad) =
        buildVars (0, IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty)

      fun buildCons (i, cn, cl, ch, rm) =
        if i >= m then (cn, cl, ch, rm)
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            fun rowLoop (p, rowMap) =
              if p >= e then rowMap
              else
                let val v = RealVector.sub (vv, p)
                in
                  if Real.== (v, 0.0) then rowLoop (p + 1, rowMap)
                  else rowLoop (p + 1, IntMap.insert (rowMap, Vector.sub (ci, p), v))
                end
            val rowMap = rowLoop (s, IntMap.empty)
            val rm' = if IntMap.isEmpty rowMap then rm else IntMap.insert (rm, i, rowMap)
          in
            buildCons (i + 1,
              IntMap.insert (cn, i, "c" ^ Int.toString i),
              IntMap.insert (cl, i, RealVector.sub (#rowLower prob, i)),
              IntMap.insert (ch, i, RealVector.sub (#rowUpper prob, i)),
              rm')
          end
      val (conNames, conLo, conHi, rows) =
        buildCons (0, IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty)
    in
      {name = "pdlp_qp",
       sense = #sense prob,
       objOffset = #objOffset prob,
       numVars = n,
       numCons = m,
       varNames = varNames,
       varLo = varLo,
       varHi = varHi,
       varObj = varObj,
       varQuad = varQuad,
       conNames = conNames,
       conLo = conLo,
       conHi = conHi,
       rows = rows}
    end

  fun fromOptLpProblem (prob : OptLp.problem) : quadratic_program =
    fromOptPdlpProblem {
      sense = #sense prob,
      q = NONE,
      c = #c prob,
      objOffset = #objOffset prob,
      a = #a prob,
      rowLower = #rowLower prob,
      rowUpper = #rowUpper prob,
      colLower = #colLower prob,
      colUpper = #colUpper prob
    }

  fun toOptModel (qp : quadratic_program) : M.t =
    let
      val n = #numVars qp
      val m = #numCons qp
      val names = List.tabulate (n, fn j => getOr (#varNames qp, j, "x" ^ Int.toString j))
      val loVec = RealVector.tabulate (n, fn j => getOr (#varLo qp, j, Real.negInf))
      val hiVec = RealVector.tabulate (n, fn j => getOr (#varHi qp, j, Real.posInf))
      val objVec = RealVector.tabulate (n, fn j => getOr (#varObj qp, j, 0.0))
      val m0 = M.setSense (#sense qp, M.withName (#name qp, M.empty ()))
      val m1 = M.addVars {
        count = n, names = SOME names,
        lower = Real.negInf, upper = Real.posInf, kind = M.Continuous
      } m0
      val m2 = M.setAllBounds {lower = loVec, upper = hiVec} m1
      val m3 = M.setLinObj {coeffs = objVec, offset = #objOffset qp} m2
      val m4 =
        if IntMap.isEmpty (#varQuad qp) then m3
        else
          let
            val diagEntries =
              IntMap.foldli (fn (j, qj, acc) => (j, j, qj) :: acc) [] (#varQuad qp)
            val qMat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = diagEntries}
          in
            M.setQuadObj qMat m3
          end
      fun addCons (i, acc) =
        if i >= m then acc
        else
          let
            val cname = getOr (#conNames qp, i, "c" ^ Int.toString i)
            val lo = getOr (#conLo qp, i, Real.negInf)
            val hi = getOr (#conHi qp, i, Real.posInf)
            val terms = IntMap.toList (getOr (#rows qp, i, IntMap.empty))
          in
            addCons (i + 1, M.addLinCon {name = cname, coeffs = terms, lower = lo, upper = hi} acc)
          end
    in
      addCons (0, m4)
    end

  fun fromOptModel (model : M.t) : quadratic_program =
    let
      val v = M.inspect model
      val () =
        if Vector.length (#quadCons v) > 0 orelse Vector.length (#socCons v) > 0 orelse
           Vector.length (#sdpCons v) > 0 orelse isSome (#nonlinObj v) orelse
           Vector.length (#nonlinCons v) > 0 then
          E.fail (E.UnsupportedProblemClass,
            "OrToolsPdlp supports only linear programs and diagonal quadratic programs")
        else ()
      val n = Vector.length (#varNames v)
      val m = Vector.length (#linCons v)

      val varQuad =
        case #quadObj v of
          NONE => IntMap.empty
        | SOME qMat =>
            let
              val csr = SparseMat.toCsr qMat
              val nr = SparseMat.rows csr
              val rp = SparseMat.rowPtr csr
              val ci = SparseMat.colIdx csr
              val vv = SparseMat.valuesReal csr
              fun rowLoop (r, acc) =
                if r >= nr then acc
                else
                  let
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun colLoop (p, a2) =
                      if p >= e then a2
                      else
                        let
                          val c = Vector.sub (ci, p)
                          val qv = RealVector.sub (vv, p)
                        in
                          if Real.== (qv, 0.0) then colLoop (p + 1, a2)
                          else if r <> c then
                            E.fail (E.UnsupportedProblemClass,
                              "OrToolsPdlp supports only diagonal quadratic objectives")
                          else
                            let val next = getOr (a2, r, 0.0) + qv
                            in
                              if Real.== (next, 0.0) then colLoop (p + 1, IntMap.remove (a2, r))
                              else colLoop (p + 1, IntMap.insert (a2, r, next))
                            end
                        end
                  in rowLoop (r + 1, colLoop (s, acc)) end
            in rowLoop (0, IntMap.empty) end

      fun buildVars (j, vn, vl, vh, vo) =
        if j >= n then (vn, vl, vh, vo)
        else
          let
            val cj = RealVector.sub (#linObj v, j)
            val vo' = if Real.== (cj, 0.0) then vo else IntMap.insert (vo, j, cj)
          in
            buildVars (j + 1,
              IntMap.insert (vn, j, Vector.sub (#varNames v, j)),
              IntMap.insert (vl, j, RealVector.sub (#varLower v, j)),
              IntMap.insert (vh, j, RealVector.sub (#varUpper v, j)),
              vo')
          end
      val (varNames, varLo, varHi, varObj) =
        buildVars (0, IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty)

      fun buildCons (i, cn, cl, ch, rm) =
        if i >= m then (cn, cl, ch, rm)
        else
          let
            val con = Vector.sub (#linCons v, i)
            val rowMap =
              List.foldl (fn ((col, coeff), acc) =>
                let val next = getOr (acc, col, 0.0) + coeff
                in
                  if Real.== (next, 0.0) then IntMap.remove (acc, col)
                  else IntMap.insert (acc, col, next)
                end) IntMap.empty (#coeffs con)
            val rm' = if IntMap.isEmpty rowMap then rm else IntMap.insert (rm, i, rowMap)
          in
            buildCons (i + 1,
              IntMap.insert (cn, i, #name con),
              IntMap.insert (cl, i, #lower con),
              IntMap.insert (ch, i, #upper con),
              rm')
          end
      val (conNames, conLo, conHi, rows) =
        buildCons (0, IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty)
    in
      {name = #name v,
       sense = #sense v,
       objOffset = #objOffset v,
       numVars = n,
       numCons = m,
       varNames = varNames,
       varLo = varLo,
       varHi = varHi,
       varObj = varObj,
       varQuad = varQuad,
       conNames = conNames,
       conLo = conLo,
       conHi = conHi,
       rows = rows}
    end

  fun primalDualHybridGradient (params : params) (qp : quadratic_program) : solution =
    OptPdlp.solve params (toOptPdlpProblem qp)

  fun primalDualHybridGradientFromStart (params : params)
                                        (start : {x0 : RealVector.vector, y0 : RealVector.vector})
                                        (qp : quadratic_program) : solution =
    OptPdlp.solveFromStart params start (toOptPdlpProblem qp)

  fun solve (qp : quadratic_program) : solution =
    primalDualHybridGradient defaultParams qp

  val encodeParams = OptProto.encodePdlpParams
  val decodeParams = OptProto.decodePdlpParams

  fun toMpModelProto (qp : quadratic_program) : Word8Vector.vector =
    OptProto.encodeMpModel (toOptModel qp)

  fun fromMpModelProto (lim : L.t) (bytes : Word8Vector.vector) : quadratic_program =
    fromOptModel (OptProto.decodeMpModel lim bytes)
end
