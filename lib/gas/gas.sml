(* The assembler (gas_sig.sml), from E14's prototype. A line is tokenised,
   its labels defined, and its directive or instruction applied to the
   current section, an `X64Buffer`. A symbol named in a section is a label
   of that section's buffer, bound where the symbol is defined there; a jump
   to one the buffer relaxes, and its references it resolves when GNU as
   would (a PC-relative reference to a local symbol of the same section).
   What is left, and the data that name symbols, become relocations by GNU
   as's rules, and `BinfmtElf.encodeRelocatable` writes the object.

   Implements: GAS *)
structure Gas :> GAS =
struct
  structure X = X64
  structure B = X64Buffer
  structure E = BinfmtElf

  exception Error of string

  type stats = {lines : int, instructions : int, shortBranches : int, longBranches : int, relaxPasses : int,
                relocations : int, textBytes : int}

  val zero = IntInf.fromInt 0

  (* ---------------------------------------------------------------- tokens *)
  datatype tok = TId of string | TStr of string | TNum of IntInf.int | TReg of string | TP of char

  fun isIdStart c = Char.isAlpha c orelse c = #"_" orelse c = #"."
  fun isIdChar c = Char.isAlphaNum c orelse c = #"_" orelse c = #"." orelse c = #"$"

  fun digitVal c =
    if Char.isDigit c then ord c - ord #"0"
    else if c >= #"a" andalso c <= #"f" then ord c - ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then ord c - ord #"A" + 10
    else 99

  fun tokenize (s : string) : tok list =
    let
      val n = String.size s
      fun sub i = String.sub (s, i)
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let val c = sub i
          in
            if c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n" then go (i + 1, acc)
            else if c = #"#" then List.rev acc
            else if c = #"\"" then
              let
                val b : char list ref = ref []
                fun str j =
                  if j >= n then raise Error "unterminated string"
                  else
                    let val d = sub j
                    in
                      if d = #"\"" then j + 1
                      else if d = #"\\" andalso j + 1 < n then
                        let val e = sub (j + 1)
                        in
                          case e of
                            #"n" => ((b := #"\n" :: !b); str (j + 2))
                          | #"t" => ((b := #"\t" :: !b); str (j + 2))
                          | #"r" => ((b := #"\r" :: !b); str (j + 2))
                          | #"\\" => ((b := #"\\" :: !b); str (j + 2))
                          | #"\"" => ((b := #"\"" :: !b); str (j + 2))
                          | _ =>
                              if Char.isDigit e then
                                (* up to three octal digits *)
                                let
                                  fun oct (k, v, m) =
                                    if m < 3 andalso k < n andalso sub k >= #"0" andalso sub k <= #"7"
                                    then oct (k + 1, v * 8 + digitVal (sub k), m + 1) else (k, v)
                                  val (k, v) = oct (j + 1, 0, 0)
                                in (b := Char.chr (v mod 256) :: !b); str k end
                              else ((b := e :: !b); str (j + 2))
                        end
                      else ((b := d :: !b); str (j + 1))
                    end
                val j = str (i + 1)
              in go (j, TStr (String.implode (List.rev (!b))) :: acc) end
            else if c = #"%" then
              let fun e j = if j < n andalso Char.isAlphaNum (sub j) then e (j + 1) else j
                  val j = e (i + 1)
              in go (j, TReg (String.substring (s, i + 1, j - i - 1)) :: acc) end
            else if Char.isDigit c then
              let
                val (base, start) =
                  if c = #"0" andalso i + 1 < n andalso (sub (i + 1) = #"x" orelse sub (i + 1) = #"X") then (16, i + 2)
                  else if c = #"0" andalso i + 1 < n andalso (sub (i + 1) = #"b" orelse sub (i + 1) = #"B") then (2, i + 2)
                  else if c = #"0" andalso i + 1 < n andalso Char.isDigit (sub (i + 1)) then (8, i + 1)
                  else (10, i)
                (* in an int while it is small, then in an IntInf.int *)
                fun numBig (j, v) =
                  if j < n andalso digitVal (sub j) < base
                  then numBig (j + 1, IntInf.+ (IntInf.* (v, IntInf.fromInt base), IntInf.fromInt (digitVal (sub j))))
                  else (j, v)
                fun num (j, v) =
                  if j < n andalso digitVal (sub j) < base then
                    if v < 4194304 then num (j + 1, v * base + digitVal (sub j)) else numBig (j, IntInf.fromInt v)
                  else (j, IntInf.fromInt v)
                val (j, v) = num (start, 0)
              in go (j, TNum v :: acc) end
            else if isIdStart c then
              let fun e j = if j < n andalso isIdChar (sub j) then e (j + 1) else j
                  val j = e (i + 1)
              in go (j, TId (String.substring (s, i, j - i)) :: acc) end
            else go (i + 1, TP c :: acc)
          end
    in go (0, []) end

  (* split at commas outside parentheses *)
  fun splitCommas (ts : tok list) : tok list list =
    let
      fun go ([], depth, cur, acc) = List.rev (List.rev cur :: acc)
        | go (TP #"," :: r, 0, cur, acc) = go (r, 0, [], List.rev cur :: acc)
        | go ((t as TP #"(") :: r, d, cur, acc) = go (r, d + 1, t :: cur, acc)
        | go ((t as TP #")") :: r, d, cur, acc) = go (r, d - 1, t :: cur, acc)
        | go (t :: r, d, cur, acc) = go (r, d, t :: cur, acc)
    in case ts of [] => [] | _ => go (ts, 0, [], []) end

  (* ------------------------------------------------------------ the state *)
  (* a symbol is undefined, a label of a section's buffer, or a constant *)
  datatype def = Undefined | Label of {sec : int, label : int} | Const of IntInf.int

  type symrec = {name : string, def : def ref, global : bool ref, weak : bool ref, typ : E.sym_type ref,
                 size : (int * int) option ref, (* .size sym, .-sym: the end, a label of a section *)
                 sizeConst : IntInf.int option ref, used : bool ref}

  (* a data field of `size` bytes at the label `at`: const + the sum of the terms *)
  type datafix = {at : int, size : int, const : IntInf.int, terms : (int * string) list}

  type section = {name : string, index : int, shType : Word32.word, flags : int, buf : B.t, code : bool,
                  labels : int StringTable.table, names : string list ref, nlabels : int ref,
                  datafixes : datafix list ref}

  (* SHF_* *)
  val shfWrite = 0x1 val shfAlloc = 0x2 val shfExec = 0x4 val shfMerge = 0x10 val shfStrings = 0x20
  val shfTls = 0x400

  (* ------------------------------------------------------- the assembler *)
  fun run {path, includes, observe : (X.instr -> unit) option} =
    let
      val symtab : symrec StringTable.table = StringTable.new 4096
      val symOrder : symrec list ref = ref []
      fun sym name =
        case StringTable.find (symtab, name) of
          SOME r => r
        | NONE =>
            let val r = {name = name, def = ref Undefined, global = ref false, weak = ref false, typ = ref E.SttNotype,
                         size = ref NONE, sizeConst = ref NONE, used = ref false}
            in StringTable.insert (symtab, name, r); symOrder := r :: !symOrder; r end

      val sections : section list ref = ref []     (* newest first *)
      val nsections = ref 0
      fun findSection name = List.find (fn (s : section) => #name s = name) (!sections)
      fun newSection (name, shType, flags) =
        let
          val s = {name = name, index = !nsections, shType = shType, flags = flags, buf = B.new (),
                   code = Word.andb (Word.fromInt flags, Word.fromInt shfExec) <> 0w0,
                   labels = StringTable.new 64, names = ref [], nlabels = ref 0, datafixes = ref []}
        in sections := s :: !sections; nsections := !nsections + 1; s end
      fun defaultFlags name =
        if name = ".text" orelse String.isPrefix ".text." name then (E.shtProgbits, shfAlloc + shfExec)
        else if name = ".data" orelse String.isPrefix ".data." name then (E.shtProgbits, shfAlloc + shfWrite)
        else if name = ".bss" orelse String.isPrefix ".bss." name then (E.shtNobits, shfAlloc + shfWrite)
        else if name = ".rodata" orelse String.isPrefix ".rodata." name then (E.shtProgbits, shfAlloc)
        else (E.shtProgbits, 0)
      fun section (name, given) =
        case findSection name of
          SOME s => s
        | NONE =>
            let val (t, f) = case given of SOME tf => tf | NONE => defaultFlags name
            in newSection (name, t, f) end
      val cur = ref (section (".text", NONE))

      val lineNo = ref 0
      val fileName = ref path
      val nlines = ref 0
      val ninstrs = ref 0
      fun err msg = raise Error (!fileName ^ ":" ^ Int.toString (!lineNo) ^ ": " ^ msg)

      (* the labels of a section's buffer, each with its symbol's name ("" for a place) *)
      fun newLabel (s : section, name) =
        let val l = B.newLabel (#buf s)
        in #names s := name :: !(#names s); #nlabels s := !(#nlabels s) + 1; l end
      fun labelFor (s : section, name) =
        case StringTable.find (#labels s, name) of
          SOME l => l
        | NONE => let val l = newLabel (s, name) in StringTable.insert (#labels s, name, l); l end
      fun here () = let val s = !cur val l = newLabel (s, "") in B.bind (#buf s, l); l end

      fun defineLabel name =
        let val r = sym name
            val s = !cur
        in
          case !(#def r) of
            Undefined =>
              let val l = labelFor (s, name)
              in B.bind (#buf s, l); #def r := Label {sec = #index s, label = l} end
          | _ => err ("symbol " ^ name ^ " is already defined")
        end
      val dots = ref 0
      fun dot () =
        let val name = ".L.dot" ^ Int.toString (!dots)
        in dots := !dots + 1; defineLabel name; name end

      (* ---- expressions: const + sum of coef * symbol ---- *)
      fun expr (ts : tok list) : {const : IntInf.int, terms : (int * string) list, md : X.modifier} * tok list =
        let
          fun signed (sign, n) = if sign < 0 then IntInf.~ n else n
          fun term (sign, ts) =
            case ts of
              TNum n :: r => ((signed (sign, n), [], X.Plain), r)
            | TP #"-" :: r => term (~ sign, r)
            | TP #"+" :: r => term (sign, r)
            | TId "." :: r => ((zero, [(sign, dot ())], X.Plain), r)
            | TId name :: TP #"@" :: TId m :: r => ((zero, [(sign, name)], modifier m), r)
            | TStr name :: TP #"@" :: TId m :: r => ((zero, [(sign, name)], modifier m), r)
            | TId name :: r => ((zero, [(sign, name)], X.Plain), r)
            | TStr name :: r => ((zero, [(sign, name)], X.Plain), r)
            | _ => err "expression expected"
          and modifier m =
            case m of
              "PLT" => X.AtPlt | "GOTPCREL" => X.AtGotPcRel | "tpoff" => X.AtTpOff | "TPOFF" => X.AtTpOff
            | "gottpoff" => X.AtGotTpOff | "GOTTPOFF" => X.AtGotTpOff | _ => err ("unknown modifier @" ^ m)
          fun more (c, terms, md, ts) =
            case ts of
              TP #"+" :: r =>
                let val ((c', t', m'), r') = term (1, r) in more (IntInf.+ (c, c'), terms @ t', pick (md, m'), r') end
            | TP #"-" :: r =>
                let val ((c', t', m'), r') = term (~1, r) in more (IntInf.+ (c, c'), terms @ t', pick (md, m'), r') end
            | _ => ({const = c, terms = terms, md = md}, ts)
          and pick (X.Plain, m) = m | pick (m, _) = m
          val ((c, t, m), r) = term (1, ts)
        in more (c, t, m, r) end

      (* constants substituted *)
      fun simplify {const, terms, md} =
        List.foldl (fn ((coef, name), {const, terms, md}) =>
                      case !(#def (sym name)) of
                        Const v => {const = IntInf.+ (const, IntInf.* (IntInf.fromInt coef, v)), terms = terms, md = md}
                      | _ => {const = const, terms = terms @ [(coef, name)], md = md})
                   {const = const, terms = [], md = md} terms

      (* A symbol in an instruction: a plain one is a label of this section,
         so that the buffer relaxes a jump to it and resolves what it can *)
      fun valueOf e : X.value =
        case simplify e of
          {const, terms = [], ...} => X.Int const
        | {const, terms = [(1, name)], md} =>
            (#used (sym name) := true;
             case md of
               X.Plain => X.Lab {label = labelFor (!cur, name), add = const}
             | _ => X.Sym {sym = name, add = const, md = md})
        | _ => err "an expression of more than one symbol in an instruction"

      (* the target of a call or jump: foo@PLT is foo's PLT32, as foo is *)
      fun plt v =
        case v of
          X.Sym {sym = name, add, md = X.AtPlt} => X.Lab {label = labelFor (!cur, name), add = add}
        | _ => v

      fun constOf ts =
        case expr ts of
          (e, []) => (case simplify e of {const, terms = [], ...} => const | _ => err "a constant expected")
        | _ => err "junk after a constant"
      fun smallOf ts =
        let val c = constOf ts
        in
          if IntInf.>= (c, IntInf.fromInt ~1073741824) andalso IntInf.< (c, IntInf.fromInt 1073741824)
          then IntInf.toInt c else err "a number too large"
        end
      fun small n =
        if IntInf.>= (n, IntInf.fromInt ~1073741824) andalso IntInf.< (n, IntInf.fromInt 1073741824)
        then IntInf.toInt n else err "a number too large"

      (* ---- operands ---- *)
      datatype opd = OReg of X.size * int | OXmm of int | OImm of X.value | OMem of X.mem | OInd of opd
                   | ODirect of X.value

      fun gpr name : (X.size * int) option =
        let
          val q = ["rax", "rcx", "rdx", "rbx", "rsp", "rbp", "rsi", "rdi"]
          val l = ["eax", "ecx", "edx", "ebx", "esp", "ebp", "esi", "edi"]
          val w = ["ax", "cx", "dx", "bx", "sp", "bp", "si", "di"]
          val b = ["al", "cl", "dl", "bl", "spl", "bpl", "sil", "dil"]
          fun idx (x, xs) = let fun go (_, []) = NONE | go (i, y :: ys) = if x = y then SOME i else go (i + 1, ys)
                            in go (0, xs) end
        in
          case idx (name, q) of
            SOME i => SOME (X.Q, i)
          | NONE =>
          case idx (name, l) of
            SOME i => SOME (X.L, i)
          | NONE =>
          case idx (name, w) of
            SOME i => SOME (X.W, i)
          | NONE =>
          case idx (name, b) of
            SOME i => SOME (X.B, i)
          | NONE =>
            if String.size name >= 2 andalso String.sub (name, 0) = #"r" then
              let
                val digits = String.extract (name, 1, NONE)
                val (num, sfx) =
                  case Int.fromString digits of
                    NONE => (NONE, "")
                  | SOME k => (SOME k, String.extract (digits, String.size (Int.toString k), NONE))
              in
                case num of
                  SOME k => if k >= 8 andalso k <= 15 then
                              (case sfx of "" => SOME (X.Q, k) | "d" => SOME (X.L, k) | "w" => SOME (X.W, k)
                                         | "b" => SOME (X.B, k) | _ => NONE)
                            else NONE
                | NONE => NONE
              end
            else NONE
        end

      fun reg name =
        if String.isPrefix "xmm" name then
          (case Int.fromString (String.extract (name, 3, NONE)) of SOME k => OXmm k | NONE => err ("register %" ^ name))
        else case gpr name of SOME (s, r) => OReg (s, r) | NONE => err ("unknown register %" ^ name)

      fun base64 name = case gpr name of SOME (X.Q, r) => r | _ => err ("not a 64-bit base register: %" ^ name)

      fun memTail (disp : X.value, ts) : X.mem =
        case ts of
          [TP #"(", TReg "rip", TP #")"] => X.Rip disp
        | [TP #"(", TReg b, TP #")"] => X.Base {base = SOME (base64 b), index = NONE, disp = disp}
        | [TP #"(", TReg b, TP #",", TReg i, TP #")"] =>
            X.Base {base = SOME (base64 b), index = SOME (base64 i, 1), disp = disp}
        | [TP #"(", TReg b, TP #",", TReg i, TP #",", TNum s, TP #")"] =>
            X.Base {base = SOME (base64 b), index = SOME (base64 i, small s), disp = disp}
        | [TP #"(", TP #",", TReg i, TP #",", TNum s, TP #")"] =>
            X.Base {base = NONE, index = SOME (base64 i, small s), disp = disp}
        | _ => err "bad memory operand"

      fun operand (ts : tok list) : opd =
        case ts of
          [TReg r] => reg r
        | TP #"$" :: r => (case expr r of (e, []) => OImm (valueOf e) | _ => err "junk after an immediate")
        | TP #"*" :: r => OInd (operand r)
        | TP #"(" :: _ => OMem (memTail (X.Int zero, ts))
        | _ =>
            (case expr ts of
               (e, []) => ODirect (valueOf e)
             | (e, rest) => OMem (memTail (valueOf e, rest)))

      fun toX (OReg (_, r)) = X.R r
        | toX (OXmm x) = X.X x
        | toX (OImm v) = X.I v
        | toX (OMem m) = X.M m
        | toX (ODirect v) = X.M (X.Base {base = NONE, index = NONE, disp = v})
        | toX (OInd _) = err "indirect operand"

      fun regSize ops = List.foldl (fn (OReg (s, _), NONE) => SOME s | (_, acc) => acc) NONE ops
      fun sizeOf (given, ops) =
        case given of
          SOME s => s
        | NONE => (case regSize (List.rev ops) of SOME s => s | NONE => err "no size: give a suffix")

      fun condOf c =
        case c of
          "o" => SOME 0 | "no" => SOME 1 | "b" => SOME 2 | "c" => SOME 2 | "nae" => SOME 2 | "ae" => SOME 3
        | "nb" => SOME 3 | "nc" => SOME 3 | "e" => SOME 4 | "z" => SOME 4 | "ne" => SOME 5 | "nz" => SOME 5
        | "be" => SOME 6 | "na" => SOME 6 | "a" => SOME 7 | "nbe" => SOME 7 | "s" => SOME 8 | "ns" => SOME 9
        | "p" => SOME 10 | "pe" => SOME 10 | "np" => SOME 11 | "po" => SOME 11 | "l" => SOME 12 | "nge" => SOME 12
        | "ge" => SOME 13 | "nl" => SOME 13 | "le" => SOME 14 | "ng" => SOME 14 | "g" => SOME 15 | "nle" => SOME 15
        | _ => NONE

      fun sfx c = case c of #"b" => SOME X.B | #"w" => SOME X.W | #"l" => SOME X.L | #"q" => SOME X.Q | _ => NONE

      val aluOps = [("add", X.ADD), ("or", X.OR), ("adc", X.ADC), ("sbb", X.SBB), ("and", X.AND), ("sub", X.SUB),
                    ("xor", X.XOR), ("cmp", X.CMP)]
      val shiftOps = [("rol", X.ROL), ("ror", X.ROR), ("rcl", X.RCL), ("rcr", X.RCR), ("shl", X.SHL),
                      ("sal", X.SHL), ("shr", X.SHR), ("sar", X.SAR)]
      val unOps = [("not", X.NOT), ("neg", X.NEG), ("mul", X.MUL), ("div", X.DIV), ("idiv", X.IDIV)]
      val bitOps = [("bt", X.BT), ("bts", X.BTS), ("btr", X.BTR), ("btc", X.BTC)]
      val sseOps = [("addsd", X.ADDSD), ("subsd", X.SUBSD), ("mulsd", X.MULSD), ("divsd", X.DIVSD),
                    ("sqrtsd", X.SQRTSD), ("minsd", X.MINSD), ("maxsd", X.MAXSD), ("addss", X.ADDSS),
                    ("subss", X.SUBSS), ("mulss", X.MULSS), ("divss", X.DIVSS), ("sqrtss", X.SQRTSS),
                    ("ucomisd", X.UCOMISD), ("comisd", X.COMISD), ("ucomiss", X.UCOMISS), ("comiss", X.COMISS),
                    ("andpd", X.ANDPD), ("andnpd", X.ANDNPD), ("orpd", X.ORPD), ("xorpd", X.XORPD),
                    ("andps", X.ANDPS), ("xorps", X.XORPS), ("pxor", X.PXOR), ("cvtss2sd", X.CVTSS2SD),
                    ("cvtsd2ss", X.CVTSD2SS), ("movapd", X.MOVAPD), ("movaps", X.MOVAPS), ("unpcklpd", X.UNPCKLPD)]
      fun lookup (k, xs) = case List.find (fn (n, _) => n = k) xs of SOME (_, v) => SOME v | NONE => NONE

      (* the instruction of a mnemonic, with its size suffix if it has one *)
      datatype stmt = Ins of X.instr | Br of int * X.value | NoIns

      fun instr (m : string, ops : opd list) : stmt =
        let
          val n = String.size m
          fun build (stem, given) : stmt option =
            let
              fun two () = case ops of [a, b] => (a, b) | _ => err (m ^ ": two operands expected")
              fun one () = case ops of [a] => a | _ => err (m ^ ": one operand expected")
              fun regOf (OReg (_, r)) = r | regOf _ = err (m ^ ": a register expected")
              fun memOf (OMem mm) = mm | memOf (ODirect v) = X.Base {base = NONE, index = NONE, disp = v}
                | memOf _ = err (m ^ ": memory expected")
            in
              case lookup (stem, aluOps) of
                SOME a => let val (x, y) = two () in SOME (Ins (X.Alu (a, sizeOf (given, [x, y]), toX x, toX y))) end
              | NONE =>
              case lookup (stem, shiftOps) of
                SOME h =>
                  (case ops of
                     [d] => SOME (Ins (X.Shift (h, sizeOf (given, [d]), X.One, toX d)))
                   | [OReg (X.B, 1), d] => SOME (Ins (X.Shift (h, sizeOf (given, [d]), X.CL, toX d)))
                   | [OImm (X.Int k), d] => SOME (Ins (X.Shift (h, sizeOf (given, [d]), X.Count (small k), toX d)))
                   | _ => err (m ^ ": operands"))
              | NONE =>
              case lookup (stem, unOps) of
                SOME u => let val d = one () in SOME (Ins (X.Un (u, sizeOf (given, [d]), toX d))) end
              | NONE =>
              case lookup (stem, bitOps) of
                SOME bo => let val (x, y) = two () in SOME (Ins (X.Bit (bo, sizeOf (given, [y]), toX x, toX y))) end
              | NONE =>
              case stem of
                "mov" =>
                  (case ops of
                     [OImm (X.Int k), OReg (X.Q, r)] =>
                       if given = NONE orelse given = SOME X.Q then
                         if X.fitsS32 k then SOME (Ins (X.Mov (X.Q, X.I (X.Int k), X.R r)))
                         else SOME (Ins (X.MovAbs (k, r)))
                       else SOME (Ins (X.Mov (sizeOf (given, ops), X.I (X.Int k), X.R r)))
                   | [OXmm _, _] => NONE
                   | [_, OXmm _] => NONE
                   | _ => let val (x, y) = two () in SOME (Ins (X.Mov (sizeOf (given, [x, y]), toX x, toX y))) end)
              | "movabs" =>
                  (case ops of
                     [OImm (X.Int k), OReg (_, r)] => SOME (Ins (X.MovAbs (k, r)))
                   | _ => err "movabs operands")
              | "lea" => let val (x, y) = two () in SOME (Ins (X.Lea (sizeOf (given, [y]), memOf x, regOf y))) end
              | "test" => let val (x, y) = two () in SOME (Ins (X.Test (sizeOf (given, [x, y]), toX x, toX y))) end
              | "inc" => let val d = one () in SOME (Ins (X.Inc (sizeOf (given, [d]), toX d))) end
              | "dec" => let val d = one () in SOME (Ins (X.Dec (sizeOf (given, [d]), toX d))) end
              | "imul" =>
                  (case ops of
                     [d] => SOME (Ins (X.Un (X.IMUL, sizeOf (given, [d]), toX d)))
                   | [OImm v, d] => SOME (Ins (X.Imul3 (sizeOf (given, [d]), v, toX d, regOf d)))
                   | [x, d] => SOME (Ins (X.Imul2 (sizeOf (given, [d]), toX x, regOf d)))
                   | [OImm v, x, d] => SOME (Ins (X.Imul3 (sizeOf (given, [d]), v, toX x, regOf d)))
                   | _ => err "imul operands")
              | "xchg" => let val (x, y) = two () in SOME (Ins (X.Xchg (sizeOf (given, [x, y]), toX x, toX y))) end
              | "push" => SOME (Ins (X.Push (toX (one ()))))
              | "pop" => SOME (Ins (X.Pop (toX (one ()))))
              | _ => NONE
            end
          fun special () : stmt option =
            case m of
              "ret" => SOME (Ins X.Ret) | "retq" => SOME (Ins X.Ret) | "ud2" => SOME (Ins X.Ud2)
            | "nop" => SOME (Ins X.Nop) | "hlt" => SOME (Ins X.Hlt) | "int3" => SOME (Ins X.Int3)
            | "leave" => SOME (Ins X.Leave) | "leaveq" => SOME (Ins X.Leave)
            | "cqo" => SOME (Ins X.Cqo) | "cqto" => SOME (Ins X.Cqo) | "cdq" => SOME (Ins X.Cdq)
            | "cltd" => SOME (Ins X.Cdq) | "cltq" => SOME (Ins X.Cltq) | "cdqe" => SOME (Ins X.Cltq)
            | "cwtl" => SOME (Ins X.Cwtl) | "cwde" => SOME (Ins X.Cwtl)
            | "call" => (case ops of
                           [OInd x] => SOME (Ins (X.Call (X.Ind (toX x))))
                         | [ODirect v] => SOME (Ins (X.Call (X.Near (plt v))))
                         | _ => err "call operand")
            | "callq" => special' "call"
            | "jmp" => (case ops of
                          [OInd x] => SOME (Ins (X.Jmp (X.Ind (toX x))))
                        | [ODirect v] => SOME (Br (~1, v))
                        | _ => err "jmp operand")
            | "jmpq" => special' "jmp"
            | "movsd" => (case ops of [x, y] => SOME (Ins (X.MovSd (toX x, toX y))) | _ => err "movsd")
            | "movss" => (case ops of [x, y] => SOME (Ins (X.MovSs (toX x, toX y))) | _ => err "movss")
            | "movq" =>
                (case ops of
                   [x as OXmm _, y] => SOME (Ins (X.MovQ (toX x, toX y)))
                 | [x, y as OXmm _] => SOME (Ins (X.MovQ (toX x, toX y)))
                 | _ => NONE)
            | "movd" => (case ops of [x, y] => SOME (Ins (X.MovD (toX x, toX y))) | _ => err "movd")
            | "movslq" => (case ops of [x, OReg (_, r)] => SOME (Ins (X.Movsx (X.L, X.Q, toX x, r))) | _ => err m)
            | "roundsd" => (case ops of [OImm (X.Int k), x, OXmm d] => SOME (Ins (X.Roundsd (small k, toX x, d)))
                                      | _ => err m)
            | _ =>
              case lookup (m, sseOps) of
                SOME s => (case ops of [x, OXmm d] => SOME (Ins (X.Sse (s, toX x, d))) | _ => err m)
              | NONE =>
                if String.isPrefix "cvtsi2sd" m orelse String.isPrefix "cvtsi2ss" m then
                  (case ops of
                     [x, OXmm d] =>
                       let val s = if n > 8 then (case sfx (String.sub (m, 8)) of SOME s => s | NONE => err m)
                                   else sizeOf (NONE, [x])
                       in SOME (Ins ((if String.isPrefix "cvtsi2sd" m then X.Cvtsi2sd else X.Cvtsi2ss) (s, toX x, d)))
                       end
                   | _ => err m)
                else if String.isPrefix "cvttsd2si" m then
                  (case ops of [x, OReg (s, r)] => SOME (Ins (X.Cvttsd2si (s, toX x, r))) | _ => err m)
                else if String.isPrefix "cvtsd2si" m then
                  (case ops of [x, OReg (s, r)] => SOME (Ins (X.Cvtsd2si (s, toX x, r))) | _ => err m)
                else if n >= 6 andalso String.isPrefix "movz" m orelse String.isPrefix "movs" m andalso n = 6 then
                  (case (sfx (String.sub (m, 4)), sfx (String.sub (m, 5)), ops) of
                     (SOME f, SOME t, [x, OReg (_, r)]) =>
                       SOME (Ins ((if String.sub (m, 3) = #"z" then X.Movzx else X.Movsx) (f, t, toX x, r)))
                   | _ => NONE)
                else if String.isPrefix "set" m then
                  (case (condOf (String.extract (m, 3, NONE)), ops) of
                     (SOME c, [d]) => SOME (Ins (X.Setcc (X.condOfCode c, toX d)))
                   | _ => NONE)
                else if String.isPrefix "cmov" m then
                  let
                    val rest = String.extract (m, 4, NONE)
                    val (c, given) =
                      case condOf rest of
                        SOME c => (SOME c, NONE)
                      | NONE => if String.size rest > 1
                                then (condOf (String.substring (rest, 0, String.size rest - 1)),
                                      sfx (String.sub (rest, String.size rest - 1)))
                                else (NONE, NONE)
                  in
                    case (c, ops) of
                      (SOME c, [x, OReg (s, r)]) =>
                        SOME (Ins (X.Cmov (X.condOfCode c, case given of SOME g => g | NONE => s, toX x, r)))
                    | _ => NONE
                  end
                else if String.isPrefix "j" m then
                  (case (condOf (String.extract (m, 1, NONE)), ops) of
                     (SOME c, [ODirect v]) => SOME (Br (c, v))
                   | _ => NONE)
                else NONE
          and special' m' = (case instr (m', ops) of NoIns => NONE | s => SOME s)
        in
          case special () of
            SOME s => s
          | NONE =>
            case build (m, NONE) of
              SOME s => s
            | NONE =>
              if n >= 2 then
                (case sfx (String.sub (m, n - 1)) of
                   SOME s => (case build (String.substring (m, 0, n - 1), SOME s) of
                                SOME st => st
                              | NONE => err ("unknown instruction " ^ m))
                 | NONE => err ("unknown instruction " ^ m))
              else err ("unknown instruction " ^ m)
        end

      (* ---- emitting into the current section ---- *)
      fun emitIns (i : X.instr) =
        (case observe of
           SOME f => f i
         | NONE => B.emit (#buf (!cur), i);
         ninstrs := !ninstrs + 1)

      fun emitBranch (c, v) =
        let val cond = if c < 0 then NONE else SOME (X.condOfCode c)
        in
          case (observe, v) of
            (SOME f, _) => (f (case cond of NONE => X.Jmp (X.Near v) | SOME cc => X.Jcc (cc, X.Near v));
                            ninstrs := !ninstrs + 1)
          | (NONE, X.Lab _) => (B.jump (#buf (!cur), cond, v); ninstrs := !ninstrs + 1)
          | (NONE, _) => emitIns (case cond of NONE => X.Jmp (X.Near (plt v)) | SOME cc => X.Jcc (cc, X.Near (plt v)))
        end

      fun align (pow, isP2) =
        let
          val s = !cur
          fun p2 k = if k <= 0 then 1 else 2 * p2 (k - 1)
          val bytes = if isP2 then p2 pow else pow
        in
          if bytes <= 1 then ()
          else B.align (#buf s, bytes, if #code s then B.Nops else B.Zeros)
        end

      fun data (size, ts) =
        let
          val s = !cur
          val {const, terms, ...} = simplify (#1 (expr ts))
        in
          List.app (fn (_, n) => #used (sym n) := true) terms;
          case terms of
            [] => B.data (#buf s, size, X.Int const)
          | _ =>
              let val at = here ()
              in
                #datafixes s := {at = at, size = size, const = const, terms = terms} :: !(#datafixes s);
                B.zeros (#buf s, size)
              end
        end

      fun readFile p = let val i = BinIO.openIn p in BinIO.inputAll i before BinIO.closeIn i end
      fun findInclude (from, name) =
        let val cands = (if OS.Path.isAbsolute name then [name] else
                         OS.Path.concat (OS.Path.dir from, name) :: List.map (fn d => OS.Path.concat (d, name)) includes)
        in case List.find (fn c => OS.FileSys.access (c, [OS.FileSys.A_READ])) cands of
             SOME c => c
           | NONE => err ("cannot find " ^ name)
        end

      fun sectionFlags str =
        CharVector.foldl (fn (c, f) => case c of #"a" => f + shfAlloc | #"w" => f + shfWrite
                                              | #"x" => f + shfExec | #"M" => f + shfMerge
                                              | #"S" => f + shfStrings | #"T" => f + shfTls | _ => f) 0 str

      fun nameOf ts = case ts of [TId n] => n | [TStr n] => n | _ => err "a symbol expected"
      fun string s = B.bytes (#buf (!cur), Byte.stringToBytes s)

      fun directive (d : string, args : tok list, from : string) =
        case d of
          ".text" => cur := section (".text", NONE)
        | ".data" => cur := section (".data", NONE)
        | ".bss" => cur := section (".bss", NONE)
        | ".section" =>
            (case splitCommas args of
               nameToks :: rest =>
                 let
                   (* a name may hold "-": .note.GNU-stack *)
                   val name = String.concat (List.map (fn TId x => x | TP c => String.str c
                                                        | TNum k => IntInf.toString k | TStr x => x
                                                        | TReg x => "%" ^ x) nameToks)
                 in
                   cur := section (name, case rest of
                                           [TStr fl] :: [TP #"@", TId ty] :: _ =>
                                             SOME ((if ty = "nobits" then E.shtNobits
                                                    else if ty = "note" then E.shtNote
                                                    else if ty = "init_array" then E.shtInitArray
                                                    else E.shtProgbits), sectionFlags fl)
                                         | [TStr fl] :: _ => SOME (#1 (defaultFlags name), sectionFlags fl)
                                         | _ => NONE)
                 end
             | _ => err ".section name")
        | ".globl" => List.app (fn ts => #global (sym (nameOf ts)) := true) (splitCommas args)
        | ".global" => directive (".globl", args, from)
        | ".weak" => List.app (fn ts => #weak (sym (nameOf ts)) := true) (splitCommas args)
        | ".local" => ()
        | ".hidden" => ()
        | ".type" =>
            (case splitCommas args of
               [nm, [TP #"@", TId t]] =>
                 #typ (sym (nameOf nm)) := (case t of "function" => E.SttFunc | "object" => E.SttObject
                                                    | "gnu_indirect_function" => E.SttOther 10
                                                    | "tls_object" => E.SttTls | _ => E.SttNotype)
             | _ => err ".type")
        | ".size" =>
            (case splitCommas args of
               [nm, e] =>
                 (case e of
                    TId "." :: TP #"-" :: _ => #size (sym (nameOf nm)) := SOME (#index (!cur), here ())
                  | _ => #sizeConst (sym (nameOf nm)) := SOME (constOf e))
             | _ => err ".size")
        | ".set" =>
            (case splitCommas args of
               [[TId n], e] => #def (sym n) := Const (constOf e)
             | _ => err ".set")
        | ".equ" => directive (".set", args, from)
        | ".p2align" => (case splitCommas args of e :: _ => align (smallOf e, true) | _ => err ".p2align")
        | ".balign" => (case splitCommas args of
                          [e] => align (smallOf e, false)
                        | _ => err ".balign with a fill is not supported")
        | ".align" => directive (".balign", args, from)
        | ".long" => List.app (fn e => data (4, e)) (splitCommas args)
        | ".int" => directive (".long", args, from)
        | ".quad" => List.app (fn e => data (8, e)) (splitCommas args)
        | ".short" => List.app (fn e => data (2, e)) (splitCommas args)
        | ".word" => directive (".short", args, from)
        | ".byte" => List.app (fn e => data (1, e)) (splitCommas args)
        | ".zero" => B.zeros (#buf (!cur), smallOf args)
        | ".asciz" => List.app (fn [TStr s] => string (s ^ "\000") | _ => err ".asciz") (splitCommas args)
        | ".string" => directive (".asciz", args, from)
        | ".ascii" => List.app (fn [TStr s] => string s | _ => err ".ascii") (splitCommas args)
        | ".incbin" =>
            (case args of
               [TStr f] => B.bytes (#buf (!cur), readFile (findInclude (from, f)))
             | _ => err ".incbin")
        | ".include" => (case args of [TStr f] => file (findInclude (from, f)) | _ => err ".include")
        | ".file" => ()
        | ".loc" => ()
        | ".ident" => ()
        | _ => if String.isPrefix ".cfi_" d then () else err ("unknown directive " ^ d)

      and statement (ts : tok list, from) =
        case ts of
          [] => ()
        | TId name :: TP #":" :: rest => (defineLabel name; statement (rest, from))
        | TStr name :: TP #":" :: rest => (defineLabel name; statement (rest, from))
        | TId d :: rest =>
            if String.sub (d, 0) = #"." then directive (d, rest, from)
            else
              let val ops = List.map operand (splitCommas rest)
              in
                case instr (d, ops) of
                  Ins i => emitIns i
                | Br (c, v) => emitBranch (c, v)
                | NoIns => ()
              end
        | _ => err "a statement expected"

      and file (p : string) =
        let
          val saveName = !fileName
          val saveLine = !lineNo
          val inp = TextIO.openIn p
          fun loop () =
            case TextIO.inputLine inp of
              NONE => ()
            | SOME l => (lineNo := !lineNo + 1; nlines := !nlines + 1;
                         statement (tokenize l, p) handle Error msg => raise Error msg
                                                        | X.Encode msg => err msg
                                                        | Subscript => err "syntax"
                                                        | Option => err "syntax";
                         loop ())
        in
          fileName := p; lineNo := 0;
          loop ();
          TextIO.closeIn inp;
          fileName := saveName; lineNo := saveLine
        end

      val () = file path
    in
      case observe of
        SOME _ => (Word8Vector.fromList [], {lines = !nlines, instructions = !ninstrs, shortBranches = 0,
                                              longBranches = 0, relaxPasses = 0, relocations = 0, textBytes = 0})
      | NONE =>
      let
        (* ---------------------------------------------- relaxation and layout *)
        val secs = Vector.fromList (List.rev (!sections))
        val nsec = Vector.length secs
        val names = Vector.map (fn (s : section) => Vector.fromList (List.rev (!(#names s)))) secs
        fun nameOfLabel (si, l) = Vector.sub (Vector.sub (names, si), l)
        fun isGlobal name = case StringTable.find (symtab, name) of SOME r => !(#global r) | NONE => false
        fun isWeak name = case StringTable.find (symtab, name) of SOME r => !(#weak r) | NONE => false
        fun local' name = not (isGlobal name) andalso not (isWeak name)
        (* a weak symbol may be taken by another object: its jumps stay long, its references relocations *)
        val () =
          List.app (fn (r : symrec) =>
                      if !(#weak r) then
                        Vector.app (fn (s : section) =>
                                      case StringTable.find (#labels s, #name r) of
                                        SOME l => B.external (#buf s, l)
                                      | NONE => ()) secs
                      else ()) (!symOrder)
        (* GNU as resolves a PC-relative reference to a local symbol of the
           same section, and a call or jump to one; the rest are relocations *)
        fun resolve si ({kind, referent, branch, ...} : B.fixup) =
          case referent of
            X.ToLabel l =>
              let val name = nameOfLabel (si, l)
              in
                name <> "" andalso local' name
                andalso (case kind of X.PC32 => true | X.PLT32 => branch | X.PC8 => true | _ => false)
              end
          | X.ToSymbol _ => false
        val results = Vector.mapi (fn (si, s : section) => B.finish (#buf s, resolve si)) secs
        val passes = Vector.foldl (fn (r : B.result, a) => a + #passes r) 0 results
        val nshort = Vector.foldl (fn (r : B.result, a) => a + #short r) 0 results
        val nlong = Vector.foldl (fn (r : B.result, a) => a + #long r) 0 results

        fun labelAddr (si, l) =
          case #labelOffset (Vector.sub (results, si)) l of
            SOME a => a
          | NONE => raise Error ("a label of section " ^ #name (Vector.sub (secs, si)) ^ " is not bound")
        fun symAddr name =
          case StringTable.find (symtab, name) of
            SOME {def = ref (Label {sec, label}), ...} => SOME (sec, labelAddr (sec, label))
          | _ => NONE

        (* ---- symbols of the object ---- *)
        (* GNU as: a .L label is never in the symbol table; any other label is,
           local or global; an undefined symbol that is used is a global *)
        val allSyms = List.rev (!symOrder)
        fun keep (r : symrec) =
          case !(#def r) of
            Label _ => not (String.isPrefix ".L" (#name r))
          | Undefined => !(#used r) orelse !(#global r)
          | Const _ => false
        val kept = List.filter keep allSyms
        val keptIx : int StringTable.table = StringTable.new 1024
        val _ = List.foldl (fn (r, i) => (StringTable.insert (keptIx, #name r, i); i + 1)) 0 kept
        val elfSyms =
          List.map (fn (r : symrec) =>
                      let
                        val (place, value) =
                          case !(#def r) of
                            Label {sec, label} => (E.InSection sec, labelAddr (sec, label))
                          | _ => (E.Undefined, 0)
                        val size =
                          case (!(#size r), !(#sizeConst r)) of
                            (SOME (sec, l), _) => IntInf.fromInt (labelAddr (sec, l) - value)
                          | (NONE, SOME c) => c
                          | _ => zero
                        val bind = if !(#weak r) then E.StbWeak
                                   else if !(#global r) orelse !(#def r) = Undefined then E.StbGlobal
                                   else E.StbLocal
                      in {name = #name r, bind = bind, symType = !(#typ r), visibility = E.StvDefault,
                          place = place, value = IntInf.fromInt value, size = size}
                      end) kept

        (* ---- fixups and data: patched, or relocations ---- *)
        val nrelocs = ref 0
        (* a copy to patch of each section that has data to patch *)
        val outs =
          Vector.mapi (fn (si, r : B.result) =>
                         case !(#datafixes (Vector.sub (secs, si))) of
                           [] => NONE
                         | _ =>
                             let val a = Word8Array.array (Word8Vector.length (#code r), 0w0)
                             in Word8Array.copyVec {src = #code r, dst = a, di = 0}; SOME a end) results
        fun patch (si, at, value, size) =
          let
            val out = valOf (Vector.sub (outs, si))
            fun go (i, v) =
              if i < size then
                (Word8Array.update (out, at + i, Word8.fromInt (IntInf.toInt (IntInf.mod (v, IntInf.fromInt 256))));
                 go (i + 1, IntInf.div (v, IntInf.fromInt 256)))
              else ()
          in go (0, value) end
        fun target name =
          (* a relocation against a local symbol names its section, the offset in the addend *)
          let
            fun bySymbol () =
              case StringTable.find (keptIx, name) of
                SOME i => (E.ToSymbol i, 0)
              | NONE => raise Error ("a relocation against " ^ name ^ ", which is not in the symbol table")
          in
            case symAddr name of
              SOME (sec, a) => if local' name then (E.ToSection sec, a) else bySymbol ()
            | NONE => bySymbol ()
          end
        fun mkReloc (at, kind, name, addend) =
          let val (t, off) = target name
          in
            nrelocs := !nrelocs + 1;
            {offset = IntInf.fromInt at, rawType = X.fixkindCode kind, target = t,
             addend = IntInf.+ (addend, IntInf.fromInt off)} : E.rel_reloc
          end
        fun merge (xs : E.rel_reloc list, []) = xs
          | merge ([], ys) = ys
          | merge (xs as x :: xr, ys as y :: yr) =
              if IntInf.<= (#offset x, #offset y) then x :: merge (xr, ys) else y :: merge (xs, yr)

        fun relocsOf si =
          let
            val s = Vector.sub (secs, si)
            val fromFixups =
              List.map (fn {offset, kind, referent, addend, branch} =>
                          let
                            val name = case referent of X.ToLabel l => nameOfLabel (si, l) | X.ToSymbol n => n
                            (* a call or jump to a local symbol of another section is PC32 *)
                            val kind = if kind = X.PLT32 andalso branch andalso isSome (symAddr name)
                                          andalso local' name
                                       then X.PC32 else kind
                          in mkReloc (offset, kind, name, addend) end)
                       (#fixups (Vector.sub (results, si)))
            val fromData =
              List.foldl
                (fn ({at, size, const, terms}, acc) =>
                   let
                     val at = labelAddr (si, at)
                     (* terms of this section that cancel (a - b) are a number; what is left is one symbol,
                        relocated absolutely, or relative to the field when a term of this section was taken away *)
                     fun inHere n = case symAddr n of SOME (sec, _) => sec = si | NONE => false
                     val here = List.filter (fn (_, n) => inHere n) terms
                     val others = List.filter (fn (_, n) => not (inHere n)) terms
                     val sumHere = List.foldl (fn ((coef, _), a) => a + coef) 0 here
                     fun addrs ts =
                       List.foldl (fn ((coef, n), a) => IntInf.+ (a, IntInf.fromInt (coef * #2 (valOf (symAddr n)))))
                                  zero ts
                     val abs = if size = 8 then X.ABS64 else X.ABS32
                   in
                     case (others, sumHere) of
                       ([], 0) => (patch (si, at, IntInf.+ (const, addrs here), size); acc)
                     | ([], 1) =>
                         (case List.filter (fn (coef, _) => coef = 1) here of
                            [(_, n)] => if List.length here = 1 then mkReloc (at, abs, n, const) :: acc
                                        else raise Error "a data expression too complex"
                          | _ => raise Error "a data expression too complex")
                     | ([(1, n)], 0) => mkReloc (at, abs, n, IntInf.+ (const, addrs here)) :: acc
                     | ([(1, n)], ~1) =>
                         if size = 4 then mkReloc (at, X.PC32, n, IntInf.+ (IntInf.+ (const, addrs here),
                                                                             IntInf.fromInt at)) :: acc
                         else raise Error "a 64-bit difference with another section"
                     | _ => raise Error ("a data expression with symbols of other sections in " ^ #name s)
                   end)
                [] (List.rev (!(#datafixes s)))
          in merge (fromFixups, List.rev fromData) end
        val relocs = List.tabulate (nsec, fn si => (si, relocsOf si))

        val obj =
          E.encodeRelocatable
            {target = BinfmtArch.linuxX86_64,
             sections = List.tabulate (nsec, fn si =>
                          let val s = Vector.sub (secs, si)
                              val code = case Vector.sub (outs, si) of
                                           SOME a => Word8Array.vector a
                                         | NONE => #code (Vector.sub (results, si))
                          in
                            {name = #name s, shType = #shType s, flags = IntInf.fromInt (#flags s),
                             addrAlign = IntInf.fromInt (#align (Vector.sub (results, si))), entSize = zero,
                             contents = if #shType s = E.shtNobits then E.NoBits (IntInf.fromInt (Word8Vector.length code))
                                        else E.Bytes code}
                          end),
             symbols = elfSyms,
             relocations = relocs}
        val textBytes = case findSection ".text" of
                          SOME s => Word8Vector.length (#code (Vector.sub (results, #index s)))
                        | NONE => 0
      in
        (obj, {lines = !nlines, instructions = !ninstrs, shortBranches = nshort, longBranches = nlong,
               relaxPasses = passes, relocations = !nrelocs, textBytes = textBytes})
      end
    end

  fun assemble {path, includes} = run {path = path, includes = includes, observe = NONE}

  fun instructions {path, includes} =
    let val acc = ref []
    in ignore (run {path = path, includes = includes, observe = SOME (fn i => acc := i :: !acc)}); List.rev (!acc) end
end
