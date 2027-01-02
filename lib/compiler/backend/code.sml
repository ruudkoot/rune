(* The code of a program as the targets make it (docs/ir.md): each
   function's instructions in order, as opcodes and operands, with labels
   where jumps go and positions where the source changes, and the tables the
   program's file has -- constants, globals, files and the frames of inlined
   functions -- which Emit writes. Stack and Regs make it from Low. *)
structure Code =
struct
  open Literal

  (* An operand of Ops: a number, or a label whose offset it is. *)
  datatype operand = I of int | L of int

  (* What the variables of Low have to do with the registers of the
     instructions after it, up to the next: Regs says it where the check of
     the code reads it (noting; RegVerify). A variable is its number in its
     function. A note is no code, and none is left once the stage's check has
     run (unnoted). *)
  datatype note =
      Takes of int * (int * int) list     (* as the function begins: how many variables it has, and
                                             each register a parameter is in, with the parameter *)
    | Reads of (int * int) list           (* they read each register for the variable *)
    | Makes of int * int                  (* they leave the variable in the register *)
    | Gives of (int * int * int) list     (* a jump's arguments are where they go: each register
                                             holds the third, and is the second from here on *)

  datatype item =
      Op of int * int list                (* opcode, immediate operands *)
    | Ops of int * operand list           (* opcode, operands of which any may be a label *)
    | OpLab of int * int                  (* opcode with one label operand *)
    | OpLabImm of int * int * int         (* opcode with a label operand, then an immediate *)
    | Lab of int
    | Pos of int * int * int * int        (* file, line, column of what follows, and the inlined
                                             frames it is in (inlineIdx) *)
    | Note of note

  (* The bytes an item takes in the code (Emit) *)
  fun itemSize (Op (_, args)) = 1 + 4 * List.length args
    | itemSize (Ops (_, args)) = 1 + 4 * List.length args
    | itemSize (OpLab _) = 5
    | itemSize (OpLabImm _) = 9
    | itemSize (Lab _) = 0
    | itemSize (Pos _) = 0
    | itemSize (Note _) = 0

  (* What the register target says of a function beside its code
     (docs/bytecode.md, The representations; docs/plans/jit.md, M8): its
     arity, what each of its registers holds (Low.repCode, nlocals of
     them), its blocks -- each by its label and the registers of its
     parameters -- and the labels of its loop heads; and, for a check of
     the code (RegVerify), what Lower declares of it: what it returns, and
     what each slot of the environment of a closure of it holds. The stack
     target says nothing (NONE). A program's file has the first four
     (Emit); a unit's file all of them (UnitFile). *)
  type meta = {arity : int, reps : int list, blocks : (int * int list) list, loops : int list,
               result : int, captures : int list}
  type func = {id : int, nlocals : int, code : item list, name : string, meta : meta option}

  (* What a unit's code expects of the units before it, which the link
     holds them to (the register target's; empty where not): of each
     function it calls and has not -- an import, by its index here -- how
     many arguments it passes, the representations it passes at each place
     and those it takes the result as; of each global, the representations
     it reads it as (nglobals of them, or none). A representation set is a
     mask, bit r for Low.repCode r. *)
  type expects = {calls : (int * int * int list * int) list, reads : int list}
  val expectsNothing : expects = {calls = [], reads = []}

  (* nlabels: the labels of the program are numbered from 0 up to it;
     globalReps: what each global holds, as Lower declares it (Low.repCode,
     nglobals of them), where the register target says ([] where not). *)
  type program = {consts : const list, nglobals : int, funcs : func list, files : string list,
                  inlines : (string * int * int * int * int) list, nlabels : int, globalReps : int list,
                  expects : expects}

  (* whether the code being made is to have notes, and a program without
     them *)
  val noting = ref false
  val () = CompilerState.cellRoot ("Code.noting", noting)
  fun isNote (Note _) = true
    | isNote _ = false
  fun unnotedFunc ({id, nlocals, code, name, meta} : func) : func =
    {id = id, nlocals = nlocals, code = List.filter (not o isNote) code, name = name, meta = meta}
  fun unnoted ({consts, nglobals, funcs, files, inlines, nlabels, globalReps, expects} : program) : program =
    {consts = consts, nglobals = nglobals, funcs = List.map unnotedFunc funcs, files = files, inlines = inlines,
     nlabels = nlabels, globalReps = globalReps, expects = expects}

  (* ---------------------------------------------------------------- *)
  (* The tables of the program being made.                              *)

  val consts : const list ref = ref []
  val () = CompilerState.cellRoot ("Code.consts", consts)
  val nconsts = ref 0
  val () = CompilerState.cellRoot ("Code.nconsts", nconsts)
  val constIndex : int StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Code.constIndex", constIndex)
  val globals : int IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Code.globals", globals)
  val nglobals = ref 0
  val () = CompilerState.cellRoot ("Code.nglobals", nglobals)
  val nextLabel = ref 0
  val () = CompilerState.cellRoot ("Code.nextLabel", nextLabel)
  val () = Pass.counter nextLabel
  (* The source files positions refer to, in the order they were first seen;
     an index into this is what the line table holds. *)
  val files : string list ref = ref []
  val () = CompilerState.cellRoot ("Code.files", files)
  val nfiles = ref 0
  val () = CompilerState.cellRoot ("Code.nfiles", nfiles)
  val fileIndex : int StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Code.fileIndex", fileIndex)
  (* The file numbered last, since positions come file by file. *)
  val lastFile : (string * int) option ref = ref NONE
  val () = CompilerState.cellRoot ("Code.lastFile", lastFile)

  (* The inlined frames the positions name (Low.pos), each once, numbered
     from 1: a function's name, the file, line and column it was called
     from -- 0, 0, 0 where it was called in tail position -- and the frame
     that call is in (0: none). Latest first. *)
  val inlines : (string * int * int * int * int) list ref = ref []
  val () = CompilerState.cellRoot ("Code.inlines", inlines)
  val ninlines = ref 0
  val () = CompilerState.cellRoot ("Code.ninlines", ninlines)
  val inlineIndex : int StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Code.inlineIndex", inlineIndex)
  val lastInline : ({name : string, site : Source.span option} list * int list * int) ref = ref ([], [], 0)
  val () = CompilerState.cellRoot ("Code.lastInline", lastInline)

  (* what inlineIndex knows a frame by *)
  fun inlineKey (name, f, line, col, parent) : string =
    String.concatWith ":" [name, Int.toString f, Int.toString line, Int.toString col, Int.toString parent]

  fun reset () =
    (consts := []; nconsts := 0; constIndex := StringMap.empty;
     globals := IntMap.empty; nglobals := 0; nextLabel := 0;
     files := []; nfiles := 0; fileIndex := StringMap.empty; lastFile := NONE;
     inlines := []; ninlines := 0; inlineIndex := StringMap.empty; lastInline := ([], [], 0))

  fun fileIdx (name : string) : int =
    case !lastFile of
      SOME (n, i) => if n = name then i else fileIdx' name
    | NONE => fileIdx' name
  and fileIdx' name =
    let
      val i =
        case StringMap.find (!fileIndex, name) of
          SOME i => i
        | NONE =>
          let val i = !nfiles
          in files := name :: !files; nfiles := i + 1;
             fileIndex := StringMap.insert (!fileIndex, name, i); i
          end
    in
      lastFile := SOME (name, i); i
    end

  (* The number of a chain of inlined frames, innermost first; 0 for none. A
     call site the source was not loaded for is left out. The last chain
     asked for is kept, with the number of it and of each chain it ends in,
     and how many they are: the positions of inlined code come in runs, and
     a chain ends mostly as the last did, so that only the frames before
     that end are looked up. The end is looked for from the innermost frame
     on, the two chains cut to one length, after 0, 1, 3, 7, ... frames: a
     chain costs little more than a walk of it, however deep. A recursion
     that the inliner unrolls has a frame for each time round (hamlet's
     rewriteDatBind 2,387 at -O2 with an inline size of 17, where looking up
     every frame was 70% of the compile; ir-and-optimization M22). *)
  fun inlineIdx (frames : {name : string, site : Source.span option} list) : int = inlineNumber true frames
  (* the number of a chain already there, for the native back end, which
     reads positions after the code is made *)
  and inlineFound frames : int option = case inlineNumber false frames of ~1 => NONE | i => SOME i
  (* its number, with what is not in the tables added, or else ~1 where it
     is not in them: the chains that end in a chain not there are not either *)
  and inlineNumber (add : bool) (frames : {name : string, site : Source.span option} list) : int =
    case frames of
      [] => 0
    | _ =>
        let
          val (last, numbers, m) =
            case !lastInline of
              (_, ~1 :: _, _) => if add then ([], [], 0) else !lastInline   (* last looked for, and not there *)
            | given => given
          val n = List.length frames
          (* rest and last, with its numbers, of one length; passed, the
             frames of rest gone by, the last first; try more to go by
             before the ends are compared again *)
          fun ends (rest, last, numbers, passed, try, next) =
            if try = 0 andalso rest = last then numbered (passed, numbers)
            else
              case (rest, last, numbers) of
                (f :: rest, _ :: last, _ :: numbers) =>
                  if try = 0 then ends (rest, last, numbers, f :: passed, next, 2 * next + 1)
                  else ends (rest, last, numbers, f :: passed, try - 1, next)
              | _ => numbered (passed, [])
          and longer (rest, k, passed) =
            if k <= 0 then ends (rest, List.drop (last, Int.max (m - n, 0)), List.drop (numbers, Int.max (m - n, 0)), passed, 0, 0)
            else longer (tl rest, k - 1, hd rest :: passed)
          and numbered (passed, numbers) =
            List.foldl (fn (f, numbers) => inlineRow (add, f, case numbers of i :: _ => i | [] => 0) :: numbers) numbers passed
          val numbers = longer (frames, n - m, [])
        in lastInline := (frames, numbers, n); hd numbers end
  (* the number of the frame given, in the chain of the number parent *)
  and inlineRow (add, {name, site}, parent) =
    let
      fun row (f, line, col) =
        let val key = inlineKey (name, f, line, col, parent)
        in
          case StringMap.find (!inlineIndex, key) of
            SOME i => i
          | NONE =>
              if not add then ~1
              else
              let val i = !ninlines + 1
              in
                ninlines := i; inlines := (name, f, line, col, parent) :: !inlines;
                inlineIndex := StringMap.insert (!inlineIndex, key, i); i
              end
        end
    in
      case site of
        NONE => row (0, 0, 0)
      | SOME sp =>
          case Source.lineColOf sp of
            NONE => parent
          | SOME (file, line, col) =>
              if add then row (fileIdx file, line, col)
              else case StringMap.find (!fileIndex, file) of SOME f => row (f, line, col) | NONE => ~1
    end

  fun newLabel () = let val l = !nextLabel in nextLabel := l + 1; l end

  fun constKey c =
    case c of
      CInt i => "i:" ^ IntInf.toString i
    | CWord w => "w:" ^ IntInf.toString w
    | CInt64 i => "I:" ^ IntInf.toString i
    | CWord64 w => "W:" ^ IntInf.toString w
    | CReal r => "r:" ^ r
    | CString s => "s:" ^ s
    | CChar c => "c:" ^ Int.toString c

  fun constIdx c =
    let val key = constKey c
    in
      case StringMap.find (!constIndex, key) of
        SOME i => i
      | NONE =>
        let val i = !nconsts
        in consts := c :: !consts; nconsts := i + 1; constIndex := StringMap.insert (!constIndex, key, i); i end
    end

  fun globalIdx g =
    case IntMap.find (!globals, g) of
      SOME i => i
    | NONE => let val i = !nglobals in globals := IntMap.insert (!globals, g, i); nglobals := i + 1; i end

  fun primIdx name =
    case Prims.find name of
      SOME (i, _) => i
    | NONE => Error.bug ("unknown primitive " ^ name)

  (* The names of the opcodes a dump shows: the stack bytecode's, or the
     register bytecode's where the program is of that (Regs). *)
  val opcodeNames = ref Opcodes.names
  val () = CompilerState.cellRoot ("Code.opcodeNames", opcodeNames)

  fun itemToString it =
    case it of
      Op (opc, args) => "    " ^ Vector.sub (!opcodeNames, opc) ^ " " ^ String.concatWith " " (List.map Int.toString args)
    | Ops (opc, args) =>
        "    " ^ Vector.sub (!opcodeNames, opc) ^ " "
        ^ String.concatWith " " (List.map (fn I n => Int.toString n | L l => "L" ^ Int.toString l) args)
    | OpLab (opc, l) => "    " ^ Vector.sub (!opcodeNames, opc) ^ " L" ^ Int.toString l
    | OpLabImm (opc, l, i) => "    " ^ Vector.sub (!opcodeNames, opc) ^ " L" ^ Int.toString l ^ " " ^ Int.toString i
    | Lab l => "  L" ^ Int.toString l ^ ":"
    | Pos (f, l, c, i) =>
        "  ; " ^ Int.toString f ^ ":" ^ Int.toString l ^ ":" ^ Int.toString c ^ (if i = 0 then "" else " inlined " ^ Int.toString i)
    | Note _ => ""   (* (none is shown: dump) *)

  (* The instructions of a program, for --pass-stats. *)
  fun size ({funcs, ...} : program) : int =
    List.foldl (fn ({code, ...} : func, n) =>
                  List.foldl (fn (Lab _, n) => n | (Pos _, n) => n | (Note _, n) => n | (_, n) => n + 1) n code) 0 funcs

  fun dump (p : program) : string =
    let
      fun const (c, (acc, i)) = ("const " ^ Int.toString i ^ " = " ^ Literal.toKindString c ^ "\n" :: acc, i + 1)
      val cs = String.concat (List.rev (#1 (List.foldl const ([], 0) (#consts p))))
      val fs = String.concat (List.map (fn f => "function " ^ Int.toString (#id f) ^ " " ^ #name f ^ " (locals " ^ Int.toString (#nlocals f) ^ ")\n" ^
                                           String.concat (List.map (fn it => itemToString it ^ "\n") (#code (unnotedFunc f)))) (#funcs p))
    in cs ^ "globals " ^ Int.toString (#nglobals p) ^ "\n" ^ fs end
end
