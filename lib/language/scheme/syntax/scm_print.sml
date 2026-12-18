(* Implements: SCM_PRINT *)
structure ScmPrint :> SCM_PRINT =
struct
  structure D = ScmDialect
  structure Da = ScmDatum
  structure L = ScmLexer

  datatype mode =
      Write
    | WriteShared
    | WriteSimple
    | Display

  val z0 = IntInf.fromInt 0

  fun showInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun showIntInf (z : IntInf.int) : string =
    if IntInf.< (z, z0) then "-" ^ IntInf.toString (IntInf.~ z)
    else IntInf.toString z

  fun zeros (n : int) : string =
    if n <= 0 then ""
    else String.implode (List.tabulate (n, fn _ => #"0"))

  fun digitsToStr (ds : int list) : string =
    String.implode (List.map (fn d => Char.chr (48 + d)) ds)

  fun formatFloat (r : real) : string =
    if Real.isNan r then
      if Real.signBit r then "-nan.0" else "+nan.0"
    else if not (Real.isFinite r) then
      if Real.signBit r then "-inf.0" else "+inf.0"
    else
      let
        val {class, sign, digits, exp} = Real.toDecimal r
        val signStr = if sign then "-" else ""
      in
        case class of
          IEEEReal.ZERO => signStr ^ "0.0"
        | _ =>
            (case digits of
               [] => signStr ^ "0.0"
             | d0 :: rest =>
                 let val len = List.length digits in
                   if exp >= 1 andalso exp <= 15 then
                     if len <= exp then
                       signStr ^ digitsToStr digits ^ zeros (exp - len) ^ ".0"
                     else
                       let
                         val intPart = List.take (digits, exp)
                         val fracPart = List.drop (digits, exp)
                       in
                         signStr ^ digitsToStr intPart ^ "." ^ digitsToStr fracPart
                       end
                   else if exp >= ~3 andalso exp <= 0 then
                     signStr ^ "0." ^ zeros (~exp) ^ digitsToStr digits
                   else
                     let
                       val e = exp - 1
                       val fracStr = if List.null rest then "0" else digitsToStr rest
                     in
                       signStr ^ String.str (Char.chr (48 + d0)) ^ "." ^ fracStr ^ "e" ^ showInt e
                     end
                 end)
      end

  fun formatRealLit (Da.LitExact (Da.ExInt n)) = showIntInf n
    | formatRealLit (Da.LitExact (Da.ExRat (p, q))) = showIntInf p ^ "/" ^ showIntInf q
    | formatRealLit (Da.LitInexact r) = formatFloat r

  fun realLitNegOrSignedPrefix (Da.LitExact (Da.ExInt n)) = IntInf.< (n, z0)
    | realLitNegOrSignedPrefix (Da.LitExact (Da.ExRat (p, _))) = IntInf.< (p, z0)
    | realLitNegOrSignedPrefix (Da.LitInexact r) =
        Real.isNan r orelse not (Real.isFinite r) orelse Real.signBit r

  fun formatNum (Da.LitReal r) : string = formatRealLit r
    | formatNum (Da.LitComp (re, im)) : string =
        let
          val reStr = formatRealLit re
          val imStr = formatRealLit im
          val sep = if realLitNegOrSignedPrefix im then "" else "+"
        in
          reStr ^ sep ^ imStr ^ "i"
        end

  fun needsHexEscape (cp : int) : bool =
    if cp < 32 orelse cp = 127 then true
    else if cp < 128 then false
    else
      case CodePoint.category cp of
        CodePoint.Control => true
      | CodePoint.Format => true
      | CodePoint.Surrogate => true
      | CodePoint.Unassigned => true
      | CodePoint.LineSeparator => true
      | CodePoint.ParagraphSeparator => true
      | _ => false

  fun hexEscape (cp : int) : string =
    "\\x" ^ String.map Char.toLower (Int.fmt StringCvt.HEX cp) ^ ";"

  fun formatString (std : D.std, s : string) : string =
    let
      val buf = CharBuf.new (String.size s + 2)
      val () = CharBuf.pushChar (buf, #"\"")
      val cps = Utf8.explode s
      val () =
        List.app
          (fn cp =>
            if cp = 34 (* " *) then CharBuf.pushString (buf, "\\\"")
            else if cp = 92 (* \ *) then CharBuf.pushString (buf, "\\\\")
            else if std = D.R6rs orelse std = D.R7rsSmall then
              if cp = 7 then CharBuf.pushString (buf, "\\a")
              else if cp = 8 then CharBuf.pushString (buf, "\\b")
              else if cp = 9 then CharBuf.pushString (buf, "\\t")
              else if cp = 10 then CharBuf.pushString (buf, "\\n")
              else if cp = 13 then CharBuf.pushString (buf, "\\r")
              else if std = D.R6rs andalso cp = 11 then CharBuf.pushString (buf, "\\v")
              else if std = D.R6rs andalso cp = 12 then CharBuf.pushString (buf, "\\f")
              else if needsHexEscape cp then CharBuf.pushString (buf, hexEscape cp)
              else CharBuf.pushString (buf, Utf8.encode cp)
            else
              CharBuf.pushString (buf, Utf8.encode cp))
          cps
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun formatChar (std : D.std, cp : int) : string =
    case std of
      D.R6rs =>
        (case cp of
           0 => "#\\nul"
         | 7 => "#\\alarm"
         | 8 => "#\\backspace"
         | 9 => "#\\tab"
         | 10 => "#\\newline"
         | 11 => "#\\vtab"
         | 12 => "#\\page"
         | 13 => "#\\return"
         | 27 => "#\\esc"
         | 32 => "#\\space"
         | 127 => "#\\delete"
         | _ =>
             if needsHexEscape cp then
               "#\\x" ^ String.map Char.toLower (Int.fmt StringCvt.HEX cp)
             else "#\\" ^ Utf8.encode cp)
    | D.R7rsSmall =>
        (case cp of
           0 => "#\\null"
         | 7 => "#\\alarm"
         | 8 => "#\\backspace"
         | 9 => "#\\tab"
         | 10 => "#\\newline"
         | 13 => "#\\return"
         | 27 => "#\\escape"
         | 32 => "#\\space"
         | 127 => "#\\delete"
         | _ =>
             if needsHexEscape cp then
               "#\\x" ^ String.map Char.toLower (Int.fmt StringCvt.HEX cp)
             else "#\\" ^ Utf8.encode cp)
    | _ =>
        (case cp of
           32 => "#\\space"
         | 10 => "#\\newline"
         | _ => "#\\" ^ Utf8.encode cp)

  fun formatSymbol (std : D.std, s : string) : string =
    let
      val cps = Utf8.explode s
      val hasNonPrint = List.exists needsHexEscape cps
    in
      if not hasNonPrint andalso L.isValidBareIdent (std, s) andalso not (L.isValidNumber (std, s)) then
        s
      else if std = D.R7rsSmall then
        let
          val buf = CharBuf.new (String.size s + 2)
          val () = CharBuf.pushChar (buf, #"|")
          val () =
            List.app
              (fn cp =>
                if cp = 124 (* | *) then CharBuf.pushString (buf, "\\|")
                else if cp = 92 (* \ *) then CharBuf.pushString (buf, "\\\\")
                else if cp = 7 then CharBuf.pushString (buf, "\\a")
                else if cp = 8 then CharBuf.pushString (buf, "\\b")
                else if cp = 9 then CharBuf.pushString (buf, "\\t")
                else if cp = 10 then CharBuf.pushString (buf, "\\n")
                else if cp = 13 then CharBuf.pushString (buf, "\\r")
                else if needsHexEscape cp then CharBuf.pushString (buf, hexEscape cp)
                else CharBuf.pushString (buf, Utf8.encode cp))
              cps
          val () = CharBuf.pushChar (buf, #"|")
        in
          CharBuf.toString buf
        end
      else if std = D.R6rs then
        let
          val buf = CharBuf.new (String.size s + 4)
          val () =
            List.app
              (fn cp =>
                if needsHexEscape cp orelse L.isDelimiter (D.R6rs, cp) orelse cp = 92 then
                  CharBuf.pushString (buf, hexEscape cp)
                else
                  CharBuf.pushString (buf, Utf8.encode cp))
              cps
        in
          if String.size s = 0 then "\\x0;"
          else CharBuf.toString buf
        end
      else s
    end

  (* ---- Graph analysis for #n= / #n# cycles and sharing ---- *)

  fun hasLabels (Da.DLabelDef _) = true
    | hasLabels (Da.DLabelRef _) = true
    | hasLabels (Da.DPair (a, b)) = hasLabels a orelse hasLabels b
    | hasLabels (Da.DVec v) =
        let
          val n = Vector.length v
          fun loop i = i < n andalso (hasLabels (Vector.sub (v, i)) orelse loop (i + 1))
        in
          loop 0
        end
    | hasLabels _ = false

  type graph_info = {
    defs : Da.datum IntMap.map,
    needsLabel : IntSet.set
  }

  fun analyzeGraph (mode : mode, root : Da.datum) : graph_info =
    let
      val defsRef : Da.datum IntMap.map ref = ref IntMap.empty
      fun collectDefs (Da.DLabelDef (id, body)) =
            (defsRef := IntMap.insert (!defsRef, id, body); collectDefs body)
        | collectDefs (Da.DPair (a, b)) = (collectDefs a; collectDefs b)
        | collectDefs (Da.DVec v) = Vector.app collectDefs v
        | collectDefs _ = ()
      val () = collectDefs root
      val defs = !defsRef

      val refCounts : int IntMap.map ref = ref IntMap.empty
      val cyclic : IntSet.set ref = ref IntSet.empty
      val expanded : IntSet.set ref = ref IntSet.empty

      fun incRef id =
        let val prev = Option.getOpt (IntMap.find (!refCounts, id), 0) in
          refCounts := IntMap.insert (!refCounts, id, prev + 1)
        end

      fun walk (active : IntSet.set, d : Da.datum) : unit =
        case d of
          Da.DLabelDef (id, body) =>
            walk (IntSet.add (active, id), body)
        | Da.DLabelRef id =>
            (incRef id;
             if IntSet.member (active, id) then
               cyclic := IntSet.add (!cyclic, id)
             else if not (IntSet.member (!expanded, id)) then
               (expanded := IntSet.add (!expanded, id);
                case IntMap.find (defs, id) of
                  SOME body => walk (IntSet.add (active, id), body)
                | NONE => ())
             else ())
        | Da.DPair (a, b) => (walk (active, a); walk (active, b))
        | Da.DVec v => Vector.app (fn x => walk (active, x)) v
        | _ => ()

      val () = walk (IntSet.empty, root)

      val needs =
        case mode of
          WriteSimple => IntSet.empty
        | WriteShared =>
            IntMap.foldli
              (fn (id, cnt, acc) =>
                if cnt >= 1 andalso IntMap.member (defs, id) then IntSet.add (acc, id)
                else acc)
              IntSet.empty
              (!refCounts)
        | Write => !cyclic
        | Display => !cyclic
    in
      {defs = defs, needsLabel = needs}
    end

  fun formatDatumFor (std : D.std) (mode : mode) (root : Da.datum) : string =
    let
      val buf = CharBuf.new 64
      val labeledGraph = hasLabels root
      val {defs, needsLabel} =
        if labeledGraph then analyzeGraph (mode, root)
        else {defs = IntMap.empty, needsLabel = IntSet.empty}

      val assigned : int IntMap.map ref = ref IntMap.empty
      val emitted : IntSet.set ref = ref IntSet.empty
      val nextLabel : int ref = ref 0

      fun unwrapTail (active : IntSet.set, d : Da.datum) : Da.datum =
        case d of
          Da.DLabelDef (id, body) =>
            if IntSet.member (needsLabel, id) then d
            else unwrapTail (active, body)
        | Da.DLabelRef id =>
            if IntSet.member (needsLabel, id) orelse IntSet.member (active, id) then d
            else
              (case IntMap.find (defs, id) of
                 SOME body => unwrapTail (IntSet.add (active, id), body)
               | NONE => d)
        | _ => d

      fun emitDatum (active : IntSet.set, d : Da.datum) : unit =
        case d of
          Da.DNull => CharBuf.pushString (buf, "()")
        | Da.DBool b => CharBuf.pushString (buf, if b then "#t" else "#f")
        | Da.DChar cp =>
            (case mode of
               Display => CharBuf.pushString (buf, Utf8.encode cp)
             | _ => CharBuf.pushString (buf, formatChar (std, cp)))
        | Da.DStr s =>
            (case mode of
               Display => CharBuf.pushString (buf, s)
             | _ => CharBuf.pushString (buf, formatString (std, s)))
        | Da.DSym s =>
            (case mode of
               Display => CharBuf.pushString (buf, s)
             | _ => CharBuf.pushString (buf, formatSymbol (std, s)))
        | Da.DNum n => CharBuf.pushString (buf, formatNum n)
        | Da.DBytevec bv =>
            let
              val prefix = if std = D.R6rs then "#vu8(" else "#u8("
              val n = Word8Vector.length bv
              fun loop i =
                if i >= n then ()
                else
                  (if i > 0 then CharBuf.pushChar (buf, #" ") else ();
                   CharBuf.pushString (buf, Int.toString (Word8.toInt (Word8Vector.sub (bv, i))));
                   loop (i + 1))
            in
              CharBuf.pushString (buf, prefix);
              loop 0;
              CharBuf.pushChar (buf, #")")
            end
        | Da.DVec v =>
            let
              val n = Vector.length v
              fun loop i =
                if i >= n then ()
                else
                  (if i > 0 then CharBuf.pushChar (buf, #" ") else ();
                   emitDatum (active, Vector.sub (v, i));
                   loop (i + 1))
            in
              CharBuf.pushString (buf, "#(");
              loop 0;
              CharBuf.pushChar (buf, #")")
            end
        | Da.DPair (a, b) =>
            let
              fun emitRest (act, tail) =
                case unwrapTail (act, tail) of
                  Da.DNull => ()
                | Da.DPair (car2, cdr2) =>
                    (CharBuf.pushChar (buf, #" ");
                     emitDatum (act, car2);
                     emitRest (act, cdr2))
                | other =>
                    (CharBuf.pushString (buf, " . ");
                     emitDatum (act, other))
            in
              CharBuf.pushChar (buf, #"(");
              emitDatum (active, a);
              emitRest (active, b);
              CharBuf.pushChar (buf, #")")
            end
        | Da.DLabelDef (id, body) =>
            if IntSet.member (needsLabel, id) then
              if IntSet.member (!emitted, id) then
                let val canon = Option.valOf (IntMap.find (!assigned, id)) in
                  CharBuf.pushChar (buf, #"#");
                  CharBuf.pushString (buf, Int.toString canon);
                  CharBuf.pushChar (buf, #"#")
                end
              else
                let
                  val canon = !nextLabel
                in
                  nextLabel := canon + 1;
                  assigned := IntMap.insert (!assigned, id, canon);
                  emitted := IntSet.add (!emitted, id);
                  CharBuf.pushChar (buf, #"#");
                  CharBuf.pushString (buf, Int.toString canon);
                  CharBuf.pushChar (buf, #"=");
                  emitDatum (IntSet.add (active, id), body)
                end
            else
              emitDatum (IntSet.add (active, id), body)
        | Da.DLabelRef id =>
            if IntSet.member (needsLabel, id) then
              if IntSet.member (!emitted, id) then
                let val canon = Option.valOf (IntMap.find (!assigned, id)) in
                  CharBuf.pushChar (buf, #"#");
                  CharBuf.pushString (buf, Int.toString canon);
                  CharBuf.pushChar (buf, #"#")
                end
              else
                (case IntMap.find (defs, id) of
                   SOME body => emitDatum (IntSet.add (active, id), body)
                 | NONE =>
                     (CharBuf.pushChar (buf, #"#");
                      CharBuf.pushString (buf, Int.toString id);
                      CharBuf.pushChar (buf, #"#")))
            else if IntSet.member (active, id) then
              CharBuf.pushString (buf, "#<cycle>")
            else
              (case IntMap.find (defs, id) of
                 SOME body => emitDatum (IntSet.add (active, id), body)
               | NONE =>
                   (CharBuf.pushChar (buf, #"#");
                    CharBuf.pushString (buf, Int.toString id);
                    CharBuf.pushChar (buf, #"#")))

      val () = emitDatum (IntSet.empty, root)
    in
      CharBuf.toString buf
    end

  fun formatDatum (mode : mode) (d : Da.datum) : string =
    formatDatumFor D.R7rsSmall mode d
end
