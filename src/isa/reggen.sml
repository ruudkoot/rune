(* What runeisa writes from the description of the register bytecode
   (src/isa/regs.sml): the tables, the cases and the labels of runtime/register's
   loop, and the opcodes of the compiler's register target. As with the
   stack bytecode, every file is committed. *)
structure RegGen =
struct
  open Isa RegIsa
  type file = IsaGen.file

  val lines = IsaGen.lines
  val numbered = IsaGen.numbered
  val commaList = IsaGen.commaList
  val generated = IsaGen.generated

  (* The kinds of a register operand, as the VM numbers them: those of the
     stack bytecode, then a register, read or written. A list is described
     apart. *)
  val kindNames = List.map Isa.kindName Isa.kinds @ ["REGISTER"]
  fun kindName k = case k of K k => Isa.kindName k | Reads _ => "REGISTER" | Writes _ => "REGISTER" | _ => "LIST"
  fun kindNumber k =
    case k of
      K k => #1 (valOf (List.find (fn (_, k') => k' = k) (numbered Isa.kinds)))
    | _ => List.length Isa.kinds

  (* ---- the fingerprint, of everything that says what a bytecode of it
     means, as the stack bytecode's is; and of a primitive also whether it is
     called by PRIMPUSH (Isa.imagePrimitive), since code that calls such a one
     by PRIM, made when it was none, is refused by the loop alone ---- *)
  fun canonical (instrs : rinstruction list, prims : primitive list) : string =
    let
      fun kind k =
        case k of
          Registers (i, _) => "regs" ^ Int.toString i
        | PrimArgs i => "args" ^ Int.toString i
        | _ => kindName k
      fun flowName f =
        case f of Switch => "switch" | Next => "next" | Branch => "branch" | Jump => "jump" | Call => "call"
                | TailCall => "tailcall" | Return => "return" | Raise => "raise" | Halt => "halt"
      fun handlersName h = case h of Keeps => "keeps" | Installs => "installs" | Removes => "removes"
      fun instr (i : rinstruction) =
        String.concatWith " "
          ([#name i] @ List.map (kind o #2) (#operands i)
           @ [flowName (#flow i), handlersName (#handlers i), if #raises i then "raises" else "-"])
      fun prim (p : primitive) =
        #name p ^ " " ^ Int.toString (#arity p) ^ " " ^ Int.toString (IsaGen.loaderResult p)
        ^ (if imagePrimitive p then " push" else "")
    in
      String.concatWith "\n" (["registers"] @ List.map instr instrs @ ["--"] @ List.map prim prims)
    end

  fun fingerprint (instrs, prims) : int =
    CharVector.foldl (fn (c, h) => (h * 31 + Char.ord c) mod 16777213) 7 (canonical (instrs, prims))

  (* ---- the tables of runtime/register ---- *)

  fun regopsH (instrs : rinstruction list, fp : int) : file =
    let
      val is = numbered instrs
      fun listOf (i : rinstruction) =
        case list i of
          SOME (_, Registers (k, _)) => (Int.toString k, "0")
        | SOME (_, PrimArgs k) => (Int.toString k, "1")
        | _ => ("-1", "0")
    in
      {path = "runtime/register/regops.h",
       text =
         lines
           (["/* " ^ generated ^ " */",
             "#ifndef RUNE_REGOPS_H",
             "#define RUNE_REGOPS_H",
             "",
             "#include \"isa.h\"",
             "",
             "enum RegOpcode {"]
            @ List.map (fn (n, i : rinstruction) => "  ROP_" ^ #name i ^ " = " ^ Int.toString n ^ ",  /* " ^ #doc i ^ " */") is
            @ ["  ROP__COUNT",
               "};",
               "",
               "static const char *const rop_names[] = {"]
            @ List.map (fn (_, i : rinstruction) => "  \"" ^ #name i ^ "\",") is
            @ ["};",
               "",
               "/* how many operands come before the list, if there is one */",
               "static const unsigned char rop_nfixed[] = {"]
            @ List.map (fn (_, i : rinstruction) => "  " ^ Int.toString (List.length (fixed i)) ^ ",") is
            @ ["};",
               "",
               "/* the operand that says how long the list is (-1: no list), and",
               "   whether it names a primitive, whose arity it is, or is a count */",
               "static const signed char rop_list_at[] = {"]
            @ List.map (fn (_, i) => "  " ^ #1 (listOf i) ^ ",") is
            @ ["};",
               "static const unsigned char rop_list_prim[] = {"]
            @ List.map (fn (_, i) => "  " ^ #2 (listOf i) ^ ",") is
            @ ["};",
               "",
               "/* What each operand is (src/isa/regs.sml), which says what the",
               "   loader accepts for it: the kinds of the stack bytecode and a",
               "   register. */",
               "enum RegOperandKind {"]
            @ List.map (fn (k, name) => "  RK_" ^ name ^ " = " ^ Int.toString k ^ ",") (numbered kindNames)
            @ ["};",
               "",
               "/* The kind of each operand before the list, by position; 0 past the last. */",
               "static const unsigned char rop_kinds[][4] = {"]
            @ List.map (fn (_, i : rinstruction) =>
                          let
                            val ks = List.map (fn (_, k) => Int.toString (kindNumber k)) (fixed i)
                            val ks = ks @ List.tabulate (4 - List.length ks, fn _ => "0")
                          in
                            "  {" ^ commaList ks ^ "},  /* " ^ #name i ^ " */"
                          end) is
            @ ["};",
               "",
               "/* Where control goes after each, whether it may raise, and what it does",
               "   to the handlers (src/isa/isa.sml), for the JIT's runs and its check",
               "   of a function (runtime/register/jit/compile.c); the enum is runtime/isa.h's. */",
               "static const unsigned char rop_flow[] = {"]
            @ List.map (fn (_, i : rinstruction) =>
                          "  FLOW_" ^ (case #flow i of
                                        Next => "NEXT" | Branch => "BRANCH" | Jump => "JUMP" | Call => "CALL"
                                      | TailCall => "TAILCALL" | Return => "RETURN" | Raise => "RAISE"
                                      | Halt => "HALT" | Switch => "SWITCH") ^ ",") is
            @ ["};",
               "static const unsigned char rop_raises[] = {"]
            @ List.map (fn (_, i : rinstruction) => "  " ^ (if #raises i then "1" else "0") ^ ",") is
            @ ["};",
               "/* 0 keeps the handlers, 1 installs one, 2 removes one */",
               "static const unsigned char rop_handlers[] = {"]
            @ List.map (fn (_, i : rinstruction) =>
                          "  " ^ (case #handlers i of Keeps => "0" | Installs => "1" | Removes => "2") ^ ",") is
            @ ["};",
               "/* the operand that is the register the instruction writes (named d",
               "   in src/isa/regs.sml), or -1: every other register operand, and a",
               "   list's, is read (the JIT's unit-fill elision, docs/plans/jit.md M7) */",
               "static const signed char rop_dest[] = {"]
            @ List.map (fn (_, i : rinstruction) =>
                          let
                            fun find (_, []) = "-1"
                              | find (k, (_, Writes _) :: _) = Int.toString k
                              | find (k, _ :: rest) = find (k + 1, rest)
                          in
                            "  " ^ find (0, #operands i) ^ ","
                          end) is
            @ ["};",
               "",
               "#endif"])}
    end

  (* ---- the emitters of the JIT (runtime/register/jit/emit.c): the prototypes, so
     that an instruction without one does not build, and the cases that
     read each instruction's operands and call it ---- *)

  (* the parameters of an instruction's emitter: the context, the pc, the
     fixed operands, and a list's registers and length *)
  fun emitParams (i : rinstruction) =
    let
      val nf = List.length (fixed i)
      val letters = ["a", "b", "c", "d"]
    in
      ["Jit *j", "uint32_t pc"]
      @ List.tabulate (nf, fn k => "int32_t " ^ List.nth (letters, k))
      @ (case list i of SOME _ => ["const uint8_t *L", "uint32_t n"] | NONE => [])
    end

  fun jitEmitH (instrs : rinstruction list) : file =
    {path = "runtime/register/jit_emit.h",
     text =
       lines
         (["/* " ^ generated,
           "   The emitters of tier 1 (runtime/register/jit/emit.c), one per instruction of",
           "   src/isa/regs.sml: an instruction without one does not build. After",
           "   runtime/register/jit/compile.h, which has the type Jit. */",
           "#ifndef RUNE_JIT_EMIT_H",
           "#define RUNE_JIT_EMIT_H",
           ""]
          @ List.map (fn (i : rinstruction) => "void emit_" ^ #name i ^ "(" ^ commaList (emitParams i) ^ ");") instrs
          @ ["", "#endif"])}

  fun jitCases (instrs : rinstruction list) : file =
    {path = "runtime/register/jit_cases.h",
     text =
       lines
         (["/* " ^ generated,
           "   The cases of the JIT's walk over a function (runtime/register/jit/compile.c):",
           "   each instruction's operands read as the loop reads them, and its",
           "   emitter called. */"]
          @ List.concat
              (List.map (fn (i : rinstruction) =>
                           let
                             val nf = List.length (fixed i)
                             val letters = ["a", "b", "c", "d"]
                             val reads =
                               List.tabulate (nf, fn k =>
                                 "int32_t " ^ List.nth (letters, k) ^ " = read_i32(code + pc + " ^ Int.toString (1 + 4 * k) ^ ");")
                             val len = Int.toString (1 + 4 * nf)
                             val listReads =
                               case list i of
                                 SOME (_, Registers (k, _)) =>
                                   ["const uint8_t *L = code + pc + " ^ len ^ ";",
                                    "uint32_t n = (uint32_t)" ^ List.nth (letters, k) ^ ";"]
                               | SOME (_, PrimArgs k) =>
                                   ["const uint8_t *L = code + pc + " ^ len ^ ";",
                                    "uint32_t n = prim_arity[" ^ List.nth (letters, k) ^ "];"]
                               | _ => []
                             val args =
                               ["j", "pc"] @ List.tabulate (nf, fn k => List.nth (letters, k))
                               @ (case list i of SOME _ => ["L", "n"] | NONE => [])
                           in
                             ["case ROP_" ^ #name i ^ ": {"]
                             @ IsaGen.indent 4 (reads @ listReads @ ["emit_" ^ #name i ^ "(" ^ commaList args ^ ");", "break;"])
                             @ ["}"]
                           end)
                        instrs))}

  (* Each case of the loop (runtime/register/interp.c) reads its own operands -- the
     fixed ones, and for a list where it begins and how long it is -- moves
     the pc past the instruction and counts it, then does its body and goes
     on to the next (NEXT). CASE and NEXT are the loop's: labels and a
     computed goto, or the cases of a switch. *)
  fun regCases (instrs : rinstruction list) : file =
    {path = "runtime/register/reg_cases.h",
     text =
       lines
         (["/* " ^ generated,
           "   The cases of runtime/register's loop (runtime/register/interp.c), each the body of its",
           "   instruction in src/isa/regs.sml, in the loop's words. */"]
          @ List.concat
              (List.map (fn (i : rinstruction) =>
                           let
                             val nf = List.length (fixed i)
                             val letters = ["a", "b", "c", "d"]
                             val reads =
                               List.tabulate (nf, fn k =>
                                 "int32_t " ^ List.nth (letters, k) ^ " = read_i32(code + pc + " ^ Int.toString (1 + 4 * k) ^ ");")
                             val len = Int.toString (1 + 4 * nf)
                             val (listReads, advance) =
                               case list i of
                                 SOME (_, Registers (k, _)) =>
                                   (["const uint8_t *L = code + pc + " ^ len ^ ";",
                                     "uint32_t n = (uint32_t)" ^ List.nth (letters, k) ^ ";"],
                                    "pc += " ^ len ^ " + 4 * n;")
                               | SOME (_, PrimArgs k) =>
                                   (["const uint8_t *L = code + pc + " ^ len ^ ";",
                                     "uint32_t n = prim_arity[" ^ List.nth (letters, k) ^ "];"],
                                    "pc += " ^ len ^ " + 4 * n;")
                               | _ => ([], "pc += " ^ len ^ ";")
                             val traced =
                               commaList (List.tabulate (3, fn k => if k < nf then List.nth (letters, k) else "0"))
                             (* the census VM's hook at a site that allocates or runs a
                                primitive (runtime/census/census.h; nothing in the stock build): the
                                instruction's own pc, before the prologue moves it *)
                             val census =
                               case #name i of
                                 "TUPLE" => ["CENSUS_SITE(pc, vm->func);"]
                               | "CLOSURE" => ["CENSUS_SITE(pc, vm->func);"]
                               | "CON" => ["CENSUS_SITE(pc, vm->func);"]
                               | "CONN" => ["CENSUS_SITE(pc, vm->func);"]
                               | "NEWEXN" => ["CENSUS_SITE(pc, vm->func);"]
                               | "MKEXN" => ["CENSUS_SITE(pc, vm->func);"]
                               | "PRIM" => ["CENSUS_PRIM(pc, vm->func, a);"]
                               | "PRIMPUSH" => ["CENSUS_PRIM(pc, vm->func, a);"]
                               | _ => []
                           in
                             ["CASE(" ^ #name i ^ ") {"]
                             @ IsaGen.indent 4 (reads @ listReads @ census
                                                @ ["TRACE(ROP_" ^ #name i ^ ", " ^ traced ^ ");",
                                                   advance,
                                                   "count++;"]
                                                @ #body i
                                                @ ["NEXT;"])
                             @ ["}"]
                           end)
                        instrs))}

  (* The labels of the cases, in the order of the opcodes, for the computed
     goto of the loop. *)
  fun regLabels (instrs : rinstruction list) : file =
    {path = "runtime/register/reg_labels.h",
     text =
       lines
         (["/* " ^ generated,
           "   The labels of the cases of runtime/register/reg_cases.h by opcode, for the",
           "   dispatch of runtime/register/interp.c by computed goto. */"]
          @ List.map (fn (i : rinstruction) => "&&L_" ^ #name i ^ ",") instrs)}

  (* ---- the .def file the scripts and the check of the documentation read,
     one line per instruction ---- *)
  fun regsDef (instrs : rinstruction list, fp : int) : file =
    {path = "runtime/register/regs.def",
     text =
       lines
         (["# The register instruction set of runtime/register. " ^ generated,
           "# The description is src/isa/regs.sml, in the language of src/isa/isa.sml.",
           "# fingerprint " ^ IsaGen.hex8 fp,
           "# rbc header " ^ IsaGen.headerEscapes (StackIsa.rbcVersion, fp),
           "# Format:  NAME  OPERANDS  DESCRIPTION",
           "# OPERANDS is '-' or a comma separated list of operand names, a list of",
           "# registers last; each operand, and each register of a list, is encoded as a",
           "# little-endian signed 32-bit integer following the opcode byte.",
           "# An opcode's number is its place in this file, from 0."]
          @ List.map (fn (i : rinstruction) =>
                        IsaGen.pad (#name i, 14)
                        ^ IsaGen.pad (case #operands i of
                                        [] => "-"
                                      | ops => String.concatWith "," (List.map (fn (n, Registers _) => n ^ "..." | (n, PrimArgs _) => n ^ "..." | (n, _) => n) ops), 16)
                        ^ #doc i)
                     instrs)}

  (* ---- the opcodes of the compiler's register target ---- *)

  (* The operands of an instruction that name an entry of a table of the
     program, by their position among its operands: 0 a function, 1 a
     global, 2 a constant (a string constant too). A linker renumbers them
     (Link, docs/plans/incremental-compilation.md, M2); labels are left
     out, since the compiler's code names them symbolically. *)
  fun linkedOperands (i : rinstruction) : string =
    let
      fun kindOf k = case k of K Function => SOME 0 | K Global => SOME 1 | K Constant => SOME 2
                             | K StringConstant => SOME 2 | _ => NONE
      val ops = List.mapPartial (fn (n, (_, k)) => Option.map (fn c => "(" ^ Int.toString n ^ ", " ^ Int.toString c ^ ")")
                                                              (kindOf k))
                                (numbered (#operands i))
    in "[" ^ commaList ops ^ "]" end

  (* ---- what a checker of the code needs (docs/plans/correctness/linting.md,
     D10), which RegCodes carries beside the encoding: none of it is in the
     fingerprint, since none of it changes what a bytecode means ---- *)

  (* the opcode of an instruction, by its name *)
  fun opcodeOf (instrs : rinstruction list, name : string) : int =
    case List.find (fn (_, i : rinstruction) => #name i = name) (numbered instrs) of
      SOME (n, _) => n
    | NONE => raise Bad ("no register instruction " ^ name)

  (* a value, its operands by position *)
  fun valueText (i : rinstruction) (v : value) : string =
    let
      fun at l = case operand (i, l) of SOME (k, _) => Int.toString k | NONE => raise Bad ("register instruction " ^ #name i ^ " has no operand " ^ l)
      fun rep r = Int.toString (repCode r)
    in
      case v of
        Is r => "Is " ^ rep r
      | Like x => "Like " ^ at x
      | ConstOf x => "ConstOf " ^ at x
      | GlobalOf x => "GlobalOf " ^ at x
      | EnvOf x => "EnvOf " ^ at x
      | SlotOf (c, e) => "SlotOf (" ^ at c ^ ", " ^ at e ^ ")"
      | ResultOf x => "ResultOf " ^ at x
      | ReturnOf x => "ReturnOf " ^ at x
      | Returned => "Returned"
      | Left => "Left"
      | UnitOr (x, r) => "UnitOr (" ^ at x ^ ", " ^ rep r ^ ")"
      | ParamsOf x => "ParamsOf " ^ at x
      | CapturesOf x => "CapturesOf " ^ at x
    end

  fun flowName f =
    case f of
      Next => "Next" | Branch => "Branch" | Jump => "Jump" | Call => "Call" | TailCall => "TailCall"
    | Return => "Return" | Raise => "Raise" | Halt => "Halt" | Switch => "Switch"

  (* one opcode's entry a line, each named *)
  fun perOpcode (instrs : rinstruction list) (header : string, entry : rinstruction -> string) : string list =
    let val n = List.length instrs
    in
      ("  val " ^ header ^ " = Vector.fromList")
      :: List.map (fn (k, i : rinstruction) =>
                     (if k = 0 then "    [" else "     ") ^ "(* " ^ #name i ^ " *) " ^ entry i ^ (if k = n - 1 then "]" else ","))
                  (numbered instrs)
    end

  fun checkerTables (instrs : rinstruction list, prims : primitive list) : string list =
    let
      val table = perOpcode instrs
      fun paren s = if CharVector.exists (fn c => c = #" ") s then "(" ^ s ^ ")" else s
      fun role i (_, k) =
        case k of
          Reads v => "Reads " ^ paren (valueText i v)
        | Writes v => "Writes " ^ paren (valueText i v)
        | _ => "Other"
      fun pos i l = case operand (i, l) of SOME (k, _) => Int.toString k | NONE => raise Bad ("register instruction " ^ #name i ^ " has no operand " ^ l)
      fun implicitText i x =
        case x of
          PushesArgs => "PushesArgs"
        | Leaves v => "Leaves " ^ paren (valueText i v)
        | Takes => "Takes"
        | ReadsClosure => "ReadsClosure"
        | MakesClosure l => "MakesClosure " ^ pos i l
        | CallsClosure => "CallsClosure"
        | CallsKnown l => "CallsKnown " ^ pos i l
      fun orderText i x =
        case x of
          Then n => "Then " ^ Int.toString (opcodeOf (instrs, n))
        | Table (l, n) => "Table (" ^ pos i l ^ ", " ^ Int.toString (opcodeOf (instrs, n)) ^ ")"
        | Begins (l, n) => "Begins (" ^ pos i l ^ ", " ^ Int.toString (opcodeOf (instrs, n)) ^ ")"
      fun bracket xs = "[" ^ commaList xs ^ "]"
    in
      ["  (* What a checker of the code needs (src/isa/regs.sml), none of it in",
       "     the fingerprint. What a register an instruction reads must hold, or",
       "     one it writes then holds (RegIsa.value): a representation by",
       "     Low.repCode's numbers, or what the program says of what another",
       "     operand names, by its position; ArgsOf, of a list, each what the",
       "     primitive's type says of its argument of that place (Prims.repsOf). *)",
       "  datatype value =",
       "      Is of int | Like of int | ConstOf of int | GlobalOf of int | EnvOf of int | SlotOf of int * int",
       "    | ResultOf of int | ReturnOf of int | Returned | Left | UnitOr of int * int",
       "    | ParamsOf of int | CapturesOf of int | ArgsOf of int",
       "  (* whether an operand is a register the instruction reads or writes *)",
       "  datatype role = Reads of value | Writes of value | Other",
       "  (* what it does beside its operands (RegIsa.implicit): the function",
       "     MakesClosure and CallsKnown name, by its position *)",
       "  datatype implicit =",
       "      PushesArgs | Leaves of value | Takes | ReadsClosure | MakesClosure of int | CallsClosure | CallsKnown of int",
       "  (* what must come after it (RegIsa.order): an opcode right after it; as",
       "     many of an opcode as the count at a position says; the code at the",
       "     label at a position beginning with an opcode *)",
       "  datatype order = Then of int | Table of int * int | Begins of int * int",
       "  (* where control goes after it (Isa.flow), and what it does to the handlers *)",
       "  datatype flow = Next | Branch | Jump | Call | TailCall | Return | Raise | Halt | Switch",
       "  datatype handlers = Keeps | Installs | Removes",
       "  (* each opcode's operands before its list, by position *)"]
      @ table ("roles : role list vector", fn i => bracket (List.map (role i) (fixed i)))
      @ ["  (* what each register of its list holds, which it reads *)"]
      @ table ("listHolds : value option vector",
               fn i => case list i of
                         SOME (_, Registers (_, v)) => "SOME " ^ paren (valueText i v)
                       | SOME (_, PrimArgs k) => "SOME (ArgsOf " ^ Int.toString k ^ ")"
                       | _ => "NONE")
      @ ["  (* what each does beside its operands *)"]
      @ table ("implicit : implicit list vector", fn i => bracket (List.map (implicitText i) (#implicit i)))
      @ ["  (* what must come after each *)"]
      @ table ("order : order list vector", fn i => bracket (List.map (orderText i) (#order i)))
      @ ["  val flow : flow vector = Vector.fromList [" ^ commaList (List.map (fn i : rinstruction => flowName (#flow i)) instrs) ^ "]",
         "  val raises : bool vector = Vector.fromList ["
         ^ commaList (List.map (fn i : rinstruction => if #raises i then "true" else "false") instrs) ^ "]",
         "  val handlers : handlers vector = Vector.fromList ["
         ^ commaList (List.map (fn i : rinstruction => case #handlers i of Keeps => "Keeps" | Installs => "Installs" | Removes => "Removes") instrs)
         ^ "]",
         "  (* whether the primitive it names must be an image primitive (SOME",
         "     true), must not be one (SOME false), or is either, or none (NONE) *)",
         "  val imageOnly : bool option vector = Vector.fromList ["
         ^ commaList (List.map (fn i : rinstruction => case #primitives i of Images => "SOME true" | NotImages => "SOME false" | AnyPrimitive => "NONE") instrs)
         ^ "]",
         "  (* the image primitives (Isa.imagePrimitive): those that save or restore",
         "     an image, or may make the world another or the fiber that runs, which",
         "     PRIMPUSH calls *)",
         "  val imagePrims = [" ^ commaList (List.map (fn p : primitive => "\"" ^ #name p ^ "\"") (List.filter imagePrimitive prims)) ^ "]"]
    end

  fun regcodesSml (instrs : rinstruction list, prims : primitive list, fp : int) : file =
    let val is = numbered instrs
    in
      {path = "lib/compiler/backend/regcodes.sml",
       text =
         lines
           (["(* " ^ generated ^ " *)",
             "structure RegCodes =",
             "struct",
             "  (* the fingerprint of the register instruction set, which its .rbc",
             "     carries; the layout's version is the stack bytecode's *)",
             "  val fingerprint = " ^ Int.toString fp,
             "  val fingerprintHex = \"" ^ IsaGen.hex8 fp ^ "\""]
            @ List.map (fn (n, i : rinstruction) => "  val " ^ #name i ^ " = " ^ Int.toString n) is
            @ ["  val count = " ^ Int.toString (List.length instrs),
               "  val names = Vector.fromList [" ^ commaList (List.map (fn i : rinstruction => "\"" ^ #name i ^ "\"") instrs) ^ "]",
               "  (* each opcode's operands that name a function (0), a global (1) or",
               "     a constant (2), by position: what a linker renumbers *)",
               "  val linked : (int * int) list vector = Vector.fromList [" ^ commaList (List.map linkedOperands instrs) ^ "]",
               "  (* each opcode's operands before its list, by kind (the loader's RK_",
               "     numbers: a label " ^ Int.toString (kindNumber (K Label)) ^ ", a handler's label "
               ^ Int.toString (kindNumber (K HandlerLabel)) ^ "); the operand that",
               "     says how long its list is, ~1 for none; and whether that operand",
               "     names a primitive, whose arity it is: what reading the code back",
               "     needs (UnitFile) *)",
               "  val kindLabel = " ^ Int.toString (kindNumber (K Label)),
               "  val kindHandlerLabel = " ^ Int.toString (kindNumber (K HandlerLabel)),
               "  val operandKinds : int list vector = Vector.fromList ["
               ^ commaList (List.map (fn i => "[" ^ commaList (List.map (fn (_, k) => Int.toString (kindNumber k)) (fixed i)) ^ "]") instrs)
               ^ "]",
               "  val listAt : int vector = Vector.fromList ["
               ^ commaList (List.map (fn i => case list i of
                                                SOME (_, Registers (k, _)) => Int.toString k
                                              | SOME (_, PrimArgs k) => Int.toString k
                                              | _ => "~1") instrs) ^ "]",
               "  val listPrim : bool vector = Vector.fromList ["
               ^ commaList (List.map (fn i => case list i of SOME (_, PrimArgs _) => "true" | _ => "false") instrs) ^ "]",
               ""]
            @ checkerTables (instrs, prims)
            @ ["end"])}
    end

  fun files (instrs : rinstruction list, prims : primitive list) : file list =
    let
      val () = RegIsa.check instrs
      val fp = fingerprint (instrs, prims)
    in
      [regsDef (instrs, fp), regopsH (instrs, fp), regCases instrs, regLabels instrs, jitEmitH instrs, jitCases instrs,
       regcodesSml (instrs, prims, fp)]
    end
end
