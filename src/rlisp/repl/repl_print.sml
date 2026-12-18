(* Cycle-aware pretty printer for the rlisp interactive REPL
   (docs/plans/language/lisp.md, D12, D13, and M29).

   Formats `ClInterp.value` objects respecting `*package*`, `*print-pretty*`,
   `*print-circle*`, `*print-length*`, `*print-level*`, `*print-base*`,
   `*print-radix*`, `*print-case*`, `*print-escape*`, `*print-array*`,
   `*print-gensym*`, `*print-readably*`, and `*print-right-margin*`, delegating
   CLOS/opaque objects to `WRITE-TO-STRING` when available, laying out via
   `lib/pretty`, colorizing via `ReplFront.paint`, and printing all returned
   values from `multiple-value-list` on separate lines. *)
structure ReplPrint =
struct
  structure P = ClPrint
  structure R = ClReader
  structure Rt = ClReadtable
  structure Pkg = ClPackage
  structure C = ClCore
  structure I = ClInterp
  structure U = ClUnits

  val inPrintCall : bool ref = ref false

  type printer_settings = {
    pretty : bool,
    rightMargin : int option,
    cfg : P.config
  }

  fun clSym (name : string) : C.sym_ref =
    {pkg = SOME "COMMON-LISP", name = name}

  fun specialVal (vm : I.vm, name : string) : I.value option =
    I.getSpecial (vm, clSym name)

  fun boolSpecial (vm : I.vm, name : string, default : bool) : bool =
    case specialVal (vm, name) of
      NONE => default
    | SOME I.VNil => false
    | SOME _ => true

  fun optIntSpecial (vm : I.vm, name : string, default : int option) : int option =
    case specialVal (vm, name) of
      NONE => default
    | SOME I.VNil => NONE
    | SOME (I.VFix z) =>
        (let val n = IntInf.toInt z in
           if n >= 0 then SOME n else default
         end handle Overflow => default)
    | SOME _ => default

  fun intSpecial (vm : I.vm, name : string, lo : int, hi : int, default : int) : int =
    case specialVal (vm, name) of
      SOME (I.VFix z) =>
        (let val n = IntInf.toInt z in
           if n >= lo andalso n <= hi then n else default
         end handle Overflow => default)
    | _ => default

  fun printCaseSpecial (vm : I.vm) : P.print_case =
    case specialVal (vm, "*PRINT-CASE*") of
      SOME (I.VSym {name = "DOWNCASE", ...}) => P.CaseDowncase
    | SOME (I.VSym {name = "CAPITALIZE", ...}) => P.CaseCapitalize
    | _ => P.CaseUpcase

  fun readPrinterSettings (sess : ReplSession.session, escapeOverride : bool option) : printer_settings =
    let
      val vm = ReplSession.currentVm sess
      val rCfg = ReplSession.readerConfig sess
      val reg = ReplSession.pkgRegistry sess
      val curPkg = ReplSession.currentPackage sess
      val esc =
        case escapeOverride of
          SOME b => b
        | NONE => boolSpecial (vm, "*PRINT-ESCAPE*", true)
      val cfg : P.config = {
        escape = esc,
        readably = boolSpecial (vm, "*PRINT-READABLY*", false),
        printCase = printCaseSpecial vm,
        printBase = intSpecial (vm, "*PRINT-BASE*", 2, 36, 10),
        radix = boolSpecial (vm, "*PRINT-RADIX*", false),
        circle = boolSpecial (vm, "*PRINT-CIRCLE*", false),
        level = optIntSpecial (vm, "*PRINT-LEVEL*", NONE),
        length = optIntSpecial (vm, "*PRINT-LENGTH*", NONE),
        array = boolSpecial (vm, "*PRINT-ARRAY*", true),
        gensym = boolSpecial (vm, "*PRINT-GENSYM*", true),
        pkgReg = SOME reg,
        currentPkg = SOME curPkg,
        readtableCase = Rt.readtableCase (!(#readtable rCfg)),
        defaultFloatFormat = !(#defaultFloatFormat rCfg)
      }
    in
      {
        pretty = boolSpecial (vm, "*PRINT-PRETTY*", true),
        rightMargin = optIntSpecial (vm, "*PRINT-RIGHT-MARGIN*", NONE),
        cfg = cfg
      }
    end

  fun realValToLit (rv : I.real_val) : R.num_lit =
    case rv of
      I.RInt z => R.NumInt z
    | I.RRat q => R.NumRat (Rational.num q, Rational.den q)
    | I.RSFlo r => R.NumSFloat r
    | I.RDFlo r => R.NumDFloat r

  fun resolveInterpSym (reg : Pkg.registry, curPkg : Pkg.package,
                        pkgOpt : string option, name : string, uninterned : bool) : ClSym.sym =
    if uninterned then ClSym.makeSymbol name
    else
      case pkgOpt of
        NONE => ClSym.makeSymbol name
      | SOME pn =>
          case Pkg.findPackageIn (reg, curPkg, pn) of
            SOME p =>
              (case Pkg.findSymbol (name, p) of
                 SOME (s, _) => s
               | NONE => #1 (Pkg.intern (reg, name, p)))
          | NONE => ClSym.makeSymbol name

  fun tryLispWriteToString (sess : ReplSession.session, escape : bool, v : I.value) : string option =
    if !inPrintCall then NONE
    else
      let
        val vm = ReplSession.currentVm sess
        val fnName = if escape then "PRIN1-TO-STRING" else "PRINC-TO-STRING"
      in
        case I.getFun (vm, C.FunSym (clSym fnName)) of
          NONE => NONE
        | SOME fnVal =>
            let
              val () = inPrintCall := true
              val res =
                (I.apply (vm, fnVal, [v]) before inPrintCall := false)
                handle e => (inPrintCall := false; raise e)
            in
              case res of
                I.Done (I.VStr (arr, _) :: _) =>
                  SOME (Utf8.implode (Array.foldr op:: [] arr))
              | _ => NONE
            end
            handle _ => (inPrintCall := false; NONE)
      end

  fun valueToDoc (sess : ReplSession.session) (ps : printer_settings) (v0 : I.value) : string Pretty.doc =
    let
      val pCfg = #cfg ps
      val reg = ReplSession.pkgRegistry sess
      val curPkg = ReplSession.currentPackage sess

      datatype ptr_key =
          ConsPtr of I.value ref
        | VecPtr of I.value array
        | ArrPtr of I.value array

      fun ptrEq (ConsPtr a, ConsPtr b) = a = b
        | ptrEq (VecPtr a, VecPtr b) = a = b
        | ptrEq (ArrPtr a, ArrPtr b) = a = b
        | ptrEq _ = false

      val seen : (ptr_key * int) list ref = ref []
      val nextId = ref 0
      val refCounts : int IntMap.map ref = ref IntMap.empty
      val cyclicIds : IntSet.set ref = ref IntSet.empty

      fun findPtr k =
        case List.find (fn (pk, _) => ptrEq (pk, k)) (!seen) of
          SOME (_, id) => SOME id
        | NONE => NONE

      fun scan (stack : IntSet.set, v : I.value) : unit =
        case v of
          I.VCons {car, cdr, ...} =>
            let val k = ConsPtr car in
              case findPtr k of
                SOME id =>
                  (refCounts := IntMap.insert (!refCounts, id,
                     Option.getOpt (IntMap.find (!refCounts, id), 1) + 1);
                   if IntSet.member (stack, id) then
                     cyclicIds := IntSet.add (!cyclicIds, id)
                   else ())
              | NONE =>
                  let
                    val id = !nextId
                    val () = nextId := id + 1
                    val () = seen := (k, id) :: !seen
                    val () = refCounts := IntMap.insert (!refCounts, id, 1)
                    val stack' = IntSet.add (stack, id)
                  in
                    scan (stack', !car);
                    scan (stack', !cdr)
                  end
            end
        | I.VVec {elems, ...} =>
            let val k = VecPtr elems in
              case findPtr k of
                SOME id =>
                  (refCounts := IntMap.insert (!refCounts, id,
                     Option.getOpt (IntMap.find (!refCounts, id), 1) + 1);
                   if IntSet.member (stack, id) then
                     cyclicIds := IntSet.add (!cyclicIds, id)
                   else ())
              | NONE =>
                  let
                    val id = !nextId
                    val () = nextId := id + 1
                    val () = seen := (k, id) :: !seen
                    val () = refCounts := IntMap.insert (!refCounts, id, 1)
                    val stack' = IntSet.add (stack, id)
                  in
                    Array.app (fn x => scan (stack', x)) elems
                  end
            end
        | I.VArray {dims, data, fillPtr, ...} =>
            let val k = ArrPtr data in
              case findPtr k of
                SOME id =>
                  (refCounts := IntMap.insert (!refCounts, id,
                     Option.getOpt (IntMap.find (!refCounts, id), 1) + 1);
                   if IntSet.member (stack, id) then
                     cyclicIds := IntSet.add (!cyclicIds, id)
                   else ())
              | NONE =>
                  let
                    val id = !nextId
                    val () = nextId := id + 1
                    val () = seen := (k, id) :: !seen
                    val () = refCounts := IntMap.insert (!refCounts, id, 1)
                    val stack' = IntSet.add (stack, id)
                    val len =
                      if List.length dims = 1 then
                        case !fillPtr of
                          SOME n => Int.max (0, Int.min (n, Array.length data))
                        | NONE => Array.length data
                      else 0
                    fun scanSlice i =
                      if i >= len then ()
                      else (scan (stack', Array.sub (data, i)); scanSlice (i + 1))
                  in
                    if #array pCfg then scanSlice 0 else ()
                  end
            end
        | _ => ()

      val () = scan (IntSet.empty, v0)
      val emitted : int IntMap.map ref = ref IntMap.empty
      val nextLbl = ref 1

      fun isLabeled (id : int) : bool =
        if #circle pCfg then
          Option.getOpt (IntMap.find (!refCounts, id), 1) > 1
        else
          IntSet.member (!cyclicIds, id)

      fun ann role s = Pretty.annotate (role, Pretty.text s)

      fun overLimit (SOME lim, k) = k >= lim
        | overLimit (NONE, _) = false

      fun emitLabeled (id : int, emitBody : unit -> string Pretty.doc) : string Pretty.doc =
        if isLabeled id then
          case IntMap.find (!emitted, id) of
            SOME lbl => ann "syn.tyvar" ("#" ^ Int.toString lbl ^ "#")
          | NONE =>
              let val lbl = !nextLbl in
                nextLbl := lbl + 1;
                emitted := IntMap.insert (!emitted, id, lbl);
                Pretty.concat [
                  ann "syn.tyvar" ("#" ^ Int.toString lbl ^ "="),
                  emitBody ()
                ]
              end
        else emitBody ()

      fun docOf (depth : int, v : I.value) : string Pretty.doc =
        case v of
          I.VNil => ann "syn.constructor" (P.formatSym pCfg ClSym.nilSym)
        | I.VT => ann "syn.constructor" (P.formatSym pCfg ClSym.tSym)
        | I.VFix z => ann "syn.number" (P.formatNum pCfg (R.NumInt z))
        | I.VRat q =>
            ann "syn.number" (P.formatNum pCfg (R.NumRat (Rational.num q, Rational.den q)))
        | I.VSFloat f => ann "syn.number" (P.formatNum pCfg (R.NumSFloat f))
        | I.VDFloat f => ann "syn.number" (P.formatNum pCfg (R.NumDFloat f))
        | I.VComp (re, im) =>
            ann "syn.number" (P.formatNum pCfg (R.NumComp (realValToLit re, realValToLit im)))
        | I.VChar cp =>
            ann "syn.string" (P.writeToString pCfg (R.DAtom (R.AChar cp)))
        | I.VSym {pkg, name, uninterned, ...} =>
            let
              val sym = resolveInterpSym (reg, curPkg, pkg, name, uninterned)
              val role =
                if pkg = SOME "KEYWORD" then "syn.type"
                else "syn.ident"
            in
              ann role (P.formatSym pCfg sym)
            end
        | I.VStr (arr, _) =>
            let val s = Utf8.implode (Array.foldr op:: [] arr) in
              ann "syn.string" (P.writeToString pCfg (R.DStr s))
            end
        | I.VBitVec {bits, ...} =>
            let val bv = Vector.tabulate (Array.length bits, fn i => Array.sub (bits, i)) in
              ann "syn.number" (P.writeToString pCfg (R.DBitVec bv))
            end
        | I.VPath s =>
            ann "syn.string" (P.writeToString pCfg (R.DPath s))
        | I.VCons {car, cdr, ...} =>
            let val id = Option.valOf (findPtr (ConsPtr car)) in
              if isLabeled id then
                case IntMap.find (!emitted, id) of
                  SOME lbl => ann "syn.tyvar" ("#" ^ Int.toString lbl ^ "#")
                | NONE =>
                    let val lbl = !nextLbl in
                      nextLbl := lbl + 1;
                      emitted := IntMap.insert (!emitted, id, lbl);
                      Pretty.concat [
                        ann "syn.tyvar" ("#" ^ Int.toString lbl ^ "="),
                        emitCons (depth, car, cdr)
                      ]
                    end
              else emitCons (depth, car, cdr)
            end
        | I.VVec {elems, ...} =>
            if not (#array pCfg) then
              ann "repl.type" ("#<(SIMPLE-VECTOR " ^ Int.toString (Array.length elems) ^ ")>")
            else
              emitLabeled (Option.valOf (findPtr (VecPtr elems)), fn () => emitVec (depth, elems))
        | I.VArray {dims, data, fillPtr, ...} =>
            if not (#array pCfg) then
              ann "repl.type" "#<ARRAY>"
            else if List.length dims = 1 then
              let
                val len = case !fillPtr of SOME n => n | NONE => Array.length data
                val sub = Array.tabulate (len, fn i => Array.sub (data, i))
              in
                emitLabeled (Option.valOf (findPtr (ArrPtr data)), fn () => emitVec (depth, sub))
              end
            else
              ann "repl.type" ("#<ARRAY (" ^ String.concatWith " " (List.map Int.toString dims) ^ ")>")
        | I.VHashTab {test, entries, ...} =>
            ann "repl.type"
              ("#<HASH-TABLE :TEST " ^ test ^ " :COUNT " ^ Int.toString (List.length (!entries)) ^ ">")
        | I.VFun (I.FClosure {name = SOME nm, ...}) =>
            ann "repl.type" ("#<FUNCTION " ^ C.funNameToString nm ^ ">")
        | I.VFun (I.FClosure _) => ann "repl.type" "#<FUNCTION (LAMBDA)>"
        | I.VFun (I.FPrim nm) => ann "repl.type" ("#<FUNCTION " ^ nm ^ ">")
        | I.VCondition {condType, message, ...} =>
            if not (#escape pCfg) andalso message <> "" then
              ann "repl.exception" message
            else if message = "" then
              ann "repl.exception" ("#<" ^ C.symRefToString condType ^ ">")
            else
              ann "repl.exception" ("#<" ^ C.symRefToString condType ^ " \"" ^ String.toString message ^ "\">")
        | I.VOpaque _ =>
            (case tryLispWriteToString (sess, #escape pCfg, v) of
               SOME s => ann "repl.type" s
             | NONE => ann "repl.type" (U.formatInterpSimple v))

      and emitCons (depth : int, ca : I.value ref, cd : I.value ref) : string Pretty.doc =
        if overLimit (#level pCfg, depth) then ann "faint" "#"
        else
          let
            fun collect (count : int, curCar : I.value, curCdr : I.value, acc : string Pretty.doc list) =
              if overLimit (#length pCfg, count) then
                (List.rev (ann "faint" "..." :: acc), NONE)
              else
                let val carDoc = docOf (depth + 1, curCar) in
                  case curCdr of
                    I.VNil => (List.rev (carDoc :: acc), NONE)
                  | I.VCons {car = ca2, cdr = cd2, ...} =>
                      let val id2 = Option.valOf (findPtr (ConsPtr ca2)) in
                        if isLabeled id2 then
                          (List.rev (carDoc :: acc), SOME (docOf (depth + 1, curCdr)))
                        else
                          collect (count + 1, !ca2, !cd2, carDoc :: acc)
                      end
                  | other => (List.rev (carDoc :: acc), SOME (docOf (depth + 1, other)))
                end
            val (elems, tailOpt) = collect (0, !ca, !cd, [])
            fun joinItems [] = []
              | joinItems [d] = [d]
              | joinItems (d :: rest) = d :: Pretty.line :: joinItems rest
          in
            case tailOpt of
              NONE =>
                Pretty.group (Pretty.align (Pretty.concat [
                  ann "syn.punct" "(",
                  Pretty.nest 1 (Pretty.concat (joinItems elems)),
                  ann "syn.punct" ")"
                ]))
            | SOME tailDoc =>
                Pretty.group (Pretty.align (Pretty.concat [
                  ann "syn.punct" "(",
                  Pretty.nest 1 (Pretty.concat (
                    joinItems elems @ [Pretty.line, ann "syn.punct" ".", Pretty.text " ", tailDoc]
                  )),
                  ann "syn.punct" ")"
                ]))
          end

      and emitVec (depth : int, arr : I.value array) : string Pretty.doc =
        if overLimit (#level pCfg, depth) then ann "faint" "#"
        else
          let
            val n = Array.length arr
            fun gather (i, acc) =
              if i >= n then List.rev acc
              else if overLimit (#length pCfg, i) then List.rev (ann "faint" "..." :: acc)
              else gather (i + 1, docOf (depth + 1, Array.sub (arr, i)) :: acc)
            val elems = gather (0, [])
            fun joinItems [] = []
              | joinItems [d] = [d]
              | joinItems (d :: rest) = d :: Pretty.line :: joinItems rest
          in
            Pretty.group (Pretty.align (Pretty.concat [
              ann "syn.punct" "#(",
              Pretty.nest 2 (Pretty.concat (joinItems elems)),
              ann "syn.punct" ")"
            ]))
          end
    in
      docOf (0, v0)
    end

  fun renderDoc (ps : printer_settings, d : string Pretty.doc) : string =
    let
      val w = Option.getOpt (#rightMargin ps, ReplFront.width ())
      val stack : string list ref = ref []
      val pieces =
        if #pretty ps then Pretty.layout w d
        else Pretty.layout 1000000 d
    in
      if ReplFront.isBasic () then
        String.concat (List.mapPartial (fn
            Pretty.Text s => SOME s
          | Pretty.Newline indent => SOME ("\n" ^ CharVector.tabulate (indent, fn _ => #" "))
          | Pretty.Begin _ => NONE
          | Pretty.End => NONE) pieces)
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
          String.concat (List.map piece pieces)
        end
    end

  fun formatValueWith (sess : ReplSession.session, escapeOverride : bool option, v : I.value) : string =
    let val ps = readPrinterSettings (sess, escapeOverride) in
      renderDoc (ps, valueToDoc sess ps v)
    end

  fun formatValue (sess : ReplSession.session, v : I.value) : string =
    formatValueWith (sess, NONE, v)

  fun formatValuePrinc (sess : ReplSession.session, v : I.value) : string =
    formatValueWith (sess, SOME false, v)

  fun printValues (sess : ReplSession.session, vs : I.value list) : unit =
    List.app (fn v => ReplFront.out (formatValue (sess, v) ^ "\n")) vs

  fun conditionTypeName (sess : ReplSession.session, cond : I.value) : string =
    case cond of
      I.VCondition {condType, ...} => C.symRefToString condType
    | I.VOpaque _ =>
        (case tryLispWriteToString (sess, true, cond) of
           SOME s => s
         | NONE => "CONDITION")
    | _ => formatValue (sess, cond)

  fun formatConditionReport (sess : ReplSession.session, cond : I.value) : string =
    case cond of
      I.VCondition {condType, message, ...} =>
        if message = "" then C.symRefToString condType
        else message
    | I.VOpaque _ =>
        (case tryLispWriteToString (sess, false, cond) of
           SOME s => s
         | NONE => U.formatInterpSimple cond)
    | _ => formatValuePrinc (sess, cond)
end
