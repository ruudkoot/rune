(* Vectorized columnar execution engine for V3 ordered-bag DataFrames. *)
structure V3Exec =
struct
  type df = {
    nrows : int,
    cols : V3Col.column list,
    rejectNaN : bool
  }

  datatype fill_strategy =
      FillConst of V3Expr.lit
    | FillForward
    | FillBackward
    | FillMean
    | FillGroupMean of string list

  exception ExecError of string

  fun findColOpt (d : df, name : string) : V3Col.column option =
    List.find (fn c => #name c = name) (#cols d)

  fun findCol (d : df, name : string) : V3Col.column =
    case findColOpt (d, name) of
      SOME c => c
    | NONE => raise ExecError ("missing column: " ^ name)

  fun makeDf (nrows : int, cols : V3Col.column list, rejectNaN : bool) : df =
    let
      fun check ([], _) = ()
        | check (c :: cs, seen) =
            if V3Col.length c <> nrows then
              raise ExecError ("column " ^ #name c ^ " length "
                               ^ Int.toString (V3Col.length c)
                               ^ " <> nrows " ^ Int.toString nrows)
            else if StringSet.member (seen, #name c) then
              raise ExecError ("duplicate column: " ^ #name c)
            else
              check (cs, StringSet.add (seen, #name c))
    in
      check (cols, StringSet.empty);
      {nrows = nrows, cols = cols, rejectNaN = rejectNaN}
    end

  fun colNames (d : df) : string list =
    List.map #name (#cols d)

  fun schema (d : df) : (string * V3Col.col_type) list =
    List.map (fn c => (#name c, V3Col.colType c)) (#cols d)

  fun takeDf (d : df, idxs : int vector) : df =
    {
      nrows = Vector.length idxs,
      cols = List.map (fn c => V3Col.take (c, idxs)) (#cols d),
      rejectNaN = #rejectNaN d
    }

  (* ---- Scalar & Vectorized Expression Evaluation ---- *)

  fun scalarOfLit (l : V3Expr.lit) : V3Col.scalar =
    case l of
      V3Expr.LNull => V3Col.SNull
    | V3Expr.LInt n => V3Col.SInt n
    | V3Expr.LInt64 n => V3Col.SInt64 n
    | V3Expr.LReal r => V3Col.SReal r
    | V3Expr.LBool b => V3Col.SBool b
    | V3Expr.LStr s => V3Col.SStr s
    | V3Expr.LDate rd => V3Col.SDate rd

  fun typeOfLit (l : V3Expr.lit) : V3Col.col_type =
    case l of
      V3Expr.LNull => V3Col.TStr
    | V3Expr.LInt _ => V3Col.TInt
    | V3Expr.LInt64 _ => V3Col.TInt64
    | V3Expr.LReal _ => V3Col.TReal
    | V3Expr.LBool _ => V3Col.TBool
    | V3Expr.LStr _ => V3Col.TStr
    | V3Expr.LDate _ => V3Col.TDate

  fun broadcastLit (name : string, n : int, l : V3Expr.lit) : V3Col.column =
    case l of
      V3Expr.LNull => V3Col.allNull (name, V3Col.TStr, n)
    | V3Expr.LInt x => V3Col.fromIntVec (name, Vector.tabulate (n, fn _ => x))
    | V3Expr.LInt64 x => V3Col.fromInt64Vec (name, Vector.tabulate (n, fn _ => x))
    | V3Expr.LReal r => V3Col.fromRealVec (name, RealVector.tabulate (n, fn _ => r))
    | V3Expr.LBool b =>
        let val byte = if b then 0wxFF else 0w0
        in {name = name,
            data = V3Col.BoolBits {
              len = n,
              bits = Word8Vector.tabulate ((n + 7) div 8, fn _ => byte)
            },
            validity = NONE}
        end
    | V3Expr.LStr s => V3Col.fromStrVec (name, Vector.tabulate (n, fn _ => s))
    | V3Expr.LDate rd => V3Col.fromDateVec (name, Vector.tabulate (n, fn _ => rd))

  fun scalarEq (rejectNaN : bool) (a : V3Col.scalar, b : V3Col.scalar) : bool =
    case (a, b) of
      (V3Col.SNull, V3Col.SNull) => true
    | (V3Col.SNull, _) => false
    | (_, V3Col.SNull) => false
    | (V3Col.SInt x, V3Col.SInt y) => x = y
    | (V3Col.SInt64 x, V3Col.SInt64 y) => x = y
    | (V3Col.SInt x, V3Col.SInt64 y) => Int64.fromInt x = y
    | (V3Col.SInt64 x, V3Col.SInt y) => x = Int64.fromInt y
    | (V3Col.SReal x, V3Col.SReal y) =>
        if rejectNaN andalso (Real.isNan x orelse Real.isNan y) then raise OrdHash.NaNKey
        else #compare OrdHash.realTotal (x, y) = EQUAL
    | (V3Col.SInt x, V3Col.SReal y) =>
        #compare OrdHash.realTotal (Real.fromInt x, y) = EQUAL
    | (V3Col.SReal x, V3Col.SInt y) =>
        #compare OrdHash.realTotal (x, Real.fromInt y) = EQUAL
    | (V3Col.SInt64 x, V3Col.SReal y) =>
        #compare OrdHash.realTotal (Real.fromLargeInt (Int64.toLarge x), y) = EQUAL
    | (V3Col.SReal x, V3Col.SInt64 y) =>
        #compare OrdHash.realTotal (x, Real.fromLargeInt (Int64.toLarge y)) = EQUAL
    | (V3Col.SBool x, V3Col.SBool y) => x = y
    | (V3Col.SStr x, V3Col.SStr y) => x = y
    | (V3Col.SDate x, V3Col.SDate y) => x = y
    | (V3Col.SList d1, V3Col.SList d2) => V3Col.compareColData (d1, d2, rejectNaN) = EQUAL
    | _ => false

  fun scalarCmpNonNull (a : V3Col.scalar, b : V3Col.scalar) : order option =
    case (a, b) of
      (V3Col.SInt x, V3Col.SInt y) => SOME (Int.compare (x, y))
    | (V3Col.SInt64 x, V3Col.SInt64 y) => SOME (Int64.compare (x, y))
    | (V3Col.SInt x, V3Col.SInt64 y) => SOME (Int64.compare (Int64.fromInt x, y))
    | (V3Col.SInt64 x, V3Col.SInt y) => SOME (Int64.compare (x, Int64.fromInt y))
    | (V3Col.SReal x, V3Col.SReal y) =>
        if Real.isNan x orelse Real.isNan y then NONE else SOME (Real.compare (x, y))
    | (V3Col.SInt x, V3Col.SReal y) =>
        if Real.isNan y then NONE else SOME (Real.compare (Real.fromInt x, y))
    | (V3Col.SReal x, V3Col.SInt y) =>
        if Real.isNan x then NONE else SOME (Real.compare (x, Real.fromInt y))
    | (V3Col.SInt64 x, V3Col.SReal y) =>
        if Real.isNan y then NONE else SOME (Real.compare (Real.fromLargeInt (Int64.toLarge x), y))
    | (V3Col.SReal x, V3Col.SInt64 y) =>
        if Real.isNan x then NONE else SOME (Real.compare (x, Real.fromLargeInt (Int64.toLarge y)))
    | (V3Col.SBool x, V3Col.SBool y) => SOME (#compare OrdHash.bool (x, y))
    | (V3Col.SStr x, V3Col.SStr y) => SOME (String.compare (x, y))
    | (V3Col.SDate x, V3Col.SDate y) => SOME (Int.compare (x, y))
    | _ => NONE

  fun scalarBool2 (s : V3Col.scalar) : bool =
    case s of
      V3Col.SBool b => b
    | V3Col.SNull => false
    | V3Col.SInt n => n <> 0
    | V3Col.SInt64 n => n <> (0 : Int64.int)
    | _ => raise ExecError "expected boolean scalar"

  fun scalarToReal (s : V3Col.scalar) : real option =
    case s of
      V3Col.SNull => NONE
    | V3Col.SReal r => SOME r
    | V3Col.SInt x => SOME (Real.fromInt x)
    | V3Col.SInt64 x => SOME (Real.fromLargeInt (Int64.toLarge x))
    | V3Col.SBool b => SOME (if b then 1.0 else 0.0)
    | _ => raise ExecError "expected numeric scalar"

  fun evalBinScalar (rejectNaN : bool) (op0 : V3Expr.bin_op, a : V3Col.scalar, b : V3Col.scalar)
                    : V3Col.scalar =
    case op0 of
      V3Expr.BEqMissing => V3Col.SBool (scalarEq rejectNaN (a, b))
    | V3Expr.BAnd => V3Col.SBool (scalarBool2 a andalso scalarBool2 b)
    | V3Expr.BOr => V3Col.SBool (scalarBool2 a orelse scalarBool2 b)
    | V3Expr.BAnd3 =>
        (case (a, b) of
           (V3Col.SBool false, _) => V3Col.SBool false
         | (_, V3Col.SBool false) => V3Col.SBool false
         | (V3Col.SBool true, V3Col.SBool true) => V3Col.SBool true
         | _ => V3Col.SNull)
    | V3Expr.BOr3 =>
        (case (a, b) of
           (V3Col.SBool true, _) => V3Col.SBool true
         | (_, V3Col.SBool true) => V3Col.SBool true
         | (V3Col.SBool false, V3Col.SBool false) => V3Col.SBool false
         | _ => V3Col.SNull)
    | V3Expr.BEq3 =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | (V3Col.SReal x, V3Col.SReal y) =>
             if Real.isNan x orelse Real.isNan y then V3Col.SBool false
             else V3Col.SBool (Real.== (x, y))
         | _ => V3Col.SBool (scalarEq rejectNaN (a, b)))
    | V3Expr.BNeq3 =>
        (case evalBinScalar rejectNaN (V3Expr.BEq3, a, b) of
           V3Col.SNull => V3Col.SNull
         | V3Col.SBool x => V3Col.SBool (not x)
         | other => other)
    | V3Expr.BEq =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | (V3Col.SReal x, V3Col.SReal y) =>
             if Real.isNan x orelse Real.isNan y then V3Col.SBool false
             else V3Col.SBool (Real.== (x, y))
         | _ => V3Col.SBool (scalarEq rejectNaN (a, b)))
    | V3Expr.BNeq =>
        (case evalBinScalar rejectNaN (V3Expr.BEq, a, b) of
           V3Col.SNull => V3Col.SNull
         | V3Col.SBool x => V3Col.SBool (not x)
         | other => other)
    | V3Expr.BGt =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | _ =>
             case scalarCmpNonNull (a, b) of
               SOME GREATER => V3Col.SBool true
             | SOME _ => V3Col.SBool false
             | NONE => V3Col.SBool false)
    | V3Expr.BLt =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | _ =>
             case scalarCmpNonNull (a, b) of
               SOME LESS => V3Col.SBool true
             | SOME _ => V3Col.SBool false
             | NONE => V3Col.SBool false)
    | V3Expr.BGe =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | _ =>
             case scalarCmpNonNull (a, b) of
               SOME GREATER => V3Col.SBool true
             | SOME EQUAL => V3Col.SBool true
             | _ => V3Col.SBool false)
    | V3Expr.BLe =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | _ =>
             case scalarCmpNonNull (a, b) of
               SOME LESS => V3Col.SBool true
             | SOME EQUAL => V3Col.SBool true
             | _ => V3Col.SBool false)
    | V3Expr.BAdd =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | (V3Col.SInt x, V3Col.SInt y) => V3Col.SInt (x + y)
         | (V3Col.SInt64 x, V3Col.SInt64 y) => V3Col.SInt64 (Int64.+ (x, y))
         | (V3Col.SInt x, V3Col.SInt64 y) => V3Col.SInt64 (Int64.+ (Int64.fromInt x, y))
         | (V3Col.SInt64 x, V3Col.SInt y) => V3Col.SInt64 (Int64.+ (x, Int64.fromInt y))
         | (V3Col.SDate rd, V3Col.SInt d) => V3Col.SDate (rd + d)
         | _ =>
             case (scalarToReal a, scalarToReal b) of
               (SOME rx, SOME ry) => V3Col.SReal (rx + ry)
             | _ => V3Col.SNull)
    | V3Expr.BSub =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | (V3Col.SInt x, V3Col.SInt y) => V3Col.SInt (x - y)
         | (V3Col.SInt64 x, V3Col.SInt64 y) => V3Col.SInt64 (Int64.- (x, y))
         | (V3Col.SInt x, V3Col.SInt64 y) => V3Col.SInt64 (Int64.- (Int64.fromInt x, y))
         | (V3Col.SInt64 x, V3Col.SInt y) => V3Col.SInt64 (Int64.- (x, Int64.fromInt y))
         | (V3Col.SDate rd, V3Col.SInt d) => V3Col.SDate (rd - d)
         | (V3Col.SDate rd1, V3Col.SDate rd2) => V3Col.SInt (rd1 - rd2)
         | _ =>
             case (scalarToReal a, scalarToReal b) of
               (SOME rx, SOME ry) => V3Col.SReal (rx - ry)
             | _ => V3Col.SNull)
    | V3Expr.BMul =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | (V3Col.SInt x, V3Col.SInt y) => V3Col.SInt (x * y)
         | (V3Col.SInt64 x, V3Col.SInt64 y) => V3Col.SInt64 (Int64.* (x, y))
         | (V3Col.SInt x, V3Col.SInt64 y) => V3Col.SInt64 (Int64.* (Int64.fromInt x, y))
         | (V3Col.SInt64 x, V3Col.SInt y) => V3Col.SInt64 (Int64.* (x, Int64.fromInt y))
         | _ =>
             case (scalarToReal a, scalarToReal b) of
               (SOME rx, SOME ry) => V3Col.SReal (rx * ry)
             | _ => V3Col.SNull)
    | V3Expr.BDiv =>
        (case (scalarToReal a, scalarToReal b) of
           (NONE, _) => V3Col.SNull
         | (_, NONE) => V3Col.SNull
         | (SOME rx, SOME ry) =>
             if Real.== (ry, 0.0) then V3Col.SNull else V3Col.SReal (rx / ry))
    | V3Expr.BMod =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | (V3Col.SInt x, V3Col.SInt y) => if y = 0 then V3Col.SNull else V3Col.SInt (x mod y)
         | (V3Col.SInt64 x, V3Col.SInt64 y) =>
             if y = (0 : Int64.int) then V3Col.SNull else V3Col.SInt64 (Int64.mod (x, y))
         | _ => raise ExecError "modulo requires integer operands")
    | V3Expr.BStrConcat =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | (V3Col.SStr s1, V3Col.SStr s2) => V3Col.SStr (s1 ^ s2)
         | _ => raise ExecError "strConcat requires string operands")
    | V3Expr.BStrContains =>
        (case (a, b) of
           (V3Col.SNull, _) => V3Col.SNull
         | (_, V3Col.SNull) => V3Col.SNull
         | (V3Col.SStr s1, V3Col.SStr pat) => V3Col.SBool (String.isSubstring pat s1)
         | _ => raise ExecError "strContains requires string operands")

  fun inferBinType (op0 : V3Expr.bin_op, t1 : V3Col.col_type, t2 : V3Col.col_type) : V3Col.col_type =
    case op0 of
      V3Expr.BAdd =>
        (case (t1, t2) of
           (V3Col.TReal, _) => V3Col.TReal
         | (_, V3Col.TReal) => V3Col.TReal
         | (V3Col.TInt64, _) => V3Col.TInt64
         | (_, V3Col.TInt64) => V3Col.TInt64
         | (V3Col.TDate, V3Col.TInt) => V3Col.TDate
         | _ => V3Col.TInt)
    | V3Expr.BSub =>
        (case (t1, t2) of
           (V3Col.TReal, _) => V3Col.TReal
         | (_, V3Col.TReal) => V3Col.TReal
         | (V3Col.TInt64, _) => V3Col.TInt64
         | (_, V3Col.TInt64) => V3Col.TInt64
         | (V3Col.TDate, V3Col.TInt) => V3Col.TDate
         | (V3Col.TDate, V3Col.TDate) => V3Col.TInt
         | _ => V3Col.TInt)
    | V3Expr.BMul =>
        (case (t1, t2) of
           (V3Col.TReal, _) => V3Col.TReal
         | (_, V3Col.TReal) => V3Col.TReal
         | (V3Col.TInt64, _) => V3Col.TInt64
         | (_, V3Col.TInt64) => V3Col.TInt64
         | _ => V3Col.TInt)
    | V3Expr.BDiv => V3Col.TReal
    | V3Expr.BMod =>
        (case (t1, t2) of
           (V3Col.TInt64, _) => V3Col.TInt64
         | (_, V3Col.TInt64) => V3Col.TInt64
         | _ => V3Col.TInt)
    | V3Expr.BStrConcat => V3Col.TStr
    | _ => V3Col.TBool

  fun evalExpr (d : df) (e : V3Expr.expr) : V3Col.column =
    let
      val n = #nrows d
      val rejectNaN = #rejectNaN d
      val outName = V3Expr.inferOutName e
      fun eval e0 =
        case e0 of
          V3Expr.Col s => findCol (d, s)
        | V3Expr.Lit l => broadcastLit (outName, n, l)
        | V3Expr.Alias (a, name) =>
            let val c = eval a
            in {name = name, data = #data c, validity = #validity c}
            end
        | V3Expr.UnOp (u, a) =>
            let val c = eval a
            in
              case u of
                V3Expr.UIsNull =>
                  {name = outName,
                   data = V3Col.BoolBits {
                     len = n,
                     bits = V3Col.packBits (n, fn i => not (V3Col.isValid (#validity c, i)))
                   },
                   validity = NONE}
              | V3Expr.UIsNotNull =>
                  {name = outName,
                   data = V3Col.BoolBits {
                     len = n,
                     bits = V3Col.packBits (n, fn i => V3Col.isValid (#validity c, i))
                   },
                   validity = NONE}
              | V3Expr.UNot =>
                  {name = outName,
                   data = V3Col.BoolBits {
                     len = n,
                     bits = V3Col.packBits (n, fn i => not (scalarBool2 (V3Col.getScalar (c, i))))
                   },
                   validity = NONE}
              | V3Expr.UNot3 =>
                  (case #data c of
                     V3Col.BoolBits {len, bits} =>
                       {name = outName,
                        data = V3Col.BoolBits {
                          len = len,
                          bits = V3Col.packBits (n, fn i => not (V3Col.getBit (bits, i)))
                        },
                        validity = #validity c}
                   | _ => raise ExecError "not3 requires boolean column")
              | V3Expr.UCast ty => V3Col.castCol ty c
              | V3Expr.UNeg =>
                  (case (#data c, #validity c) of
                     (V3Col.RealVec v, valOpt) =>
                       {name = outName,
                        data = V3Col.RealVec (RealVector.tabulate (n, fn i => ~(RealVector.sub (v, i)))),
                        validity = valOpt}
                   | (V3Col.IntVec v, valOpt) =>
                       {name = outName,
                        data = V3Col.IntVec (Vector.tabulate (n, fn i => ~(Vector.sub (v, i)))),
                        validity = valOpt}
                   | _ =>
                       let
                         val xs = List.tabulate (n, fn i =>
                           case V3Col.getScalar (c, i) of
                             V3Col.SNull => V3Col.SNull
                           | V3Col.SInt x => V3Col.SInt (~x)
                           | V3Col.SInt64 x => V3Col.SInt64 (Int64.~ x)
                           | V3Col.SReal r => V3Col.SReal (~r)
                           | _ => raise ExecError "neg requires numeric column")
                       in
                         V3Col.fromScalars (outName, V3Col.colType c, xs)
                       end)
              | V3Expr.UAbs =>
                  (case (#data c, #validity c) of
                     (V3Col.RealVec v, valOpt) =>
                       {name = outName,
                        data = V3Col.RealVec (RealVector.tabulate (n, fn i => Real.abs (RealVector.sub (v, i)))),
                        validity = valOpt}
                   | (V3Col.IntVec v, valOpt) =>
                       {name = outName,
                        data = V3Col.IntVec (Vector.tabulate (n, fn i => Int.abs (Vector.sub (v, i)))),
                        validity = valOpt}
                   | _ =>
                       let
                         val xs = List.tabulate (n, fn i =>
                           case V3Col.getScalar (c, i) of
                             V3Col.SNull => V3Col.SNull
                           | V3Col.SInt x => V3Col.SInt (Int.abs x)
                           | V3Col.SInt64 x => V3Col.SInt64 (Int64.abs x)
                           | V3Col.SReal r => V3Col.SReal (Real.abs r)
                           | _ => raise ExecError "abs requires numeric column")
                       in
                         V3Col.fromScalars (outName, V3Col.colType c, xs)
                       end)
              | V3Expr.UToLower =>
                  let
                    val xs = List.tabulate (n, fn i =>
                      case V3Col.getScalar (c, i) of
                        V3Col.SNull => V3Col.SNull
                      | V3Col.SStr s => V3Col.SStr (String.map Char.toLower s)
                      | _ => raise ExecError "toLower requires string column")
                  in
                    V3Col.fromScalars (outName, V3Col.TStr, xs)
                  end
              | V3Expr.UToUpper =>
                  let
                    val xs = List.tabulate (n, fn i =>
                      case V3Col.getScalar (c, i) of
                        V3Col.SNull => V3Col.SNull
                      | V3Col.SStr s => V3Col.SStr (String.map Char.toUpper s)
                      | _ => raise ExecError "toUpper requires string column")
                  in
                    V3Col.fromScalars (outName, V3Col.TStr, xs)
                  end
              | V3Expr.UStrLen =>
                  let
                    val xs = List.tabulate (n, fn i =>
                      case V3Col.getScalar (c, i) of
                        V3Col.SNull => V3Col.SNull
                      | V3Col.SStr s => V3Col.SInt (String.size s)
                      | _ => raise ExecError "strLen requires string column")
                  in
                    V3Col.fromScalars (outName, V3Col.TInt, xs)
                  end
              | V3Expr.UDateYear =>
                  let
                    val xs = List.tabulate (n, fn i =>
                      case V3Col.getScalar (c, i) of
                        V3Col.SNull => V3Col.SNull
                      | V3Col.SDate rd => V3Col.SInt (#year (CivilDate.toYmd (CivilDate.fromRataDie rd)))
                      | _ => raise ExecError "year requires date column")
                  in
                    V3Col.fromScalars (outName, V3Col.TInt, xs)
                  end
              | V3Expr.UDateMonth =>
                  let
                    val xs = List.tabulate (n, fn i =>
                      case V3Col.getScalar (c, i) of
                        V3Col.SNull => V3Col.SNull
                      | V3Col.SDate rd => V3Col.SInt (#month (CivilDate.toYmd (CivilDate.fromRataDie rd)))
                      | _ => raise ExecError "month requires date column")
                  in
                    V3Col.fromScalars (outName, V3Col.TInt, xs)
                  end
              | V3Expr.UDateDay =>
                  let
                    val xs = List.tabulate (n, fn i =>
                      case V3Col.getScalar (c, i) of
                        V3Col.SNull => V3Col.SNull
                      | V3Col.SDate rd => V3Col.SInt (#day (CivilDate.toYmd (CivilDate.fromRataDie rd)))
                      | _ => raise ExecError "day requires date column")
                  in
                    V3Col.fromScalars (outName, V3Col.TInt, xs)
                  end
            end
        | V3Expr.BinOp (op0, a, b) =>
            (case (a, b) of
               (* Fast path: RealVec op scalar LReal *)
               (V3Expr.Col s, V3Expr.Lit (V3Expr.LReal rk)) =>
                 let val c = findCol (d, s)
                 in
                   case (#data c, #validity c, op0) of
                     (V3Col.RealVec v, valOpt, V3Expr.BAdd) =>
                       {name = outName, data = V3Col.RealVec (RealVector.tabulate (n, fn i => RealVector.sub (v, i) + rk)), validity = valOpt}
                   | (V3Col.RealVec v, valOpt, V3Expr.BSub) =>
                       {name = outName, data = V3Col.RealVec (RealVector.tabulate (n, fn i => RealVector.sub (v, i) - rk)), validity = valOpt}
                   | (V3Col.RealVec v, valOpt, V3Expr.BMul) =>
                       {name = outName, data = V3Col.RealVec (RealVector.tabulate (n, fn i => RealVector.sub (v, i) * rk)), validity = valOpt}
                   | (V3Col.RealVec v, valOpt, V3Expr.BDiv) =>
                       if Real.== (rk, 0.0) then V3Col.allNull (outName, V3Col.TReal, n)
                       else {name = outName, data = V3Col.RealVec (RealVector.tabulate (n, fn i => RealVector.sub (v, i) / rk)), validity = valOpt}
                   | (V3Col.RealVec v, NONE, V3Expr.BGt) =>
                       {name = outName, data = V3Col.BoolBits {len = n, bits = V3Col.packBits (n, fn i => RealVector.sub (v, i) > rk)}, validity = NONE}
                   | (V3Col.RealVec v, NONE, V3Expr.BLt) =>
                       {name = outName, data = V3Col.BoolBits {len = n, bits = V3Col.packBits (n, fn i => RealVector.sub (v, i) < rk)}, validity = NONE}
                   | (V3Col.RealVec v, NONE, V3Expr.BGe) =>
                       {name = outName, data = V3Col.BoolBits {len = n, bits = V3Col.packBits (n, fn i => RealVector.sub (v, i) >= rk)}, validity = NONE}
                   | (V3Col.RealVec v, NONE, V3Expr.BLe) =>
                       {name = outName, data = V3Col.BoolBits {len = n, bits = V3Col.packBits (n, fn i => RealVector.sub (v, i) <= rk)}, validity = NONE}
                   | _ => evalBinCols (op0, c, broadcastLit ("", n, V3Expr.LReal rk))
                 end
             | _ => evalBinCols (op0, eval a, eval b))
        | V3Expr.FillNull (a, dflt) =>
            let
              val ca = eval a
              val cd = eval dflt
              val ty =
                if V3Col.nullCount ca = n then V3Col.colType cd
                else V3Col.colType ca
              val xs = List.tabulate (n, fn i =>
                case V3Col.getScalar (ca, i) of
                  V3Col.SNull => V3Col.getScalar (cd, i)
                | v => v)
            in
              V3Col.fromScalars (outName, ty, xs)
            end
        | V3Expr.Coalesce es =>
            let
              val cols = List.map eval es
              fun firstValid i [] = V3Col.SNull
                | firstValid i (c :: cs) =
                    case V3Col.getScalar (c, i) of
                      V3Col.SNull => firstValid i cs
                    | v => v
              val xs = List.tabulate (n, fn i => firstValid i cols)
              val ty =
                case List.find (fn c => V3Col.nullCount c < n) cols of
                  SOME c => V3Col.colType c
                | NONE => (case cols of c :: _ => V3Col.colType c | [] => V3Col.TStr)
            in
              V3Col.fromScalars (outName, ty, xs)
            end
        | V3Expr.IfElse (cond, tExpr, fExpr) =>
            let
              val cc = eval cond
              val ct = eval tExpr
              val cf = eval fExpr
              val ty =
                if V3Col.nullCount ct < n then V3Col.colType ct
                else V3Col.colType cf
              val xs = List.tabulate (n, fn i =>
                if scalarBool2 (V3Col.getScalar (cc, i)) then V3Col.getScalar (ct, i)
                else V3Col.getScalar (cf, i))
            in
              V3Col.fromScalars (outName, ty, xs)
            end
        | V3Expr.IsIn (a, lits) =>
            let
              val ca = eval a
              val litScalars = List.map scalarOfLit lits
              val bits = V3Col.packBits (n, fn i =>
                let val s = V3Col.getScalar (ca, i)
                in List.exists (fn ls => scalarEq rejectNaN (s, ls)) litScalars
                end)
            in
              {name = outName, data = V3Col.BoolBits {len = n, bits = bits}, validity = NONE}
            end
        | V3Expr.Between (a, lo, hi) =>
            eval (V3Expr.BinOp (V3Expr.BAnd,
              V3Expr.BinOp (V3Expr.BGe, a, lo),
              V3Expr.BinOp (V3Expr.BLe, a, hi)))
        | V3Expr.Udf {retTy, fnVal, args, ...} =>
            let
              val argCols = List.map eval args
              val xs = List.tabulate (n, fn i =>
                fnVal (List.map (fn c => V3Col.getScalar (c, i)) argCols))
            in
              V3Col.fromScalars (outName, retTy, xs)
            end
      and evalBinCols (op0 : V3Expr.bin_op, ca : V3Col.column, cb : V3Col.column) : V3Col.column =
        case (#data ca, #validity ca, #data cb, #validity cb, op0) of
          (V3Col.RealVec va, NONE, V3Col.RealVec vb, NONE, V3Expr.BAdd) =>
            {name = outName, data = V3Col.RealVec (RealVector.tabulate (n, fn i => RealVector.sub (va, i) + RealVector.sub (vb, i))), validity = NONE}
        | (V3Col.RealVec va, NONE, V3Col.RealVec vb, NONE, V3Expr.BSub) =>
            {name = outName, data = V3Col.RealVec (RealVector.tabulate (n, fn i => RealVector.sub (va, i) - RealVector.sub (vb, i))), validity = NONE}
        | (V3Col.RealVec va, NONE, V3Col.RealVec vb, NONE, V3Expr.BMul) =>
            {name = outName, data = V3Col.RealVec (RealVector.tabulate (n, fn i => RealVector.sub (va, i) * RealVector.sub (vb, i))), validity = NONE}
        | (V3Col.IntVec va, NONE, V3Col.IntVec vb, NONE, V3Expr.BAdd) =>
            {name = outName, data = V3Col.IntVec (Vector.tabulate (n, fn i => Vector.sub (va, i) + Vector.sub (vb, i))), validity = NONE}
        | (V3Col.IntVec va, NONE, V3Col.IntVec vb, NONE, V3Expr.BSub) =>
            {name = outName, data = V3Col.IntVec (Vector.tabulate (n, fn i => Vector.sub (va, i) - Vector.sub (vb, i))), validity = NONE}
        | (V3Col.IntVec va, NONE, V3Col.IntVec vb, NONE, V3Expr.BMul) =>
            {name = outName, data = V3Col.IntVec (Vector.tabulate (n, fn i => Vector.sub (va, i) * Vector.sub (vb, i))), validity = NONE}
        | (V3Col.IntVec va, NONE, V3Col.IntVec vb, NONE, V3Expr.BGt) =>
            {name = outName, data = V3Col.BoolBits {len = n, bits = V3Col.packBits (n, fn i => Vector.sub (va, i) > Vector.sub (vb, i))}, validity = NONE}
        | (V3Col.IntVec va, NONE, V3Col.IntVec vb, NONE, V3Expr.BLt) =>
            {name = outName, data = V3Col.BoolBits {len = n, bits = V3Col.packBits (n, fn i => Vector.sub (va, i) < Vector.sub (vb, i))}, validity = NONE}
        | _ =>
            let
              val outTy = inferBinType (op0, V3Col.colType ca, V3Col.colType cb)
              val xs = List.tabulate (n, fn i =>
                evalBinScalar rejectNaN (op0, V3Col.getScalar (ca, i), V3Col.getScalar (cb, i)))
            in
              V3Col.fromScalars (outName, outTy, xs)
            end
    in
      eval e
    end

  (* ---- Key Hashing & Row Comparison Helpers ---- *)

  fun rowKeyHasNull (keyCols : V3Col.column list, rowIdx : int) : bool =
    List.exists (fn c => not (V3Col.isValid (#validity c, rowIdx))) keyCols

  fun hashRowKey (rejectNaN : bool) (keyCols : V3Col.column list, rowIdx : int) : word =
    List.foldl (fn (c, acc) => V3Col.mixWord (acc, V3Col.hashAt rejectNaN (c, rowIdx)))
      0wx9e3779b9 keyCols

  fun compareRowKey (rejectNaN : bool, nullsLast : bool)
                    (colsA : V3Col.column list, idxA : int,
                     colsB : V3Col.column list, idxB : int) : order =
    let
      fun go ([], []) = EQUAL
        | go (c1 :: cs1, c2 :: cs2) =
            (case V3Col.compareAt rejectNaN nullsLast (c1, idxA, c2, idxB) of
               EQUAL => go (cs1, cs2)
             | ord => ord)
        | go _ = raise ExecError "key arity mismatch"
    in
      go (colsA, colsB)
    end

  (* Build bucketed hash index mapping key hash -> list of row indices in first-seen order. *)
  fun buildRowHashIndex (rejectNaN : bool, skipNullKeys : bool)
                        (keyCols : V3Col.column list, nrows : int)
                        : int list IntTable.table =
    let
      val nbuckets = Int.max (16, nrows)
      val tbl : int list IntTable.table = IntTable.create nbuckets
      fun insertIdx i =
        if skipNullKeys andalso rowKeyHasNull (keyCols, i) then ()
        else
          let
            val h = Word.toIntX (hashRowKey rejectNaN (keyCols, i))
            val cur = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
          in
            IntTable.insert (tbl, h, i :: cur)
          end
      fun go i =
        if i >= nrows then ()
        else (insertIdx i; go (i + 1))
    in
      go 0;
      (* Reverse bucket lists to preserve ascending row order! *)
      tbl
    end

  fun lookupMatchingRows (rejectNaN : bool)
                         (tbl : int list IntTable.table,
                          buildCols : V3Col.column list,
                          probeCols : V3Col.column list,
                          probeIdx : int) : int list =
    let
      val h = Word.toIntX (hashRowKey rejectNaN (probeCols, probeIdx))
    in
      case IntTable.find (tbl, h) of
        NONE => []
      | SOME cands =>
          (* cands was built in reverse order, so rev gives ascending build order *)
          List.rev (List.filter (fn bi =>
            compareRowKey (rejectNaN, false) (buildCols, bi, probeCols, probeIdx) = EQUAL) cands)
    end

  (* ---- Aggregates ---- *)

  fun computeGroupAgg (df0 : df) ({outName, aggOp} : V3Expr.agg_spec) (groups : int list list)
                      : V3Col.column =
    let
      val rejectNaN = #rejectNaN df0
      fun evalOpt e = evalExpr df0 e
      fun realValsOf (col : V3Col.column, idxs : int list) : real list =
        List.mapPartial (fn i => V3Col.toReal (col, i)) idxs
      fun nonNullScalars (col : V3Col.column, idxs : int list) : V3Col.scalar list =
        List.mapPartial (fn i =>
          case V3Col.getScalar (col, i) of
            V3Col.SNull => NONE
          | s => SOME s) idxs
    in
      case aggOp of
        V3Expr.AggCountAll =>
          V3Col.fromIntVec (outName, Vector.fromList (List.map List.length groups))
      | V3Expr.AggCountNonNull e =>
          let val c = evalOpt e
          in
            V3Col.fromIntVec (outName, Vector.fromList (List.map (fn idxs =>
              List.foldl (fn (i, acc) =>
                if V3Col.isValid (#validity c, i) then acc + 1 else acc) 0 idxs) groups))
          end
      | V3Expr.AggCountNull e =>
          let val c = evalOpt e
          in
            V3Col.fromIntVec (outName, Vector.fromList (List.map (fn idxs =>
              List.foldl (fn (i, acc) =>
                if V3Col.isValid (#validity c, i) then acc else acc + 1) 0 idxs) groups))
          end
      | V3Expr.AggSum e =>
          let
            val c = evalOpt e
            val ty = V3Col.colType c
          in
            case ty of
              V3Col.TInt =>
                V3Col.fromIntOpts (outName, List.map (fn idxs =>
                  let
                    fun go ([], hasAny, acc) = if hasAny then SOME acc else NONE
                      | go (i :: rest, hasAny, acc) =
                          case V3Col.getScalar (c, i) of
                            V3Col.SNull => go (rest, hasAny, acc)
                          | V3Col.SInt x => go (rest, true, acc + x)
                          | _ => go (rest, hasAny, acc)
                  in
                    go (idxs, false, 0)
                  end) groups)
            | V3Col.TInt64 =>
                V3Col.fromInt64Opts (outName, List.map (fn idxs =>
                  let
                    fun go ([], hasAny, acc) = if hasAny then SOME acc else NONE
                      | go (i :: rest, hasAny, acc) =
                          case V3Col.getScalar (c, i) of
                            V3Col.SNull => go (rest, hasAny, acc)
                          | V3Col.SInt64 x => go (rest, true, Int64.+ (acc, x))
                          | _ => go (rest, hasAny, acc)
                  in
                    go (idxs, false, 0 : Int64.int)
                  end) groups)
            | _ =>
                V3Col.fromRealOpts (outName, List.map (fn idxs =>
                  case realValsOf (c, idxs) of
                    [] => NONE
                  | rs => SOME (List.foldl Real.+ 0.0 rs)) groups)
          end
      | V3Expr.AggMean e =>
          let val c = evalOpt e
          in
            V3Col.fromRealOpts (outName, List.map (fn idxs =>
              case realValsOf (c, idxs) of
                [] => NONE
              | rs => SOME (List.foldl Real.+ 0.0 rs / Real.fromInt (List.length rs))) groups)
          end
      | V3Expr.AggVar e =>
          let val c = evalOpt e
          in
            V3Col.fromRealOpts (outName, List.map (fn idxs =>
              let val rs = realValsOf (c, idxs)
                  val m = List.length rs
              in
                if m < 2 then NONE
                else
                  let
                    val mu = List.foldl Real.+ 0.0 rs / Real.fromInt m
                    val ss = List.foldl (fn (x, acc) =>
                      let val d = x - mu in acc + d * d end) 0.0 rs
                  in
                    SOME (ss / Real.fromInt (m - 1))
                  end
              end) groups)
          end
      | V3Expr.AggStd e =>
          let val c = evalOpt e
          in
            V3Col.fromRealOpts (outName, List.map (fn idxs =>
              let val rs = realValsOf (c, idxs)
                  val m = List.length rs
              in
                if m < 2 then NONE
                else
                  let
                    val mu = List.foldl Real.+ 0.0 rs / Real.fromInt m
                    val ss = List.foldl (fn (x, acc) =>
                      let val d = x - mu in acc + d * d end) 0.0 rs
                  in
                    SOME (Math.sqrt (ss / Real.fromInt (m - 1)))
                  end
              end) groups)
          end
      | V3Expr.AggMedian e =>
          let val c = evalOpt e
          in
            V3Col.fromRealOpts (outName, List.map (fn idxs =>
              case realValsOf (c, idxs) of
                [] => NONE
              | rs =>
                  let val vec = Vector.fromList rs
                  in SOME (Stats.quantile Stats.R7 (vec, 0.5))
                     handle Stats.StatsError _ =>
                       let val sorted = ListSort.sort (#compare OrdHash.realTotal) rs
                           val k = List.length sorted
                       in SOME (List.nth (sorted, k div 2))
                       end
                  end) groups)
          end
      | V3Expr.AggQuantile (e, q) =>
          let val c = evalOpt e
          in
            V3Col.fromRealOpts (outName, List.map (fn idxs =>
              case realValsOf (c, idxs) of
                [] => NONE
              | rs =>
                  let val vec = Vector.fromList rs
                  in SOME (Stats.quantile Stats.R7 (vec, q))
                     handle Stats.StatsError _ =>
                       let val sorted = ListSort.sort (#compare OrdHash.realTotal) rs
                           val k = List.length sorted
                           val idx = Int.min (k - 1, Int.max (0, Real.floor (q * Real.fromInt (k - 1))))
                       in SOME (List.nth (sorted, idx))
                       end
                  end) groups)
          end
      | V3Expr.AggMin e =>
          let
            val c = evalOpt e
            val ty = V3Col.colType c
            val xs = List.map (fn idxs =>
              let
                fun pick ([], best) = best
                  | pick (i :: rest, best) =
                      if not (V3Col.isValid (#validity c, i)) then pick (rest, best)
                      else
                        case best of
                          NONE => pick (rest, SOME i)
                        | SOME bi =>
                            if V3Col.compareAt rejectNaN true (c, i, c, bi) = LESS then
                              pick (rest, SOME i)
                            else pick (rest, best)
              in
                case pick (idxs, NONE) of
                  NONE => V3Col.SNull
                | SOME bi => V3Col.getScalar (c, bi)
              end) groups
          in
            V3Col.fromScalars (outName, ty, xs)
          end
      | V3Expr.AggMax e =>
          let
            val c = evalOpt e
            val ty = V3Col.colType c
            val xs = List.map (fn idxs =>
              let
                fun pick ([], best) = best
                  | pick (i :: rest, best) =
                      if not (V3Col.isValid (#validity c, i)) then pick (rest, best)
                      else
                        case best of
                          NONE => pick (rest, SOME i)
                        | SOME bi =>
                            if V3Col.compareAt rejectNaN false (c, i, c, bi) = GREATER then
                              pick (rest, SOME i)
                            else pick (rest, best)
              in
                case pick (idxs, NONE) of
                  NONE => V3Col.SNull
                | SOME bi => V3Col.getScalar (c, bi)
              end) groups
          in
            V3Col.fromScalars (outName, ty, xs)
          end
      | V3Expr.AggFirst e =>
          let
            val c = evalOpt e
            val ty = V3Col.colType c
            val xs = List.map (fn idxs =>
              case idxs of
                [] => V3Col.SNull
              | i :: _ => V3Col.getScalar (c, i)) groups
          in
            V3Col.fromScalars (outName, ty, xs)
          end
      | V3Expr.AggLast e =>
          let
            val c = evalOpt e
            val ty = V3Col.colType c
            val xs = List.map (fn idxs =>
              case List.rev idxs of
                [] => V3Col.SNull
              | i :: _ => V3Col.getScalar (c, i)) groups
          in
            V3Col.fromScalars (outName, ty, xs)
          end
      | V3Expr.AggCollect e =>
          let
            val c = evalOpt e
            val elemTy = V3Col.colType c
            val listDatas = List.map (fn idxs =>
              let
                val nonNull = List.filter (fn i => V3Col.isValid (#validity c, i)) idxs
                val subCol = V3Col.take (c, Vector.fromList nonNull)
              in
                if List.null nonNull then #data (V3Col.emptyOf ("", elemTy))
                else #data subCol
              end) groups
          in
            V3Col.fromListOpts (outName, List.map SOME listDatas)
          end
      | V3Expr.AggNUnique e =>
          let
            val c = evalOpt e
            val counts = List.map (fn idxs =>
              let
                val validIdxs = List.filter (fn i => V3Col.isValid (#validity c, i)) idxs
                val tbl : int list IntTable.table = IntTable.create (Int.max (8, List.length validIdxs))
                val cnt = ref 0
                val () = List.app (fn i =>
                  let
                    val h = Word.toIntX (V3Col.hashAt rejectNaN (c, i))
                    val cur = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                    val dup = List.exists (fn j => V3Col.compareAt rejectNaN false (c, i, c, j) = EQUAL) cur
                  in
                    if dup then ()
                    else (cnt := !cnt + 1; IntTable.insert (tbl, h, i :: cur))
                  end) validIdxs
              in
                !cnt
              end) groups
          in
            V3Col.fromIntVec (outName, Vector.fromList counts)
          end
    end

  (* ---- SQLite Result Decoding ---- *)

  fun decodeSqliteTable (tbl : SqliteBridge.sql_table,
                         schemaHints : (string * V3Col.col_type option) list,
                         rejectNaN : bool) : df =
    let
      val ncols = List.length (#columns tbl)
      val nrows = List.length (#rows tbl)
      val rowArr = Array.fromList (List.map Array.fromList (#rows tbl))
      fun inferHint ci (colName, inferredStr) =
        case List.find (fn (n, _) => n = colName) schemaHints of
          SOME (_, SOME ty) => ty
        | _ =>
            if inferredStr = "int" then V3Col.TInt
            else if inferredStr = "real" then V3Col.TReal
            else
              let
                fun scan r =
                  if r >= nrows then V3Col.TStr
                  else
                    case Array.sub (Array.sub (rowArr, r), ci) of
                      SqliteValue.Null => scan (r + 1)
                    | SqliteValue.Int _ => V3Col.TInt
                    | SqliteValue.Real _ => V3Col.TReal
                    | SqliteValue.Text _ => V3Col.TStr
                    | SqliteValue.Blob _ => V3Col.TStr
              in
                scan 0
              end
      fun buildCol (ci, (colName, inferredStr)) =
        let
          val ty = inferHint ci (colName, inferredStr)
          fun cellAt r = Array.sub (Array.sub (rowArr, r), ci)
          fun scalarAt r =
            case cellAt r of
              SqliteValue.Null => V3Col.SNull
            | SqliteValue.Int n =>
                (case ty of
                   V3Col.TInt => V3Col.SInt (Int64.toInt n)
                 | V3Col.TInt64 => V3Col.SInt64 n
                 | V3Col.TBool => V3Col.SBool (n <> (0 : Int64.int))
                 | V3Col.TDate => V3Col.SDate (Int64.toInt n)
                 | V3Col.TReal => V3Col.SReal (Real.fromLargeInt (Int64.toLarge n))
                 | _ => V3Col.SStr (Int64.toString n))
            | SqliteValue.Real x =>
                (case ty of
                   V3Col.TReal => V3Col.SReal x
                 | V3Col.TInt => V3Col.SInt (Real.trunc x)
                 | _ => V3Col.SReal x)
            | SqliteValue.Text s =>
                (case ty of
                   V3Col.TDate =>
                     V3Col.SDate (CivilDate.toRataDie (CalendarFormat.fromIsoDate s))
                 | _ => V3Col.SStr s)
            | SqliteValue.Blob b => V3Col.SStr (Byte.bytesToString b)
          val actualTy =
            let
              fun hasReal r =
                if r >= nrows then false
                else case cellAt r of SqliteValue.Real _ => true | _ => hasReal (r + 1)
            in
              if ty = V3Col.TInt andalso hasReal 0 then V3Col.TReal else ty
            end
        in
          if nrows = 0 then V3Col.emptyOf (colName, actualTy)
          else V3Col.fromScalars (colName, actualTy, List.tabulate (nrows, scalarAt))
        end
      val cols =
        List.tabulate (ncols, fn ci => buildCol (ci, List.nth (#columns tbl, ci)))
    in
      {nrows = nrows, cols = cols, rejectNaN = rejectNaN}
    end

  (* ---- Plan Execution ---- *)

  fun exec (p : V3Plan.plan) : df =
    case p of
      V3Plan.Scan (src, keepOpt) =>
        let
          val keptCols =
            case keepOpt of
              NONE => #columns src
            | SOME ks =>
                List.filter (fn c => List.exists (fn k => k = #name c) ks) (#columns src)
          val () =
            case #onReadCol src of
              NONE => ()
            | SOME cb => List.app (fn c => cb (#name c)) keptCols
        in
          {nrows = #nrows src, cols = keptCols, rejectNaN = #rejectNaN src}
        end
    | V3Plan.SqliteScan sq =>
        let
          val (sql, outSchema) = V3Plan.buildSqliteSql sq
          val sqlTbl =
            case #tracker sq of
              SOME tr => SqliteBridge.queryTableCounted tr (#db sq, sql, [])
            | NONE => SqliteBridge.queryTable (#db sq, sql, [])
          val dfOut = decodeSqliteTable (sqlTbl, outSchema, #rejectNaN sq)
          val expectedNames = List.map #1 outSchema
        in
          if List.null expectedNames then
            {nrows = #nrows dfOut, cols = [], rejectNaN = #rejectNaN dfOut}
          else
            dfOut
        end
    | V3Plan.Filter (inp, pred) =>
        let
          val df0 = exec inp
          val n = #nrows df0
          val maskCol = evalExpr df0 pred
          val arr : int DynArray.t = DynArray.new (Int.max (8, n div 4), 0)
          fun go i =
            if i >= n then ()
            else
              (case V3Col.getScalar (maskCol, i) of
                 V3Col.SBool true => DynArray.push (arr, i)
               | _ => ();
               go (i + 1))
          val () = go 0
          val idxs = DynArray.toVector arr
        in
          takeDf (df0, idxs)
        end
    | V3Plan.Project (inp, projs) =>
        let
          val df0 = exec inp
          val cols' = List.map (fn (outName, e) =>
            let val c = evalExpr df0 e
            in {name = outName, data = #data c, validity = #validity c}
            end) projs
        in
          makeDf (#nrows df0, cols', #rejectNaN df0)
        end
    | V3Plan.WithCols (inp, defs) =>
        let
          val df0 = exec inp
          fun applyOne ((outName, e), curDf) =
            let
              val c0 = evalExpr curDf e
              val c = {name = outName, data = #data c0, validity = #validity c0}
              fun replace [] = [c]
                | replace (x :: xs) =
                    if #name x = outName then c :: xs
                    else x :: replace xs
            in
              {nrows = #nrows curDf, cols = replace (#cols curDf), rejectNaN = #rejectNaN curDf}
            end
        in
          List.foldl applyOne df0 defs
        end
    | V3Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        execJoin (exec left, exec right, leftOn, rightOn, how, suffix, strategy)
    | V3Plan.GroupBy {input, keys, aggs, maintainOrder = _} =>
        execGroupBy (exec input, keys, aggs)
    | V3Plan.Sort {input, keys, nullsLast} =>
        execSort (exec input, keys, nullsLast)
    | V3Plan.Window {input, partitionBy, orderBy, specs} =>
        execWindow (exec input, partitionBy, orderBy, specs)
    | V3Plan.Limit {input, offset, len} =>
        let
          val df0 = exec input
          val n = #nrows df0
          val off = Int.max (0, Int.min (n, offset))
          val actual = Int.max (0, Int.min (len, n - off))
        in
          {
            nrows = actual,
            cols = List.map (fn c => V3Col.slice (c, off, actual)) (#cols df0),
            rejectNaN = #rejectNaN df0
          }
        end
    | V3Plan.Union {left, right, all} =>
        let
          val dl = exec left
          val dr = exec right
          val _ = if List.length (#cols dl) <> List.length (#cols dr) then
                    raise ExecError "union column count mismatch"
                  else ()
          val cols' = ListPair.map (fn (cl, cr) => V3Col.concat [cl, cr]) (#cols dl, #cols dr)
          val combined = {
            nrows = #nrows dl + #nrows dr,
            cols = cols',
            rejectNaN = #rejectNaN dl orelse #rejectNaN dr
          }
        in
          if all then combined else execDistinct (combined, NONE, true)
        end
    | V3Plan.Distinct {input, subset, keepFirst} =>
        execDistinct (exec input, subset, keepFirst)
    | V3Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        execAsofJoin (exec left, exec right, by, leftOn, rightOn, direction, tolerance, suffix)
    | V3Plan.Explode {input, col} =>
        execExplode (exec input, col)
    | V3Plan.Pivot {input, index, columns, values, agg} =>
        execPivot (exec input, index, columns, values, agg)
    | V3Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        execMelt (exec input, idVars, valueVars, varName, valueName)

  and execJoin (dl : df, dr : df, leftOn : string list, rightOn : string list,
                how : V3Plan.join_how, suffix : string, strategy : V3Plan.join_strategy) : df =
    let
      val rejectNaN = #rejectNaN dl orelse #rejectNaN dr
      val nl = #nrows dl
      val nr = #nrows dr
      val lKeyCols = List.map (fn k => findCol (dl, k)) leftOn
      val rKeyCols = List.map (fn k => findCol (dr, k)) rightOn
      val leftNames = colNames dl
      val rightMeta =
        case how of
          V3Plan.Semi => []
        | V3Plan.Anti => []
        | _ =>
            List.mapPartial (fn rc =>
              let val rn = #name rc
              in
                if (how = V3Plan.Inner orelse how = V3Plan.Left orelse how = V3Plan.Right)
                   andalso List.exists (fn k => k = rn) rightOn
                   andalso List.exists (fn ln => ln = rn) leftNames then
                  NONE
                else
                  let val outN = if List.exists (fn ln => ln = rn) leftNames then rn ^ suffix else rn
                  in SOME (rc, outN)
                  end
              end) (#cols dr)
      fun emitPairs (pairs : (int * int) list) : df =
        let
          val m = List.length pairs
          val lIdxs = Vector.fromList (List.map #1 pairs)
          val rIdxs = Vector.fromList (List.map #2 pairs)
          val lOut = List.map (fn c => V3Col.takeOpt (c, lIdxs)) (#cols dl)
          val rOut =
            case how of
              V3Plan.Right =>
                (* Coalesce shared key columns from right when left is unmatched (-1). *)
                List.map (fn (rc, outN) =>
                  let val c = V3Col.takeOpt (rc, rIdxs)
                  in {name = outN, data = #data c, validity = #validity c}
                  end) rightMeta
            | _ =>
                List.map (fn (rc, outN) =>
                  let val c = V3Col.takeOpt (rc, rIdxs)
                  in {name = outN, data = #data c, validity = #validity c}
                  end) rightMeta
          val lOutFixed =
            if how = V3Plan.Right then
              List.map (fn lc =>
                let
                  val ln = #name lc
                  fun findRightKey ([], []) = NONE
                    | findRightKey (lk :: lks, rk :: rks) =
                        if lk = ln then SOME (findCol (dr, rk)) else findRightKey (lks, rks)
                    | findRightKey _ = NONE
                in
                  case findRightKey (leftOn, rightOn) of
                    NONE => lc
                  | SOME rkCol =>
                      let
                        val xs = List.tabulate (m, fn k =>
                          let val li = Vector.sub (lIdxs, k)
                              val ri = Vector.sub (rIdxs, k)
                          in if li >= 0 then V3Col.getScalar (lc, k)
                             else V3Col.getScalar (rkCol, ri)
                          end)
                      in
                        V3Col.fromScalars (ln, V3Col.colType lc, xs)
                      end
                end) lOut
            else lOut
        in
          {nrows = m, cols = lOutFixed @ rOut, rejectNaN = rejectNaN}
        end
    in
      case how of
        V3Plan.Cross =>
          let
            val pairs = List.concat (List.tabulate (nl, fn li =>
              List.tabulate (nr, fn ri => (li, ri))))
          in
            emitPairs pairs
          end
      | V3Plan.Semi =>
          let
            val rTbl = buildRowHashIndex (rejectNaN, true) (rKeyCols, nr)
            val arr = DynArray.new (Int.max (8, nl div 4), 0)
            fun go li =
              if li >= nl then ()
              else
                (if not (rowKeyHasNull (lKeyCols, li)) andalso
                    not (List.null (lookupMatchingRows rejectNaN (rTbl, rKeyCols, lKeyCols, li))) then
                   DynArray.push (arr, li)
                 else ();
                 go (li + 1))
          in
            go 0;
            takeDf (dl, DynArray.toVector arr)
          end
      | V3Plan.Anti =>
          let
            val rTbl = buildRowHashIndex (rejectNaN, true) (rKeyCols, nr)
            val arr = DynArray.new (Int.max (8, nl div 4), 0)
            fun go li =
              if li >= nl then ()
              else
                (if rowKeyHasNull (lKeyCols, li) orelse
                    List.null (lookupMatchingRows rejectNaN (rTbl, rKeyCols, lKeyCols, li)) then
                   DynArray.push (arr, li)
                 else ();
                 go (li + 1))
          in
            go 0;
            takeDf (dl, DynArray.toVector arr)
          end
      | V3Plan.Inner =>
          (case strategy of
             V3Plan.SortMergeJoin =>
               let
                 val pairs : (int * int) DynArray.t = DynArray.new (Int.max (8, nl), (0, 0))
                 fun advL (li, ri) =
                   if li >= nl orelse ri >= nr then ()
                   else if rowKeyHasNull (lKeyCols, li) then advL (li + 1, ri)
                   else if rowKeyHasNull (rKeyCols, ri) then advL (li, ri + 1)
                   else
                     case compareRowKey (rejectNaN, false) (lKeyCols, li, rKeyCols, ri) of
                       LESS => advL (li + 1, ri)
                     | GREATER => advL (li, ri + 1)
                     | EQUAL =>
                         let
                           fun spanL k =
                             if k < nl andalso not (rowKeyHasNull (lKeyCols, k)) andalso
                                compareRowKey (rejectNaN, false) (lKeyCols, li, lKeyCols, k) = EQUAL then
                               spanL (k + 1)
                             else k
                           fun spanR k =
                             if k < nr andalso not (rowKeyHasNull (rKeyCols, k)) andalso
                                compareRowKey (rejectNaN, false) (rKeyCols, ri, rKeyCols, k) = EQUAL then
                               spanR (k + 1)
                             else k
                           val liEnd = spanL (li + 1)
                           val riEnd = spanR (ri + 1)
                           fun emitL i =
                             if i >= liEnd then ()
                             else
                               let fun emitR j =
                                     if j >= riEnd then ()
                                     else (DynArray.push (pairs, (i, j)); emitR (j + 1))
                               in emitR ri; emitL (i + 1)
                               end
                         in
                           emitL li;
                           advL (liEnd, riEnd)
                         end
               in
                 advL (0, 0);
                 emitPairs (DynArray.toList pairs)
               end
           | V3Plan.HashJoinBuildLeft =>
               let
                 val lTbl = buildRowHashIndex (rejectNaN, true) (lKeyCols, nl)
                 val pairs : (int * int) DynArray.t = DynArray.new (Int.max (8, nl), (0, 0))
                 fun probeR ri =
                   if ri >= nr then ()
                   else
                     (if not (rowKeyHasNull (rKeyCols, ri)) then
                        List.app (fn li => DynArray.push (pairs, (li, ri)))
                          (lookupMatchingRows rejectNaN (lTbl, lKeyCols, rKeyCols, ri))
                      else ();
                      probeR (ri + 1))
                 val () = probeR 0
                 val arr = Array.tabulate (DynArray.length pairs, fn i => DynArray.sub (pairs, i))
                 val () = ArraySort.sort (fn ((l1, r1), (l2, r2)) =>
                   case Int.compare (l1, l2) of
                     EQUAL => Int.compare (r1, r2)
                   | ord => ord) arr
               in
                 emitPairs (Array.foldr (op ::) [] arr)
               end
           | _ =>
               let
                 val rTbl = buildRowHashIndex (rejectNaN, true) (rKeyCols, nr)
                 val pairs : (int * int) DynArray.t = DynArray.new (Int.max (8, nl), (0, 0))
                 fun probeL li =
                   if li >= nl then ()
                   else
                     (if not (rowKeyHasNull (lKeyCols, li)) then
                        List.app (fn ri => DynArray.push (pairs, (li, ri)))
                          (lookupMatchingRows rejectNaN (rTbl, rKeyCols, lKeyCols, li))
                      else ();
                      probeL (li + 1))
               in
                 probeL 0;
                 emitPairs (DynArray.toList pairs)
               end)
      | V3Plan.Left =>
          let
            val rTbl = buildRowHashIndex (rejectNaN, true) (rKeyCols, nr)
            val pairs : (int * int) DynArray.t = DynArray.new (Int.max (8, nl), (0, 0))
            fun probeL li =
              if li >= nl then ()
              else
                let
                  val matches =
                    if rowKeyHasNull (lKeyCols, li) then []
                    else lookupMatchingRows rejectNaN (rTbl, rKeyCols, lKeyCols, li)
                in
                  case matches of
                    [] => DynArray.push (pairs, (li, ~1))
                  | ms => List.app (fn ri => DynArray.push (pairs, (li, ri))) ms;
                  probeL (li + 1)
                end
          in
            probeL 0;
            emitPairs (DynArray.toList pairs)
          end
      | V3Plan.Right =>
          let
            val lTbl = buildRowHashIndex (rejectNaN, true) (lKeyCols, nl)
            val pairs : (int * int) DynArray.t = DynArray.new (Int.max (8, nr), (0, 0))
            fun probeR ri =
              if ri >= nr then ()
              else
                let
                  val matches =
                    if rowKeyHasNull (rKeyCols, ri) then []
                    else lookupMatchingRows rejectNaN (lTbl, lKeyCols, rKeyCols, ri)
                in
                  case matches of
                    [] => DynArray.push (pairs, (~1, ri))
                  | ms => List.app (fn li => DynArray.push (pairs, (li, ri))) ms;
                  probeR (ri + 1)
                end
          in
            probeR 0;
            emitPairs (DynArray.toList pairs)
          end
      | V3Plan.Full =>
          let
            val rTbl = buildRowHashIndex (rejectNaN, true) (rKeyCols, nr)
            val rMatched = Array.array (nr, false)
            val pairs : (int * int) DynArray.t = DynArray.new (Int.max (8, nl + nr), (0, 0))
            fun probeL li =
              if li >= nl then ()
              else
                let
                  val matches =
                    if rowKeyHasNull (lKeyCols, li) then []
                    else lookupMatchingRows rejectNaN (rTbl, rKeyCols, lKeyCols, li)
                in
                  case matches of
                    [] => DynArray.push (pairs, (li, ~1))
                  | ms => List.app (fn ri =>
                      (Array.update (rMatched, ri, true);
                       DynArray.push (pairs, (li, ri)))) ms;
                  probeL (li + 1)
                end
            fun appendUnmatchedR ri =
              if ri >= nr then ()
              else (if not (Array.sub (rMatched, ri)) then DynArray.push (pairs, (~1, ri)) else ();
                    appendUnmatchedR (ri + 1))
          in
            probeL 0;
            appendUnmatchedR 0;
            emitPairs (DynArray.toList pairs)
          end
    end

  and execGroupBy (df0 : df, keys : string list, aggs : V3Expr.agg_spec list) : df =
    let
      val n = #nrows df0
      val rejectNaN = #rejectNaN df0
      val keyCols = List.map (fn k => findCol (df0, k)) keys
    in
      if List.null keys then
        let
          val groups = [List.tabulate (n, fn i => i)]
          val aggCols = List.map (fn a => computeGroupAgg df0 a groups) aggs
        in
          makeDf (1, aggCols, rejectNaN)
        end
      else if n = 0 then
        let
          val emptyKeys = List.map (fn c => V3Col.emptyOf (#name c, V3Col.colType c)) keyCols
          val aggCols = List.map (fn a => computeGroupAgg df0 a []) aggs
        in
          makeDf (0, emptyKeys @ aggCols, rejectNaN)
        end
      else
        let
          val tbl : int list IntTable.table = IntTable.create (Int.max (16, n div 2))
          val emptyMem = DynArray.new (1, 0)
          val groupMembers : int DynArray.t DynArray.t = DynArray.new (16, emptyMem)
          val groupRep : int DynArray.t = DynArray.new (16, 0)
          fun addRow i =
            let
              val h = Word.toIntX (hashRowKey rejectNaN (keyCols, i))
              val cands = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
              fun findG [] = NONE
                | findG (gid :: rest) =
                    let val rep = DynArray.sub (groupRep, gid)
                    in if compareRowKey (rejectNaN, false) (keyCols, rep, keyCols, i) = EQUAL then SOME gid
                       else findG rest
                    end
            in
              case findG cands of
                SOME gid => DynArray.push (DynArray.sub (groupMembers, gid), i)
              | NONE =>
                  let
                    val gid = DynArray.length groupRep
                    val mem = DynArray.new (4, 0)
                  in
                    DynArray.push (mem, i);
                    DynArray.push (groupMembers, mem);
                    DynArray.push (groupRep, i);
                    IntTable.insert (tbl, h, gid :: cands)
                  end
            end
          fun go i = if i >= n then () else (addRow i; go (i + 1))
          val () = go 0
          val ng = DynArray.length groupRep
          val repVec = DynArray.toVector groupRep
          val outKeyCols = List.map (fn c => V3Col.take (c, repVec)) keyCols
          val groups = List.tabulate (ng, fn gid =>
            let val mem = DynArray.sub (groupMembers, gid)
            in List.tabulate (DynArray.length mem, fn j => DynArray.sub (mem, j))
            end)
          val outAggCols = List.map (fn a => computeGroupAgg df0 a groups) aggs
        in
          makeDf (ng, outKeyCols @ outAggCols, rejectNaN)
        end
    end

  and execSort (df0 : df, keys : V3Plan.sort_key list, nullsLast : bool) : df =
    let
      val n = #nrows df0
      val rejectNaN = #rejectNaN df0
      val keySpecs = List.map (fn (name, dir) => (findCol (df0, name), dir)) keys
      val arr = Array.tabulate (n, fn i => i)
      fun cmpIdx (i : int, j : int) : order =
        let
          fun go [] = EQUAL
            | go ((c, dir) :: rest) =
                let
                  val ord =
                    case (V3Col.isValid (#validity c, i), V3Col.isValid (#validity c, j)) of
                      (false, false) => EQUAL
                    | (false, true) => if nullsLast then GREATER else LESS
                    | (true, false) => if nullsLast then LESS else GREATER
                    | (true, true) =>
                        let val raw = V3Col.compareAt rejectNaN nullsLast (c, i, c, j)
                        in case dir of V3Plan.Asc => raw | V3Plan.Desc =>
                             (case raw of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
                        end
                in
                  case ord of EQUAL => go rest | other => other
                end
        in
          go keySpecs
        end
    in
      ArraySort.sort cmpIdx arr;
      takeDf (df0, Array.vector arr)
    end

  and execDistinct (df0 : df, subset : string list option, keepFirst : bool) : df =
    let
      val n = #nrows df0
      val rejectNaN = #rejectNaN df0
      val keyCols =
        case subset of
          NONE => #cols df0
        | SOME ks => List.map (fn k => findCol (df0, k)) ks
      val tbl : int list IntTable.table = IntTable.create (Int.max (16, n))
      val kept : int DynArray.t = DynArray.new (Int.max (8, n), 0)
      fun step i =
        let
          val h = Word.toIntX (hashRowKey rejectNaN (keyCols, i))
          val cands = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
          val dup = List.exists (fn j =>
            compareRowKey (rejectNaN, false) (keyCols, i, keyCols, j) = EQUAL) cands
        in
          if dup then ()
          else (IntTable.insert (tbl, h, i :: cands); DynArray.push (kept, i))
        end
      val () =
        if keepFirst then
          let fun go i = if i >= n then () else (step i; go (i + 1))
          in go 0
          end
        else
          let fun go i = if i < 0 then () else (step i; go (i - 1))
          in go (n - 1)
          end
      val idxs =
        if keepFirst then DynArray.toVector kept
        else
          let val m = DynArray.length kept
          in Vector.tabulate (m, fn k => DynArray.sub (kept, m - 1 - k))
          end
    in
      takeDf (df0, idxs)
    end

  and execWindow (df0 : df, partitionBy : string list, orderBy : V3Plan.sort_key list,
                  specs : V3Plan.window_spec list) : df =
    let
      val n = #nrows df0
      val rejectNaN = #rejectNaN df0
      val partCols = List.map (fn k => findCol (df0, k)) partitionBy
      val orderSpecs = List.map (fn (k, d) => (findCol (df0, k), d)) orderBy
      (* Build partitions preserving input order *)
      val partitions : int list list =
        if List.null partCols then
          if n = 0 then [] else [List.tabulate (n, fn i => i)]
        else
          let
            val tbl : int list IntTable.table = IntTable.create (Int.max (16, n div 2))
            val emptyG = DynArray.new (1, 0)
            val groups : int DynArray.t DynArray.t = DynArray.new (16, emptyG)
            val reps : int DynArray.t = DynArray.new (16, 0)
            fun add i =
              let
                val h = Word.toIntX (hashRowKey rejectNaN (partCols, i))
                val cands = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                fun findG [] = NONE
                  | findG (gid :: rest) =
                      if compareRowKey (rejectNaN, false)
                           (partCols, DynArray.sub (reps, gid), partCols, i) = EQUAL then SOME gid
                      else findG rest
              in
                case findG cands of
                  SOME gid => DynArray.push (DynArray.sub (groups, gid), i)
                | NONE =>
                    let val gid = DynArray.length reps
                        val g = DynArray.new (4, 0)
                    in DynArray.push (g, i); DynArray.push (groups, g); DynArray.push (reps, i);
                       IntTable.insert (tbl, h, gid :: cands)
                    end
              end
            fun go i = if i >= n then () else (add i; go (i + 1))
          in
            go 0;
            List.tabulate (DynArray.length reps, fn gid =>
              let val g = DynArray.sub (groups, gid)
              in List.tabulate (DynArray.length g, fn j => DynArray.sub (g, j))
              end)
          end
      fun sortPart (idxs : int list) : int vector =
        if List.null orderSpecs then Vector.fromList idxs
        else
          let
            val arr = Array.fromList idxs
            fun cmp (i, j) =
              let
                fun go [] = EQUAL
                  | go ((c, dir) :: rest) =
                      let
                        val raw = V3Col.compareAt rejectNaN true (c, i, c, j)
                        val ord = case dir of V3Plan.Asc => raw | V3Plan.Desc =>
                          (case raw of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
                      in
                        case ord of EQUAL => go rest | other => other
                      end
              in
                go orderSpecs
              end
          in
            ArraySort.sort cmp arr;
            Array.vector arr
          end
      val sortedParts = List.map sortPart partitions
      fun evalSpec ({outName, winOp} : V3Plan.window_spec) : V3Col.column =
        let
          val outArr = Array.array (n, V3Col.SNull)
          val outTy =
            case winOp of
              V3Plan.WinRowNumber => V3Col.TInt
            | V3Plan.WinRank => V3Col.TInt
            | V3Plan.WinDenseRank => V3Col.TInt
            | V3Plan.WinLag {col, ...} => V3Col.colType (findCol (df0, col))
            | V3Plan.WinLead {col, ...} => V3Col.colType (findCol (df0, col))
            | V3Plan.WinCumSum col => V3Col.colType (findCol (df0, col))
            | V3Plan.WinCumMax col => V3Col.colType (findCol (df0, col))
            | V3Plan.WinCumMin col => V3Col.colType (findCol (df0, col))
            | V3Plan.WinRollingMean _ => V3Col.TReal
            | V3Plan.WinRollingSum _ => V3Col.TReal
            | V3Plan.WinRollingStd _ => V3Col.TReal
          fun sameOrder (i, j) =
            List.all (fn (c, _) => V3Col.compareAt rejectNaN true (c, i, c, j) = EQUAL) orderSpecs
          fun runPart (pvec : int vector) =
            let
              val m = Vector.length pvec
            in
              case winOp of
                V3Plan.WinRowNumber =>
                  let fun go k = if k >= m then () else (Array.update (outArr, Vector.sub (pvec, k), V3Col.SInt (k + 1)); go (k + 1))
                  in go 0
                  end
              | V3Plan.WinRank =>
                  let
                    fun go (k, curRank) =
                      if k >= m then ()
                      else
                        let
                          val r = if k = 0 orelse not (sameOrder (Vector.sub (pvec, k - 1), Vector.sub (pvec, k)))
                                  then k + 1 else curRank
                        in
                          Array.update (outArr, Vector.sub (pvec, k), V3Col.SInt r);
                          go (k + 1, r)
                        end
                  in
                    go (0, 1)
                  end
              | V3Plan.WinDenseRank =>
                  let
                    fun go (k, curRank) =
                      if k >= m then ()
                      else
                        let
                          val r = if k = 0 then 1
                                  else if sameOrder (Vector.sub (pvec, k - 1), Vector.sub (pvec, k)) then curRank
                                  else curRank + 1
                        in
                          Array.update (outArr, Vector.sub (pvec, k), V3Col.SInt r);
                          go (k + 1, r)
                        end
                  in
                    go (0, 1)
                  end
              | V3Plan.WinLag {col, offset, default} =>
                  let
                    val c = findCol (df0, col)
                    val dfltScalar = case default of SOME l => scalarOfLit l | NONE => V3Col.SNull
                    fun go k =
                      if k >= m then ()
                      else
                        let
                          val srcPos = k - offset
                          val v = if srcPos >= 0 andalso srcPos < m then
                                    V3Col.getScalar (c, Vector.sub (pvec, srcPos))
                                  else dfltScalar
                        in
                          Array.update (outArr, Vector.sub (pvec, k), v);
                          go (k + 1)
                        end
                  in
                    go 0
                  end
              | V3Plan.WinLead {col, offset, default} =>
                  let
                    val c = findCol (df0, col)
                    val dfltScalar = case default of SOME l => scalarOfLit l | NONE => V3Col.SNull
                    fun go k =
                      if k >= m then ()
                      else
                        let
                          val srcPos = k + offset
                          val v = if srcPos >= 0 andalso srcPos < m then
                                    V3Col.getScalar (c, Vector.sub (pvec, srcPos))
                                  else dfltScalar
                        in
                          Array.update (outArr, Vector.sub (pvec, k), v);
                          go (k + 1)
                        end
                  in
                    go 0
                  end
              | V3Plan.WinCumSum col =>
                  let
                    val c = findCol (df0, col)
                    fun go (k, accOpt) =
                      if k >= m then ()
                      else
                        let
                          val idx = Vector.sub (pvec, k)
                          val v = V3Col.getScalar (c, idx)
                          val acc' =
                            case (accOpt, v) of
                              (acc, V3Col.SNull) => acc
                            | (NONE, x) => SOME x
                            | (SOME acc, x) => SOME (evalBinScalar rejectNaN (V3Expr.BAdd, acc, x))
                          val outV = case v of V3Col.SNull => V3Col.SNull | _ => (case acc' of SOME x => x | NONE => V3Col.SNull)
                        in
                          Array.update (outArr, idx, outV);
                          go (k + 1, acc')
                        end
                  in
                    go (0, NONE)
                  end
              | V3Plan.WinCumMax col =>
                  let
                    val c = findCol (df0, col)
                    fun go (k, bestOpt) =
                      if k >= m then ()
                      else
                        let
                          val idx = Vector.sub (pvec, k)
                          val best' =
                            if not (V3Col.isValid (#validity c, idx)) then bestOpt
                            else
                              case bestOpt of
                                NONE => SOME idx
                              | SOME bi =>
                                  if V3Col.compareAt rejectNaN false (c, idx, c, bi) = GREATER then SOME idx
                                  else bestOpt
                          val outV =
                            if not (V3Col.isValid (#validity c, idx)) then V3Col.SNull
                            else case best' of SOME bi => V3Col.getScalar (c, bi) | NONE => V3Col.SNull
                        in
                          Array.update (outArr, idx, outV);
                          go (k + 1, best')
                        end
                  in
                    go (0, NONE)
                  end
              | V3Plan.WinCumMin col =>
                  let
                    val c = findCol (df0, col)
                    fun go (k, bestOpt) =
                      if k >= m then ()
                      else
                        let
                          val idx = Vector.sub (pvec, k)
                          val best' =
                            if not (V3Col.isValid (#validity c, idx)) then bestOpt
                            else
                              case bestOpt of
                                NONE => SOME idx
                              | SOME bi =>
                                  if V3Col.compareAt rejectNaN true (c, idx, c, bi) = LESS then SOME idx
                                  else bestOpt
                          val outV =
                            if not (V3Col.isValid (#validity c, idx)) then V3Col.SNull
                            else case best' of SOME bi => V3Col.getScalar (c, bi) | NONE => V3Col.SNull
                        in
                          Array.update (outArr, idx, outV);
                          go (k + 1, best')
                        end
                  in
                    go (0, NONE)
                  end
              | V3Plan.WinRollingSum {col, window, minPeriods} =>
                  let
                    val c = findCol (df0, col)
                    fun go k =
                      if k >= m then ()
                      else
                        let
                          val lo = Int.max (0, k - window + 1)
                          fun sumWin (j, cnt, acc) =
                            if j > k then (cnt, acc)
                            else
                              case V3Col.toReal (c, Vector.sub (pvec, j)) of
                                NONE => sumWin (j + 1, cnt, acc)
                              | SOME x => sumWin (j + 1, cnt + 1, acc + x)
                          val (cnt, acc) = sumWin (lo, 0, 0.0)
                          val outV = if cnt >= minPeriods andalso cnt > 0 then V3Col.SReal acc else V3Col.SNull
                        in
                          Array.update (outArr, Vector.sub (pvec, k), outV);
                          go (k + 1)
                        end
                  in
                    go 0
                  end
              | V3Plan.WinRollingMean {col, window, minPeriods} =>
                  let
                    val c = findCol (df0, col)
                    fun go k =
                      if k >= m then ()
                      else
                        let
                          val lo = Int.max (0, k - window + 1)
                          fun sumWin (j, cnt, acc) =
                            if j > k then (cnt, acc)
                            else
                              case V3Col.toReal (c, Vector.sub (pvec, j)) of
                                NONE => sumWin (j + 1, cnt, acc)
                              | SOME x => sumWin (j + 1, cnt + 1, acc + x)
                          val (cnt, acc) = sumWin (lo, 0, 0.0)
                          val outV = if cnt >= minPeriods andalso cnt > 0 then V3Col.SReal (acc / Real.fromInt cnt) else V3Col.SNull
                        in
                          Array.update (outArr, Vector.sub (pvec, k), outV);
                          go (k + 1)
                        end
                  in
                    go 0
                  end
              | V3Plan.WinRollingStd {col, window, minPeriods} =>
                  let
                    val c = findCol (df0, col)
                    fun go k =
                      if k >= m then ()
                      else
                        let
                          val lo = Int.max (0, k - window + 1)
                          fun collectWin (j, acc) =
                            if j > k then acc
                            else
                              case V3Col.toReal (c, Vector.sub (pvec, j)) of
                                NONE => collectWin (j + 1, acc)
                              | SOME x => collectWin (j + 1, x :: acc)
                          val xs = collectWin (lo, [])
                          val cnt = List.length xs
                          val outV =
                            if cnt >= minPeriods andalso cnt >= 2 then
                              let
                                val mu = List.foldl Real.+ 0.0 xs / Real.fromInt cnt
                                val ss = List.foldl (fn (x, a) => let val d = x - mu in a + d * d end) 0.0 xs
                              in
                                V3Col.SReal (Math.sqrt (ss / Real.fromInt (cnt - 1)))
                              end
                            else V3Col.SNull
                        in
                          Array.update (outArr, Vector.sub (pvec, k), outV);
                          go (k + 1)
                        end
                  in
                    go 0
                  end
            end
          val () = List.app runPart sortedParts
          val xs = List.tabulate (n, fn i => Array.sub (outArr, i))
        in
          V3Col.fromScalars (outName, outTy, xs)
        end
      val specCols = List.map evalSpec specs
      fun mergeCols ([], newCs) = newCs
        | mergeCols (c :: cs, newCs) =
            case List.find (fn nc => #name nc = #name c) newCs of
              SOME nc => nc :: mergeCols (cs, List.filter (fn x => #name x <> #name c) newCs)
            | NONE => c :: mergeCols (cs, newCs)
    in
      makeDf (n, mergeCols (#cols df0, specCols), rejectNaN)
    end

  and execAsofJoin (dl : df, dr : df, by : string list,
                    leftOn : string, rightOn : string,
                    direction : V3Plan.asof_dir, tolerance : V3Expr.lit option,
                    suffix : string) : df =
    let
      val nl = #nrows dl
      val nr = #nrows dr
      val rejectNaN = #rejectNaN dl orelse #rejectNaN dr
      val lByCols = List.map (fn k => findCol (dl, k)) by
      val rByCols = List.map (fn k => findCol (dr, k)) by
      val lOnCol = findCol (dl, leftOn)
      val rOnCol = findCol (dr, rightOn)
      (* Partition right rows by `by` and sort each partition stably by `rightOn` *)
      val rTbl = buildRowHashIndex (rejectNaN, true) (rByCols, nr)
      val rGroupCache : (int * int vector) list IntTable.table =
        IntTable.create (Int.max (16, nr div 2))
      val rAllSorted : int vector option ref = ref NONE
      fun sortRightIdxs idxs =
        let
          val validIdxs = List.filter (fn j => V3Col.isValid (#validity rOnCol, j)) idxs
          val arr = Array.fromList validIdxs
          val () = ArraySort.sort (fn (i, j) =>
            V3Col.compareAt rejectNaN true (rOnCol, i, rOnCol, j)) arr
        in
          Array.vector arr
        end
      fun getRightSorted (li : int) : int vector =
        if List.null by then
          (case !rAllSorted of
             SOME v => v
           | NONE =>
               let val v = sortRightIdxs (List.tabulate (nr, fn j => j))
               in rAllSorted := SOME v; v
               end)
        else if rowKeyHasNull (lByCols, li) then
          Vector.fromList []
        else
          let
            val h = Word.toIntX (hashRowKey rejectNaN (lByCols, li))
            val bucket = case IntTable.find (rGroupCache, h) of SOME xs => xs | NONE => []
            fun findCached [] = NONE
              | findCached ((repRi, vec) :: rest) =
                  if compareRowKey (rejectNaN, false) (rByCols, repRi, lByCols, li) = EQUAL then
                    SOME vec
                  else findCached rest
          in
            case findCached bucket of
              SOME vec => vec
            | NONE =>
                let
                  val matches = lookupMatchingRows rejectNaN (rTbl, rByCols, lByCols, li)
                in
                  case matches of
                    [] => Vector.fromList []
                  | repRi :: _ =>
                      let val vec = sortRightIdxs matches
                      in IntTable.insert (rGroupCache, h, (repRi, vec) :: bucket);
                         vec
                      end
                end
          end
      fun withinTol (li : int, ri : int) : bool =
        case tolerance of
          NONE => true
        | SOME tolLit =>
            let
              val ls = V3Col.getScalar (lOnCol, li)
              val rs = V3Col.getScalar (rOnCol, ri)
            in
              case (ls, rs, tolLit) of
                (V3Col.SReal lv, V3Col.SReal rv, V3Expr.LReal t) => Real.abs (lv - rv) <= t
              | (V3Col.SReal lv, V3Col.SReal rv, V3Expr.LInt t) => Real.abs (lv - rv) <= Real.fromInt t
              | (V3Col.SInt lv, V3Col.SInt rv, V3Expr.LInt t) => Int.abs (lv - rv) <= t
              | (V3Col.SInt64 lv, V3Col.SInt64 rv, V3Expr.LInt64 t) => Int64.abs (Int64.- (lv, rv)) <= t
              | (V3Col.SInt64 lv, V3Col.SInt64 rv, V3Expr.LInt t) => Int64.abs (Int64.- (lv, rv)) <= Int64.fromInt t
              | (V3Col.SDate lv, V3Col.SDate rv, V3Expr.LInt t) => Int.abs (lv - rv) <= t
              | _ => true
            end
      fun distOf (li : int, ri : int) : real =
        case (V3Col.toReal (lOnCol, li), V3Col.toReal (rOnCol, ri)) of
          (SOME a, SOME b) => Real.abs (a - b)
        | _ => 0.0
      fun matchLeft (li : int) : int =
        if not (V3Col.isValid (#validity lOnCol, li)) then ~1
        else
          let
            val rvec = getRightSorted li
            val m = Vector.length rvec
          in
            if m = 0 then ~1
            else
              (* upperBound: least pos where rOn > lOn; lowerBound: least pos where rOn >= lOn *)
              let
                val ub = BinarySearch.partitionPoint (fn pos =>
                  let val rj = Vector.sub (rvec, pos)
                  in V3Col.compareAt rejectNaN true (rOnCol, rj, lOnCol, li) <> GREATER
                  end) (0, m)
                val lb = BinarySearch.partitionPoint (fn pos =>
                  let val rj = Vector.sub (rvec, pos)
                  in V3Col.compareAt rejectNaN true (rOnCol, rj, lOnCol, li) = LESS
                  end) (0, m)
                val candOpt =
                  case direction of
                    V3Plan.Backward =>
                      if ub > 0 then SOME (Vector.sub (rvec, ub - 1)) else NONE
                  | V3Plan.Forward =>
                      if lb < m then SOME (Vector.sub (rvec, lb)) else NONE
                  | V3Plan.Nearest =>
                      let
                        val bwd = if ub > 0 then SOME (Vector.sub (rvec, ub - 1)) else NONE
                        val fwd = if lb < m then SOME (Vector.sub (rvec, lb)) else NONE
                      in
                        case (bwd, fwd) of
                          (NONE, x) => x
                        | (x, NONE) => x
                        | (SOME b, SOME f) =>
                            if distOf (li, b) <= distOf (li, f) then SOME b else SOME f
                      end
              in
                case candOpt of
                  NONE => ~1
                | SOME ri => if withinTol (li, ri) then ri else ~1
              end
          end
      val rMatchedIdxs = Vector.tabulate (nl, matchLeft)
      val leftNames = colNames dl
      val rOutCols =
        List.map (fn rc =>
          let
            val rn = #name rc
            val outN = if List.exists (fn ln => ln = rn) leftNames then rn ^ suffix else rn
            val c = V3Col.takeOpt (rc, rMatchedIdxs)
          in
            {name = outN, data = #data c, validity = #validity c}
          end) (#cols dr)
    in
      makeDf (nl, #cols dl @ rOutCols, rejectNaN)
    end

  and execExplode (df0 : df, col : string) : df =
    let
      val n = #nrows df0
      val target = findCol (df0, col)
      val elemTy =
        case V3Col.colType target of
          V3Col.TList et => et
        | _ => raise ExecError ("explode requires a list column: " ^ col)
      val rowMap : int DynArray.t = DynArray.new (Int.max (8, n), 0)
      val expVals : V3Col.scalar DynArray.t = DynArray.new (Int.max (8, n), V3Col.SNull)
      fun go i =
        if i >= n then ()
        else
          (case V3Col.getScalar (target, i) of
             V3Col.SNull =>
               (DynArray.push (rowMap, i); DynArray.push (expVals, V3Col.SNull))
           | V3Col.SList inner =>
               let val m = V3Col.dataLength inner
                   val tmpCol = {name = col, data = inner, validity = NONE}
               in
                 if m = 0 then
                   (DynArray.push (rowMap, i); DynArray.push (expVals, V3Col.SNull))
                 else
                   let fun emit k =
                         if k >= m then ()
                         else (DynArray.push (rowMap, i);
                               DynArray.push (expVals, V3Col.getScalar (tmpCol, k));
                               emit (k + 1))
                   in emit 0
                   end
               end
           | _ => raise ExecError ("explode expected list at row " ^ Int.toString i);
           go (i + 1))
      val () = go 0
      val idxs = DynArray.toVector rowMap
      val valList = List.tabulate (DynArray.length expVals, fn k => DynArray.sub (expVals, k))
      val newCol = V3Col.fromScalars (col, elemTy, valList)
      val cols' = List.map (fn c =>
        if #name c = col then newCol else V3Col.take (c, idxs)) (#cols df0)
    in
      makeDf (Vector.length idxs, cols', #rejectNaN df0)
    end

  and execPivot (df0 : df, index : string list, columns : string, values : string, agg : string) : df =
    let
      val n = #nrows df0
      val rejectNaN = #rejectNaN df0
      val idxCols = List.map (fn k => findCol (df0, k)) index
      val colCol = findCol (df0, columns)
      val valCol = findCol (df0, values)
      (* Discover unique pivot column names sorted deterministically *)
      val pivNamesRaw =
        List.mapPartial (fn i => V3Col.formatCell (colCol, i)) (List.tabulate (n, fn i => i))
      val pivNames = Vector.foldr (op ::) [] (VectorSort.sortUnique String.compare (Vector.fromList pivNamesRaw))
      (* Group rows by index *)
      val tbl : int list IntTable.table = IntTable.create (Int.max (16, n))
      val groupReps : int DynArray.t = DynArray.new (16, 0)
      val groupRows : int list DynArray.t = DynArray.new (16, [])
      fun addRow i =
        let
          val h = Word.toIntX (hashRowKey rejectNaN (idxCols, i))
          val cands = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
          fun findG [] = NONE
            | findG (gid :: rest) =
                if compareRowKey (rejectNaN, false)
                     (idxCols, DynArray.sub (groupReps, gid), idxCols, i) = EQUAL then SOME gid
                else findG rest
        in
          case findG cands of
            SOME gid => DynArray.update (groupRows, gid, i :: DynArray.sub (groupRows, gid))
          | NONE =>
              let val gid = DynArray.length groupReps
              in DynArray.push (groupReps, i);
                 DynArray.push (groupRows, [i]);
                 IntTable.insert (tbl, h, gid :: cands)
              end
        end
      val () = let fun go i = if i >= n then () else (addRow i; go (i + 1)) in go 0 end
      val ng = DynArray.length groupReps
      val repVec = DynArray.toVector groupReps
      val outIdxCols = List.map (fn c => V3Col.take (c, repVec)) idxCols
      val groups = List.tabulate (ng, fn gid => List.rev (DynArray.sub (groupRows, gid)))
      val valTy = V3Col.colType valCol
      fun aggSubset (idxs : int list) : V3Col.scalar =
        if List.null idxs then
          (if agg = "count" then V3Col.SInt 0 else V3Col.SNull)
        else
          case agg of
            "first" => V3Col.getScalar (valCol, hd idxs)
          | "last" => V3Col.getScalar (valCol, List.last idxs)
          | "count" => V3Col.SInt (List.length (List.filter (fn i => V3Col.isValid (#validity valCol, i)) idxs))
          | "sum" =>
              let
                val rs = List.mapPartial (fn i => V3Col.toReal (valCol, i)) idxs
              in
                if List.null rs then V3Col.SNull
                else if valTy = V3Col.TInt then
                  V3Col.SInt (List.foldl (fn (i, a) =>
                    case V3Col.getScalar (valCol, i) of V3Col.SInt x => a + x | _ => a) 0 idxs)
                else V3Col.SReal (List.foldl Real.+ 0.0 rs)
              end
          | "mean" =>
              let val rs = List.mapPartial (fn i => V3Col.toReal (valCol, i)) idxs
              in if List.null rs then V3Col.SNull
                 else V3Col.SReal (List.foldl Real.+ 0.0 rs / Real.fromInt (List.length rs))
              end
          | "min" =>
              let
                val nonNull = List.filter (fn i => V3Col.isValid (#validity valCol, i)) idxs
              in
                case nonNull of
                  [] => V3Col.SNull
                | i0 :: rest =>
                    let val best = List.foldl (fn (i, b) =>
                          if V3Col.compareAt rejectNaN true (valCol, i, valCol, b) = LESS then i else b)
                          i0 rest
                    in V3Col.getScalar (valCol, best)
                    end
              end
          | "max" =>
              let
                val nonNull = List.filter (fn i => V3Col.isValid (#validity valCol, i)) idxs
              in
                case nonNull of
                  [] => V3Col.SNull
                | i0 :: rest =>
                    let val best = List.foldl (fn (i, b) =>
                          if V3Col.compareAt rejectNaN false (valCol, i, valCol, b) = GREATER then i else b)
                          i0 rest
                    in V3Col.getScalar (valCol, best)
                    end
              end
          | _ => raise ExecError ("unsupported pivot agg: " ^ agg)
      val outValTy =
        case agg of
          "count" => V3Col.TInt
        | "mean" => V3Col.TReal
        | _ => valTy
      val pivCols = List.map (fn pName =>
        let
          val scalars = List.map (fn gIdxs =>
            let val matching = List.filter (fn i =>
                  case V3Col.formatCell (colCol, i) of
                    SOME s => s = pName
                  | NONE => false) gIdxs
            in aggSubset matching
            end) groups
        in
          V3Col.fromScalars (pName, outValTy, scalars)
        end) pivNames
    in
      makeDf (ng, outIdxCols @ pivCols, rejectNaN)
    end

  and execMelt (df0 : df, idVars : string list, valueVarsOpt : string list option,
                varName : string, valueName : string) : df =
    let
      val n = #nrows df0
      val valVars =
        case valueVarsOpt of
          SOME vs => vs
        | NONE => List.filter (fn c => not (List.exists (fn k => k = c) idVars)) (colNames df0)
      val k = List.length valVars
      val totalRows = n * k
      val idCols = List.map (fn nm => findCol (df0, nm)) idVars
      val valCols = List.map (fn nm => findCol (df0, nm)) valVars
      val repIdxs = Vector.tabulate (totalRows, fn r => r mod n)
      val outIds = List.map (fn c => V3Col.take (c, repIdxs)) idCols
      val varArr = Vector.fromList valVars
      val outVarCol = V3Col.fromStrVec (varName, Vector.tabulate (totalRows, fn r =>
        Vector.sub (varArr, r div n)))
      val renamedValCols = List.map (fn c =>
        {name = valueName, data = #data c, validity = #validity c}) valCols
      val outValCol =
        if List.null renamedValCols then V3Col.emptyOf (valueName, V3Col.TStr)
        else V3Col.concat renamedValCols
    in
      makeDf (totalRows, outIds @ [outVarCol, outValCol], #rejectNaN df0)
    end

  (* ---- Missing Data, Describe & Sample ---- *)

  fun fillMissing (strat : fill_strategy) (targetCols : string list) (df0 : df) : df =
    let
      val n = #nrows df0
      val rejectNaN = #rejectNaN df0
      val targets = if List.null targetCols then colNames df0 else targetCols
      fun isTarget c = List.exists (fn t => t = #name c) targets
      fun fillCol (c : V3Col.column) : V3Col.column =
        if not (isTarget c) orelse V3Col.nullCount c = 0 then c
        else
          let val ty = V3Col.colType c
          in
            case strat of
              FillConst lit =>
                let val sc = scalarOfLit lit
                    val xs = List.tabulate (n, fn i =>
                      case V3Col.getScalar (c, i) of V3Col.SNull => sc | v => v)
                in V3Col.fromScalars (#name c, ty, xs)
                end
            | FillForward =>
                let
                  val arr = Array.array (n, V3Col.SNull)
                  fun go (i, last) =
                    if i >= n then ()
                    else
                      case V3Col.getScalar (c, i) of
                        V3Col.SNull => (Array.update (arr, i, last); go (i + 1, last))
                      | v => (Array.update (arr, i, v); go (i + 1, v))
                in
                  go (0, V3Col.SNull);
                  V3Col.fromScalars (#name c, ty, List.tabulate (n, fn i => Array.sub (arr, i)))
                end
            | FillBackward =>
                let
                  val arr = Array.array (n, V3Col.SNull)
                  fun go (i, nextV) =
                    if i < 0 then ()
                    else
                      case V3Col.getScalar (c, i) of
                        V3Col.SNull => (Array.update (arr, i, nextV); go (i - 1, nextV))
                      | v => (Array.update (arr, i, v); go (i - 1, v))
                in
                  go (n - 1, V3Col.SNull);
                  V3Col.fromScalars (#name c, ty, List.tabulate (n, fn i => Array.sub (arr, i)))
                end
            | FillMean =>
                let
                  val rs = List.mapPartial (fn i => V3Col.toReal (c, i)) (List.tabulate (n, fn i => i))
                in
                  if List.null rs then c
                  else
                    let
                      val mu = List.foldl Real.+ 0.0 rs / Real.fromInt (List.length rs)
                      val xs = List.tabulate (n, fn i =>
                        case V3Col.getScalar (c, i) of
                          V3Col.SNull => V3Col.SReal mu
                        | V3Col.SInt x => V3Col.SReal (Real.fromInt x)
                        | V3Col.SInt64 x => V3Col.SReal (Real.fromLargeInt (Int64.toLarge x))
                        | v => v)
                    in
                      V3Col.fromScalars (#name c, V3Col.TReal, xs)
                    end
                end
            | FillGroupMean byCols =>
                let
                  val gCols = List.map (fn k => findCol (df0, k)) byCols
                  val tbl : (real * int) list IntTable.table = IntTable.create (Int.max (16, n div 2))
                  val gReps : int DynArray.t = DynArray.new (16, 0)
                  val gStats : (real * int) DynArray.t = DynArray.new (16, (0.0, 0))
                  val rowGid = Array.array (n, ~1)
                  fun addRow i =
                    let
                      val h = Word.toIntX (hashRowKey rejectNaN (gCols, i))
                      val cands = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                      (* store group index in a second lookup *)
                      val _ = cands
                    in
                      ()
                    end
                  (* Simpler exact group index map *)
                  val gTbl : int list IntTable.table = IntTable.create (Int.max (16, n div 2))
                  fun pass1 i =
                    if i >= n then ()
                    else
                      let
                        val h = Word.toIntX (hashRowKey rejectNaN (gCols, i))
                        val cands = case IntTable.find (gTbl, h) of SOME xs => xs | NONE => []
                        fun findG [] = NONE
                          | findG (gid :: rest) =
                              if compareRowKey (rejectNaN, false)
                                   (gCols, DynArray.sub (gReps, gid), gCols, i) = EQUAL then SOME gid
                              else findG rest
                        val gid =
                          case findG cands of
                            SOME g => g
                          | NONE =>
                              let val g = DynArray.length gReps
                              in DynArray.push (gReps, i);
                                 DynArray.push (gStats, (0.0, 0));
                                 IntTable.insert (gTbl, h, g :: cands);
                                 g
                              end
                        val () = Array.update (rowGid, i, gid)
                        val () =
                          case V3Col.toReal (c, i) of
                            NONE => ()
                          | SOME r =>
                              let val (s, cnt) = DynArray.sub (gStats, gid)
                              in DynArray.update (gStats, gid, (s + r, cnt + 1))
                              end
                      in
                        pass1 (i + 1)
                      end
                  val _ = addRow
                  val _ = tbl
                  val () = pass1 0
                  val xs = List.tabulate (n, fn i =>
                    case V3Col.getScalar (c, i) of
                      V3Col.SNull =>
                        let val (s, cnt) = DynArray.sub (gStats, Array.sub (rowGid, i))
                        in if cnt > 0 then V3Col.SReal (s / Real.fromInt cnt) else V3Col.SNull
                        end
                    | V3Col.SInt x => V3Col.SReal (Real.fromInt x)
                    | V3Col.SInt64 x => V3Col.SReal (Real.fromLargeInt (Int64.toLarge x))
                    | v => v)
                in
                  V3Col.fromScalars (#name c, V3Col.TReal, xs)
                end
          end
    in
      {nrows = n, cols = List.map fillCol (#cols df0), rejectNaN = rejectNaN}
    end

  fun dropMissing (subsetOpt : string list option) (df0 : df) : df =
    let
      val n = #nrows df0
      val checkCols =
        case subsetOpt of
          NONE => #cols df0
        | SOME cs => List.map (fn nm => findCol (df0, nm)) cs
      val kept = DynArray.new (Int.max (8, n), 0)
      fun go i =
        if i >= n then ()
        else
          (if List.all (fn c => V3Col.isValid (#validity c, i)) checkCols then
             DynArray.push (kept, i)
           else ();
           go (i + 1))
    in
      go 0;
      takeDf (df0, DynArray.toVector kept)
    end

  fun describe (df0 : df) : df =
    let
      val n = #nrows df0
      val cols = #cols df0
      val colNameVec = Vector.fromList (List.map #name cols)
      val countVec = Vector.fromList (List.map (fn c => n - V3Col.nullCount c) cols)
      val nullVec = Vector.fromList (List.map V3Col.nullCount cols)
      fun numSummary (c : V3Col.column) =
        let
          val rs = List.mapPartial (fn i =>
            case V3Col.toReal (c, i) of
              SOME r => if Real.isFinite r then SOME r else NONE
            | NONE => NONE) (List.tabulate (n, fn i => i))
        in
          case rs of
            [] => (NONE, NONE, NONE, NONE, NONE, NONE, NONE)
          | _ =>
              let
                val v = Vector.fromList rs
                val m = Vector.length v
                val sorted = VectorSort.sort Real.compare v
                val minV = Vector.sub (sorted, 0)
                val maxV = Vector.sub (sorted, m - 1)
                val mu = Vector.foldl Real.+ 0.0 v / Real.fromInt m
                val stdOpt =
                  if m < 2 then NONE
                  else
                    let val ss = Vector.foldl (fn (x, a) => let val d = x - mu in a + d * d end) 0.0 v
                    in SOME (Math.sqrt (ss / Real.fromInt (m - 1)))
                    end
                val q25 = Stats.quantile Stats.R7 (v, 0.25)
                val med = Stats.quantile Stats.R7 (v, 0.5)
                val q75 = Stats.quantile Stats.R7 (v, 0.75)
              in
                (SOME mu, stdOpt, SOME minV, SOME q25, SOME med, SOME q75, SOME maxV)
              end
        end
      val sums = List.map numSummary cols
    in
      makeDf (List.length cols, [
        V3Col.fromStrVec ("column", colNameVec),
        V3Col.fromIntVec ("count", countVec),
        V3Col.fromIntVec ("null_count", nullVec),
        V3Col.fromRealOpts ("mean", List.map #1 sums),
        V3Col.fromRealOpts ("std", List.map #2 sums),
        V3Col.fromRealOpts ("min", List.map #3 sums),
        V3Col.fromRealOpts ("q25", List.map #4 sums),
        V3Col.fromRealOpts ("median", List.map #5 sums),
        V3Col.fromRealOpts ("q75", List.map #6 sums),
        V3Col.fromRealOpts ("max", List.map #7 sums)
      ], false)
    end

  fun sample {n : int option, frac : real option, seed : int, replace : bool} (df0 : df) : df =
    let
      val total = #nrows df0
      val targetN =
        case (n, frac) of
          (SOME k, _) => Int.max (0, k)
        | (NONE, SOME f) => Int.max (0, Real.round (f * Real.fromInt total))
        | (NONE, NONE) => total
      fun nextRng (st : Word64.word) : Word64.word =
        Word64.+ (Word64.* (st, 0wx5851f42d4c957f2d), 0wx14057b7ef767814f)
      fun randBound (st : Word64.word, bound : int) : int * Word64.word =
        let
          val st' = nextRng st
          val hi = Word64.toInt (Word64.mod (Word64.>> (st', 0w16), Word64.fromInt bound))
        in
          (hi, st')
        end
      val s0 = Word64.fromInt (if seed = 0 then 1 else seed)
    in
      if total = 0 orelse targetN = 0 then
        takeDf (df0, Vector.fromList [])
      else if replace then
        let
          val arr = Array.array (targetN, 0)
          fun go (i, st) =
            if i >= targetN then ()
            else
              let val (idx, st') = randBound (st, total)
              in Array.update (arr, i, idx); go (i + 1, st')
              end
        in
          go (0, s0);
          takeDf (df0, Array.vector arr)
        end
      else
        let
          val actual = Int.min (targetN, total)
          val pool = Array.tabulate (total, fn i => i)
          fun shuffle (i, st) =
            if i >= actual then ()
            else
              let
                val (jOff, st') = randBound (st, total - i)
                val j = i + jOff
                val tmp = Array.sub (pool, i)
              in
                Array.update (pool, i, Array.sub (pool, j));
                Array.update (pool, j, tmp);
                shuffle (i + 1, st')
              end
        in
          shuffle (0, s0);
          takeDf (df0, Vector.tabulate (actual, fn i => Array.sub (pool, i)))
        end
    end
end
