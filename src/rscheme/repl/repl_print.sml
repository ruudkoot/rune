(* Cycle-aware pretty printer for the rscheme interactive REPL
   (docs/plans/language/scheme.md, D13 and M26).

   Formats `ScmInterp.value` values using `ScmPrint` for exact Scheme
   lexical representation (`write` / `write-shared` `#n=`/`#n#` labels),
   `lib/pretty` for width-aware layout and depth/length truncation, and
   `ReplFront.paint` for semantic colorization, with R7RS/Guile-style
   multiple-value display and `$n` result binding. *)
structure ReplPrint =
struct
  structure D = ScmDialect
  structure Da = ScmDatum
  structure P = ScmPrint
  structure I = ScmInterp

  type print_opts = {
    shared : bool,
    maxDepth : int option,
    maxLength : int option
  }

  val defaultOpts : print_opts = {
    shared = false,
    maxDepth = SOME 16,
    maxLength = SOME 100
  }

  val sharedOpts : print_opts = {
    shared = true,
    maxDepth = NONE,
    maxLength = NONE
  }

  fun rvToLit (I.RInt z) = Da.LitExact (Da.ExInt z)
    | rvToLit (I.RRat q) =
        if Rational.isInt q then Da.LitExact (Da.ExInt (Rational.num q))
        else Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))
    | rvToLit (I.RFlo f) = Da.LitInexact f

  fun valueToDoc (std : D.std) (popts : print_opts) (v0 : I.value) : string Pretty.doc =
    let
      exception EScanMark of int * I.value
      val restores : (unit -> unit) list ref = ref []
      fun restoreAll () = List.app (fn f => f ()) (!restores)
      val nextId = ref 0
      val refCounts : int IntMap.map ref = ref IntMap.empty
      val cyclicIds : IntSet.set ref = ref IntSet.empty

      fun pairCar ca =
        case !ca of
          I.VOpaque (EScanMark (_, orig)) => orig
        | v => v

      fun pairId ca =
        case !ca of
          I.VOpaque (EScanMark (id, _)) => id
        | _ => ~1

      fun vecElem (arr, i) =
        if i = 0 then
          case Array.sub (arr, 0) of
            I.VOpaque (EScanMark (_, orig)) => orig
          | v => v
        else Array.sub (arr, i)

      fun vecIdOpt arr =
        if Array.length arr = 0 then NONE
        else
          case Array.sub (arr, 0) of
            I.VOpaque (EScanMark (id, _)) => SOME id
          | _ => NONE

      fun scan (stack : IntSet.set, v : I.value) : unit =
        case v of
          I.VPair (ca, cd, _) =>
            (case !ca of
               I.VOpaque (EScanMark (id, _)) =>
                 (refCounts := IntMap.insert (!refCounts, id,
                    Option.getOpt (IntMap.find (!refCounts, id), 1) + 1);
                  if IntSet.member (stack, id) then
                    cyclicIds := IntSet.add (!cyclicIds, id)
                  else ())
             | origCar =>
                 let
                   val id = !nextId
                   val () = nextId := id + 1
                   val () = refCounts := IntMap.insert (!refCounts, id, 1)
                   val () = ca := I.VOpaque (EScanMark (id, origCar))
                   val () = restores := (fn () => ca := origCar) :: !restores
                   val stack' = IntSet.add (stack, id)
                 in
                   scan (stack', origCar);
                   scan (stack', !cd)
                 end)
        | I.VVec (arr, _) =>
            let val n = Array.length arr in
              if n = 0 then ()
              else
                case Array.sub (arr, 0) of
                  I.VOpaque (EScanMark (id, _)) =>
                    (refCounts := IntMap.insert (!refCounts, id,
                       Option.getOpt (IntMap.find (!refCounts, id), 1) + 1);
                     if IntSet.member (stack, id) then
                       cyclicIds := IntSet.add (!cyclicIds, id)
                     else ())
                | orig0 =>
                    let
                      val id = !nextId
                      val () = nextId := id + 1
                      val () = refCounts := IntMap.insert (!refCounts, id, 1)
                      val () = Array.update (arr, 0, I.VOpaque (EScanMark (id, orig0)))
                      val () = restores := (fn () => Array.update (arr, 0, orig0)) :: !restores
                      val stack' = IntSet.add (stack, id)
                      fun scanRest i =
                        if i >= n then ()
                        else (scan (stack', Array.sub (arr, i)); scanRest (i + 1))
                    in
                      scan (stack', orig0);
                      scanRest 1
                    end
            end
        | _ => ()

      val emitted : int IntMap.map ref = ref IntMap.empty
      val nextLbl = ref 0

      fun isLabeled (id : int) : bool =
        if #shared popts then
          Option.getOpt (IntMap.find (!refCounts, id), 1) > 1
        else
          IntSet.member (!cyclicIds, id)

      fun fmtSimpleDatum d = P.formatDatumFor std P.Write d
      fun ann role s = Pretty.annotate (role, Pretty.text s)

      fun overLimit (SOME lim, k) = k >= lim
        | overLimit (NONE, _) = false

      fun docOf (depth : int, v : I.value) : string Pretty.doc =
        case v of
          I.VNull => ann "syn.punct" "()"
        | I.VBool b => ann "syn.constructor" (if b then "#t" else "#f")
        | I.VVoid => ann "repl.type" "#<void>"
        | I.VEof => ann "repl.type" "#<eof>"
        | I.VChar c => ann "syn.string" (fmtSimpleDatum (Da.DChar c))
        | I.VSym s => ann "syn.ident" (fmtSimpleDatum (Da.DSym s))
        | I.VStr (arr, _) =>
            ann "syn.string" (fmtSimpleDatum (Da.DStr (Utf8.implode (Array.foldr op:: [] arr))))
        | I.VInt z => ann "syn.number" (fmtSimpleDatum (Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt z)))))
        | I.VRat q =>
            let val lit =
              if Rational.isInt q then Da.LitExact (Da.ExInt (Rational.num q))
              else Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))
            in
              ann "syn.number" (fmtSimpleDatum (Da.DNum (Da.LitReal lit)))
            end
        | I.VFlo f => ann "syn.number" (fmtSimpleDatum (Da.DNum (Da.LitReal (Da.LitInexact f))))
        | I.VComp (re, im) =>
            ann "syn.number" (fmtSimpleDatum (Da.DNum (Da.LitComp (rvToLit re, rvToLit im))))
        | I.VBytes (arr, _) =>
            let val bv = Word8Vector.tabulate (Word8Array.length arr, fn i => Word8Array.sub (arr, i)) in
              ann "syn.number" (fmtSimpleDatum (Da.DBytevec bv))
            end
        | I.VPair (ca, cd, _) =>
            let val id = pairId ca in
              if isLabeled id then
                case IntMap.find (!emitted, id) of
                  SOME lbl => ann "syn.tyvar" ("#" ^ Int.toString lbl ^ "#")
                | NONE =>
                    let val lbl = !nextLbl in
                      nextLbl := lbl + 1;
                      emitted := IntMap.insert (!emitted, id, lbl);
                      Pretty.concat [
                        ann "syn.tyvar" ("#" ^ Int.toString lbl ^ "="),
                        emitPair (depth, ca, cd)
                      ]
                    end
              else emitPair (depth, ca, cd)
            end
        | I.VVec (arr, _) =>
            (case vecIdOpt arr of
               NONE => Pretty.sequence {opening = "#(", closing = ")", separator = ""} []
             | SOME id =>
                 if isLabeled id then
                   case IntMap.find (!emitted, id) of
                     SOME lbl => ann "syn.tyvar" ("#" ^ Int.toString lbl ^ "#")
                   | NONE =>
                       let val lbl = !nextLbl in
                         nextLbl := lbl + 1;
                         emitted := IntMap.insert (!emitted, id, lbl);
                         Pretty.concat [
                           ann "syn.tyvar" ("#" ^ Int.toString lbl ^ "="),
                           emitVec (depth, arr)
                         ]
                       end
                 else emitVec (depth, arr))
        | _ => ann "repl.type" (I.valueToString v)

      and emitPair (depth : int, ca : I.value ref, cd : I.value ref) : string Pretty.doc =
        if overLimit (#maxDepth popts, depth) then ann "faint" "(...)"
        else
          let
            fun collect (count : int, curCar : I.value, curCdr : I.value, acc : string Pretty.doc list) =
              if overLimit (#maxLength popts, count) then
                (List.rev (ann "faint" "..." :: acc), NONE)
              else
                let val carDoc = docOf (depth + 1, curCar) in
                  case curCdr of
                    I.VNull => (List.rev (carDoc :: acc), NONE)
                  | I.VPair (ca2, cd2, _) =>
                      let val id2 = pairId ca2 in
                        if isLabeled id2 then
                          (List.rev (carDoc :: acc), SOME (docOf (depth + 1, curCdr)))
                        else
                          collect (count + 1, pairCar ca2, !cd2, carDoc :: acc)
                      end
                  | other => (List.rev (carDoc :: acc), SOME (docOf (depth + 1, other)))
                end
            val (elems, tailOpt) = collect (0, pairCar ca, !cd, [])
          in
            case tailOpt of
              NONE => Pretty.sequence {opening = "(", closing = ")", separator = ""} elems
            | SOME tailDoc =>
                let
                  fun joinItems [] = []
                    | joinItems [d] = [d]
                    | joinItems (d :: rest) = d :: Pretty.line :: joinItems rest
                in
                  Pretty.group (Pretty.align (Pretty.concat [
                    ann "syn.punct" "(",
                    Pretty.nest 1 (Pretty.concat (
                      joinItems elems @ [Pretty.line, ann "syn.punct" ".", Pretty.text " ", tailDoc]
                    )),
                    ann "syn.punct" ")"
                  ]))
                end
          end

      and emitVec (depth : int, arr : I.value array) : string Pretty.doc =
        if overLimit (#maxDepth popts, depth) then ann "faint" "#(...)"
        else
          let
            val n = Array.length arr
            fun gather (i, acc) =
              if i >= n then List.rev acc
              else if overLimit (#maxLength popts, i) then List.rev (ann "faint" "..." :: acc)
              else gather (i + 1, docOf (depth + 1, vecElem (arr, i)) :: acc)
            val elems = gather (0, [])
          in
            Pretty.sequence {opening = "#(", closing = ")", separator = ""} elems
          end
    in
      ((scan (IntSet.empty, v0); docOf (0, v0)) before restoreAll ())
      handle e => (restoreAll (); raise e)
    end

  fun renderDoc (d : string Pretty.doc) : string =
    let
      val w = ReplFront.width 80
      val stack : string list ref = ref []
    in
      if not (Option.isSome (!ReplFront.theme)) then Pretty.render w d
      else
        let
          fun piece (Pretty.Text s) =
                (case !stack of
                   role :: _ => ReplFront.paint role s
                 | [] => s)
            | piece (Pretty.Newline indent) = "\n" ^ CharVector.tabulate (indent, fn _ => #" ")
            | piece (Pretty.Begin role) = (stack := role :: !stack; "")
            | piece Pretty.End = (case !stack of _ :: r => stack := r | [] => (); "")
        in
          String.concat (List.map piece (Pretty.layout w d))
        end
    end

  fun formatValueWith (sess : ReplSession.session, popts : print_opts, v : I.value) : string =
    renderDoc (valueToDoc (ReplSession.currentStd sess) popts v)

  fun formatValue (sess : ReplSession.session, v : I.value) : string =
    formatValueWith (sess, defaultOpts, v)

  fun printResult (sess : ReplSession.session, v : I.value, suppressPrefix : bool) : unit =
    let
      fun printOne (x : I.value) : unit =
        let
          val id = ReplSession.recordResult (sess, x)
          val txt = formatValue (sess, x)
        in
          if suppressPrefix then
            ReplFront.out (txt ^ "\n")
          else
            ReplFront.out (ReplFront.paint "repl.name" ("$" ^ Int.toString id) ^ " = " ^ txt ^ "\n")
        end
    in
      case v of
        I.VVoid => ()
      | I.VMulti vec =>
          let val n = Vector.length vec in
            if n = 0 then ()
            else if n = 1 then
              (case Vector.sub (vec, 0) of
                 I.VVoid => ()
               | x => printOne x)
            else
              Vector.app printOne vec
          end
      | _ => printOne v
    end
end
