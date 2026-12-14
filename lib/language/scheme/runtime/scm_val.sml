(* Core Scheme runtime value representation, canonical numeric constructors,
   symbol interning, `eq?`/`eqv?`, and GC-safe lazy object identity
   (docs/plans/language/scheme.md, D19-D22, M7).

   Constructor tag indices on real_num, scm_val, proc_val, winder,
   cont_val, and promise_state follow Rune's strict lexicographic
   tag ordering and are mirrored identically by the lowering pass.

   Alphabetical constructor tags on `real_num` (`0..3`):
     0 = RBig, 1 = RFix, 2 = RFlo, 3 = RRat

   Alphabetical constructor tags on `scm_val` (`0..28`):
     0  = Big        10 = Eof        20 = Promise
     1  = Bool       11 = Fix        21 = Rat
     2  = Box        12 = Flo        22 = Record
     3  = Bytevec    13 = Hashtab    23 = Str
     4  = Char       14 = MultiVal   24 = Sym
     5  = Comp       15 = Nil        25 = Syntax
     6  = Cond       16 = Pair       26 = Uninit
     7  = Cont       17 = Param      27 = Vec
     8  = EnumSet    18 = Port       28 = Void
     9  = Env        19 = Proc

   Alphabetical constructor tags on `proc_val` (`0..6`):
     0 = CaseLam, 1 = Proc0, 2 = Proc1, 3 = Proc2, 4 = Proc3, 5 = Proc4, 6 = ProcN

   Alphabetical constructor tags on `winder` (`0`):
     0 = Winder

   Alphabetical constructor tags on `cont_val` (`0`):
     0 = ContVal

   Alphabetical constructor tags on `promise_state` (`0..1`):
     0 = PromiseDone, 1 = PromiseLazy

   Area: Languages *)
signature SCM_VAL =
sig
  (* ---- Core runtime value datatypes ---- *)

  (* Real component of a Scheme complex number, preserving exactness. *)
  datatype real_num =
      RBig of IntInf.int
    | RFix of int
    | RFlo of real
    | RRat of Rational.t

  (* Canonical Scheme runtime value with flat `Fix` and `Flo` constructors.

     `Pair` holds two mutable `ref` cells and a mutability flag; `MultiVal`
     carries 0 or >= 2 values; `Env` and `Syntax` carry opaque `exn` payloads. *)
  datatype scm_val =
      Big of IntInf.int
    | Bool of bool
    | Box of scm_val ref
    | Bytevec of Word8Array.array * bool
    | Char of int
    | Comp of real_num * real_num
    | Cond of scm_val vector
    | Cont of cont_val
    | EnumSet of enum_universe * bool vector
    | Env of exn
    | Eof
    | Fix of int
    | Flo of real
    | Hashtab of hashtable_state
    | MultiVal of scm_val vector
    | Nil
    | Pair of scm_val ref * scm_val ref * bool
    | Param of int * scm_val ref * proc_val option
    | Port of port_state
    | Proc of proc_val
    | Promise of promise_state ref
    | Rat of Rational.t
    | Record of rtd * scm_val array
    | Str of int array * bool
    | Sym of int * string
    | Syntax of exn
    | Uninit
    | Vec of scm_val array * bool
    | Void

  (* CPS procedure representation (`D22`: specialized `0..4`-arg entries,
     packed variadic `ProcN`, and 6-slot `CaseLam`). *)
  and proc_val =
      CaseLam of proc_val * proc_val * proc_val * proc_val * proc_val * proc_val
    | Proc0 of (scm_val -> unit) -> unit
    | Proc1 of ((scm_val -> unit) * scm_val) -> unit
    | Proc2 of ((scm_val -> unit) * scm_val * scm_val) -> unit
    | Proc3 of ((scm_val -> unit) * scm_val * scm_val * scm_val) -> unit
    | Proc4 of ((scm_val -> unit) * scm_val * scm_val * scm_val * scm_val) -> unit
    | ProcN of ((scm_val -> unit) * scm_val vector) -> unit

  (* Active `dynamic-wind` frame: `(winderId, beforeProc, afterProc)`. *)
  and winder =
      Winder of int * proc_val * proc_val

  (* Reified multi-shot continuation capturing `(k, winders, handlers, params)`. *)
  and cont_val =
      ContVal of (scm_val -> unit) * winder list * proc_val list * (int * scm_val ref) list

  (* R7RS iterative `delay-force` promise state. *)
  and promise_state =
      PromiseDone of scm_val
    | PromiseLazy of proc_val

  (* Unified R6RS and R7RS/SRFI-9 record type descriptor. *)
  and rtd = Rtd of {
    id : int,
    name : string,
    uid : string option,
    sealed : bool,
    opaque : bool,
    parent : rtd option,
    fields : (string * bool) vector,
    totalFields : int,
    parentCount : int
  }

  (* Record constructor descriptor. *)
  and rcd = Rcd of {
    rtd : rtd,
    parentRcd : rcd option,
    protocol : proc_val option
  }

  (* Transcoder character encoding. *)
  and port_codec =
      CodecLatin1
    | CodecUtf8
    | CodecUtf16

  (* Transcoder end-of-line normalization style. *)
  and port_eol =
      EolNone
    | EolLf
    | EolCr
    | EolCrlf
    | EolNel
    | EolCrnel
    | EolLs

  (* Transcoder decoding/encoding error handling mode. *)
  and port_err_mode =
      ErrIgnore
    | ErrRaise
    | ErrReplace

  (* Port transcoder specification. *)
  and transcoder = Transcoder of {
    codec : port_codec,
    eolStyle : port_eol,
    errorMode : port_err_mode
  }

  (* Port direction. *)
  and port_dir =
      PortIn
    | PortOut
    | PortInOut

  (* Port buffer mode. *)
  and buffer_mode =
      BufNone
    | BufLine
    | BufBlock

  (* Custom port callback bundle. *)
  and custom_port_ops = CustomPortOps of {
    readFn : (Word8Array.array * int * int -> int) option,
    writeFn : (Word8Vector.vector * int * int -> int) option,
    readStrFn : (int array * int * int -> int) option,
    writeStrFn : (int array * int * int -> int) option,
    getPosFn : (unit -> int) option,
    setPosFn : (int -> unit) option,
    closeFn : (unit -> unit) option
  }

  (* Mutable backing store of a Scheme port. *)
  and port_backing =
      BackStdIn
    | BackStdOut
    | BackStdErr
    | BackFile of {
        fd : Posix.IO.file_desc,
        path : string
      }
    | BackBytesIn of {
        bytes : Word8Vector.vector,
        cursor : int ref
      }
    | BackBytesOut of {
        chunks : Word8Vector.vector list ref,
        len : int ref
      }
    | BackStrIn of {
        codes : int array,
        cursor : int ref
      }
    | BackStrOut of {
        chunks : int list list ref,
        len : int ref
      }
    | BackCustomBin of custom_port_ops
    | BackCustomTxt of custom_port_ops
    | BackTranscoded of {
        inner : port_state,
        transcoder : transcoder,
        utf16Little : bool option ref,
        pendingCR : bool ref
      }

  (* Runtime Scheme port object. *)
  and port_state = PortState of {
    id : int,
    name : string,
    dir : port_dir,
    textual : bool,
    closed : bool ref,
    transcoder : transcoder option,
    bufferMode : buffer_mode ref,
    pos : int ref,
    lookaheadBytes : Word8.word list ref,
    lookaheadChars : int list ref,
    pendingCR : bool ref,
    backing : port_backing
  }

  (* Hash table lookup mode. *)
  and hashtab_kind =
      HtEq
    | HtEqv
    | HtGeneric of proc_val * proc_val

  (* Mutable Scheme hash table state. *)
  and hashtable_state = HashtabState of {
    id : int,
    kind : hashtab_kind,
    mutable : bool,
    buckets : (scm_val * scm_val) list array ref,
    size : int ref
  }

  (* R6RS enumeration universe. *)
  and enum_universe = EnumUniverse of {
    id : int,
    symbols : string vector,
    indexMap : int StringMap.map
  }

  (* ---- Fixnum bounds and numeric canonicalization ---- *)

  (* Width in bits of immediate fixnums (`63` on Rune VMs). *)
  val fixnumWidth : int

  (* Minimum immediate fixnum as `IntInf.int` (`-2^62`). *)
  val fixMin : IntInf.int

  (* Maximum immediate fixnum as `IntInf.int` (`2^62 - 1`). *)
  val fixMax : IntInf.int

  (* `fitsFixnum z` is `true` iff `z` fits in a 63-bit signed fixnum. *)
  val fitsFixnum : IntInf.int -> bool

  (* `intInfToVal z` returns `Fix` when `z` fits in 63 bits, else `Big z`. *)
  val intInfToVal : IntInf.int -> scm_val

  (* `ratToVal q` normalizes `q` to `Fix`, `Big`, or `Rat q`. *)
  val ratToVal : Rational.t -> scm_val

  (* `realNumToVal r` projects a `real_num` to canonical `scm_val`. *)
  val realNumToVal : real_num -> scm_val

  (* `valToRealNum v` converts real `scm_val` (`Fix`/`Big`/`Rat`/`Flo`) to `SOME r`, else `NONE`. *)
  val valToRealNum : scm_val -> real_num option

  (* `isExactZeroReal r` is `true` iff `r` is exact `0`. *)
  val isExactZeroReal : real_num -> bool

  (* `makeComp (re, im)` constructs a canonical complex or real `scm_val`,
     collapsing to real only when `im` is exact `0`. *)
  val makeComp : real_num * real_num -> scm_val

  (* ---- Symbols, strings, pairs, lists, vectors, and truthiness ---- *)

  (* `internSym name` interns symbol `name` in the global symbol table. *)
  val internSym : string -> scm_val

  (* `symId v` returns the integer symbol id of `Sym (id, _)`, or `~1` otherwise. *)
  val symId : scm_val -> int

  (* `symName v` returns the UTF-8 spelling of `Sym (_, s)`, or `""` otherwise. *)
  val symName : scm_val -> string

  (* `makeStr (s, mutable)` decodes UTF-8 string `s` into a Scheme `Str`. *)
  val makeStr : string * bool -> scm_val

  (* `strToUtf8 arr` encodes scalar array `arr` into a UTF-8 `string`. *)
  val strToUtf8 : int array -> string

  (* `cons (a, d)` allocates a mutable Scheme pair. *)
  val cons : scm_val * scm_val -> scm_val

  (* `consImm (a, d)` allocates an immutable Scheme pair. *)
  val consImm : scm_val * scm_val -> scm_val

  (* `listToSml v` converts a proper finite list to `SOME xs`, returning `NONE`
     on improper or cyclic lists. *)
  val listToSml : scm_val -> scm_val list option

  (* `smlToList xs` builds a mutable proper Scheme list from `xs`. *)
  val smlToList : scm_val list -> scm_val

  (* `smlToListImm xs` builds an immutable proper Scheme list from `xs`. *)
  val smlToListImm : scm_val list -> scm_val

  (* `isTruthy v` is `false` only for `Bool false`, and `true` for all other
     values including `Nil`. *)
  val isTruthy : scm_val -> bool

  (* `freshPortId ()`, `freshHashtabId ()`, `freshRtdId ()`, `freshEnumId ()`,
     `freshParamId ()` allocate monotonic subsystem identifiers. *)
  val freshPortId : unit -> int
  val freshHashtabId : unit -> int
  val freshRtdId : unit -> int
  val freshEnumId : unit -> int
  val freshParamId : unit -> int

  (* ---- Equality, GC-safe lazy object IDs, and tags ---- *)

  (* `eq (a, b)` implements Scheme `eq?`. *)
  val eq : scm_val * scm_val -> bool

  (* `eqvReal (a, b)` implements IEEE-754 `eqv?` on `real` (signed-zero and NaN aware). *)
  val eqvReal : real * real -> bool

  (* `eqv (a, b)` implements Scheme `eqv?`. *)
  val eqv : scm_val * scm_val -> bool

  (* `lazyObjId v` returns a deterministic monotonic positive ID for `v`.

     IDs are assigned lazily via a GC-safe `ptr_eq` bucketed side table without
     ever hashing raw memory addresses. *)
  val lazyObjId : scm_val -> int

  (* `objTag v` returns the alphabetical constructor tag `0..28` of `v`. *)
  val objTag : scm_val -> int

  (* `formatSimple v` formats `v` safely for error messages and diagnostics. *)
  val formatSimple : scm_val -> string
end

(* Implements: SCM_VAL *)
structure ScmVal :> SCM_VAL =
struct
  datatype real_num =
      RBig of IntInf.int
    | RFix of int
    | RFlo of real
    | RRat of Rational.t

  datatype scm_val =
      Big of IntInf.int
    | Bool of bool
    | Box of scm_val ref
    | Bytevec of Word8Array.array * bool
    | Char of int
    | Comp of real_num * real_num
    | Cond of scm_val vector
    | Cont of cont_val
    | EnumSet of enum_universe * bool vector
    | Env of exn
    | Eof
    | Fix of int
    | Flo of real
    | Hashtab of hashtable_state
    | MultiVal of scm_val vector
    | Nil
    | Pair of scm_val ref * scm_val ref * bool
    | Param of int * scm_val ref * proc_val option
    | Port of port_state
    | Proc of proc_val
    | Promise of promise_state ref
    | Rat of Rational.t
    | Record of rtd * scm_val array
    | Str of int array * bool
    | Sym of int * string
    | Syntax of exn
    | Uninit
    | Vec of scm_val array * bool
    | Void

  and proc_val =
      CaseLam of proc_val * proc_val * proc_val * proc_val * proc_val * proc_val
    | Proc0 of (scm_val -> unit) -> unit
    | Proc1 of ((scm_val -> unit) * scm_val) -> unit
    | Proc2 of ((scm_val -> unit) * scm_val * scm_val) -> unit
    | Proc3 of ((scm_val -> unit) * scm_val * scm_val * scm_val) -> unit
    | Proc4 of ((scm_val -> unit) * scm_val * scm_val * scm_val * scm_val) -> unit
    | ProcN of ((scm_val -> unit) * scm_val vector) -> unit

  and winder =
      Winder of int * proc_val * proc_val

  and cont_val =
      ContVal of (scm_val -> unit) * winder list * proc_val list * (int * scm_val ref) list

  and promise_state =
      PromiseDone of scm_val
    | PromiseLazy of proc_val

  and rtd = Rtd of {
    id : int,
    name : string,
    uid : string option,
    sealed : bool,
    opaque : bool,
    parent : rtd option,
    fields : (string * bool) vector,
    totalFields : int,
    parentCount : int
  }

  and rcd = Rcd of {
    rtd : rtd,
    parentRcd : rcd option,
    protocol : proc_val option
  }

  and port_codec =
      CodecLatin1
    | CodecUtf8
    | CodecUtf16

  and port_eol =
      EolNone
    | EolLf
    | EolCr
    | EolCrlf
    | EolNel
    | EolCrnel
    | EolLs

  and port_err_mode =
      ErrIgnore
    | ErrRaise
    | ErrReplace

  and transcoder = Transcoder of {
    codec : port_codec,
    eolStyle : port_eol,
    errorMode : port_err_mode
  }

  and port_dir =
      PortIn
    | PortOut
    | PortInOut

  and buffer_mode =
      BufNone
    | BufLine
    | BufBlock

  and custom_port_ops = CustomPortOps of {
    readFn : (Word8Array.array * int * int -> int) option,
    writeFn : (Word8Vector.vector * int * int -> int) option,
    readStrFn : (int array * int * int -> int) option,
    writeStrFn : (int array * int * int -> int) option,
    getPosFn : (unit -> int) option,
    setPosFn : (int -> unit) option,
    closeFn : (unit -> unit) option
  }

  and port_backing =
      BackStdIn
    | BackStdOut
    | BackStdErr
    | BackFile of {
        fd : Posix.IO.file_desc,
        path : string
      }
    | BackBytesIn of {
        bytes : Word8Vector.vector,
        cursor : int ref
      }
    | BackBytesOut of {
        chunks : Word8Vector.vector list ref,
        len : int ref
      }
    | BackStrIn of {
        codes : int array,
        cursor : int ref
      }
    | BackStrOut of {
        chunks : int list list ref,
        len : int ref
      }
    | BackCustomBin of custom_port_ops
    | BackCustomTxt of custom_port_ops
    | BackTranscoded of {
        inner : port_state,
        transcoder : transcoder,
        utf16Little : bool option ref,
        pendingCR : bool ref
      }

  and port_state = PortState of {
    id : int,
    name : string,
    dir : port_dir,
    textual : bool,
    closed : bool ref,
    transcoder : transcoder option,
    bufferMode : buffer_mode ref,
    pos : int ref,
    lookaheadBytes : Word8.word list ref,
    lookaheadChars : int list ref,
    pendingCR : bool ref,
    backing : port_backing
  }

  and hashtab_kind =
      HtEq
    | HtEqv
    | HtGeneric of proc_val * proc_val

  and hashtable_state = HashtabState of {
    id : int,
    kind : hashtab_kind,
    mutable : bool,
    buckets : (scm_val * scm_val) list array ref,
    size : int ref
  }

  and enum_universe = EnumUniverse of {
    id : int,
    symbols : string vector,
    indexMap : int StringMap.map
  }

  (* ---- Fixnum bounds ---- *)

  val fixnumWidth : int =
    case Int.precision of
      SOME p => p
    | NONE => 63

  val fixMax : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, Word.fromInt 62), IntInf.fromInt 1)

  val fixMin : IntInf.int =
    case Int.minInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.~ (IntInf.<< (IntInf.fromInt 1, Word.fromInt 62))

  fun fitsFixnum (z : IntInf.int) : bool =
    IntInf.>= (z, fixMin) andalso IntInf.<= (z, fixMax)

  fun intInfToVal (z : IntInf.int) : scm_val =
    if fitsFixnum z then Fix (IntInf.toInt z)
    else Big z

  fun ratToVal (q : Rational.t) : scm_val =
    if Rational.isInt q then intInfToVal (Rational.num q)
    else Rat q

  fun realNumToVal (rn : real_num) : scm_val =
    case rn of
      RFix n => Fix n
    | RBig z => intInfToVal z
    | RRat q => ratToVal q
    | RFlo f => Flo f

  fun valToRealNum (v : scm_val) : real_num option =
    case v of
      Fix n => SOME (RFix n)
    | Big z => SOME (if fitsFixnum z then RFix (IntInf.toInt z) else RBig z)
    | Rat q => SOME (if Rational.isInt q then
                       let val n = Rational.num q in
                         if fitsFixnum n then RFix (IntInf.toInt n) else RBig n
                       end
                     else RRat q)
    | Flo f => SOME (RFlo f)
    | _ => NONE

  fun isExactZeroReal (RFix 0) = true
    | isExactZeroReal (RBig z) = IntInf.compare (z, IntInf.fromInt 0) = EQUAL
    | isExactZeroReal (RRat q) = Rational.isZero q
    | isExactZeroReal _ = false

  fun normRealNum (RFix n) = RFix n
    | normRealNum (RBig z) = if fitsFixnum z then RFix (IntInf.toInt z) else RBig z
    | normRealNum (RRat q) =
        if Rational.isInt q then
          let val n = Rational.num q in
            if fitsFixnum n then RFix (IntInf.toInt n) else RBig n
          end
        else RRat q
    | normRealNum (RFlo f) = RFlo f

  fun makeComp (re : real_num, im : real_num) : scm_val =
    if isExactZeroReal im then realNumToVal re
    else Comp (normRealNum re, normRealNum im)

  (* ---- Global symbol table and monotonic counters ---- *)

  val symTable : StringIntern.table = StringIntern.create 256

  fun internSym (name : string) : scm_val =
    Sym (StringIntern.intern (symTable, name), name)

  fun symId (Sym (id, _)) = id
    | symId _ = ~1

  fun symName (Sym (_, s)) = s
    | symName _ = ""

  fun makeStr (s : string, isMut : bool) : scm_val =
    Str (Array.fromList (Utf8.explode s), isMut)

  fun strToUtf8 (arr : int array) : string =
    Utf8.implode (Array.foldr op:: [] arr)

  fun cons (a : scm_val, d : scm_val) : scm_val =
    Pair (ref a, ref d, true)

  fun consImm (a : scm_val, d : scm_val) : scm_val =
    Pair (ref a, ref d, false)

  fun listToSml (v : scm_val) : scm_val list option =
    let
      fun step (Pair (_, cd, _)) = SOME (!cd)
        | step _ = NONE
      fun loop (Nil, _, acc) = SOME (List.rev acc)
        | loop (Pair (ca, cd, _), hare, acc) =
            let
              val nextSlow = !cd
              val acc' = !ca :: acc
            in
              case hare of
                SOME h =>
                  (case step h of
                     NONE => loop (nextSlow, NONE, acc')
                   | SOME h1 =>
                       (case step h1 of
                          NONE => loop (nextSlow, NONE, acc')
                        | SOME h2 =>
                            if Runtime.same (nextSlow, h2) then NONE
                            else loop (nextSlow, SOME h2, acc')))
              | NONE => loop (nextSlow, NONE, acc')
            end
        | loop _ = NONE
    in
      loop (v, SOME v, [])
    end

  fun smlToList (xs : scm_val list) : scm_val =
    List.foldr (fn (x, acc) => Pair (ref x, ref acc, true)) Nil xs

  fun smlToListImm (xs : scm_val list) : scm_val =
    List.foldr (fn (x, acc) => Pair (ref x, ref acc, false)) Nil xs

  fun isTruthy (Bool false) = false
    | isTruthy _ = true

  val nextPortId = ref 1
  val nextHashtabId = ref 1
  val nextRtdId = ref 1
  val nextEnumId = ref 1
  val nextParamId = ref 1

  fun freshPortId () = let val id = !nextPortId in nextPortId := id + 1; id end
  fun freshHashtabId () = let val id = !nextHashtabId in nextHashtabId := id + 1; id end
  fun freshRtdId () = let val id = !nextRtdId in nextRtdId := id + 1; id end
  fun freshEnumId () = let val id = !nextEnumId in nextEnumId := id + 1; id end
  fun freshParamId () = let val id = !nextParamId in nextParamId := id + 1; id end

  (* ---- Equality (`eq?`, `eqv?`) ---- *)

  fun eqvReal (x : real, y : real) : bool =
    if Real.isNan x andalso Real.isNan y then true
    else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then Real.signBit x = Real.signBit y
    else Real.== (x, y)

  fun eqvRealNum (a : real_num, b : real_num) : bool =
    case (a, b) of
      (RFix x, RFix y) => x = y
    | (RBig x, RBig y) => IntInf.compare (x, y) = EQUAL
    | (RRat x, RRat y) => x = y
    | (RFlo x, RFlo y) => eqvReal (x, y)
    | _ => false

  fun eq (a : scm_val, b : scm_val) : bool =
    if Runtime.same (a, b) then true
    else
      case (a, b) of
        (Nil, Nil) => true
      | (Void, Void) => true
      | (Eof, Eof) => true
      | (Uninit, Uninit) => true
      | (Bool x, Bool y) => x = y
      | (Char x, Char y) => x = y
      | (Fix x, Fix y) => x = y
      | (Big x, Big y) => IntInf.compare (x, y) = EQUAL
      | (Sym (id1, _), Sym (id2, _)) => id1 = id2
      | (Pair (r1, _, _), Pair (r2, _, _)) => r1 = r2
      | (Str (a1, _), Str (a2, _)) => a1 = a2
      | (Vec (a1, _), Vec (a2, _)) => a1 = a2
      | (Bytevec (a1, _), Bytevec (a2, _)) => a1 = a2
      | (Box r1, Box r2) => r1 = r2
      | (Promise r1, Promise r2) => r1 = r2
      | (Param (id1, _, _), Param (id2, _, _)) => id1 = id2
      | (Port (PortState p1), Port (PortState p2)) => #id p1 = #id p2
      | (Hashtab (HashtabState h1), Hashtab (HashtabState h2)) => #id h1 = #id h2
      | (Record (_, a1), Record (_, a2)) => a1 = a2
      | (Proc p1, Proc p2) => Runtime.same (p1, p2)
      | (Cont c1, Cont c2) => Runtime.same (c1, c2)
      | (Cond v1, Cond v2) => Runtime.same (v1, v2)
      | (EnumSet e1, EnumSet e2) => Runtime.same (e1, e2)
      | (Env e1, Env e2) => Runtime.same (e1, e2)
      | (Syntax s1, Syntax s2) => Runtime.same (s1, s2)
      | _ => false

  fun eqv (a : scm_val, b : scm_val) : bool =
    case (a, b) of
      (Fix x, Fix y) => x = y
    | (Big x, Big y) => IntInf.compare (x, y) = EQUAL
    | (Rat x, Rat y) => x = y
    | (Flo x, Flo y) => eqvReal (x, y)
    | (Comp (r1, i1), Comp (r2, i2)) => eqvRealNum (r1, r2) andalso eqvRealNum (i1, i2)
    | _ => eq (a, b)

  (* ---- Constructor tag & GC-safe lazy obj_id ---- *)

  fun objTag (v : scm_val) : int =
    case v of
      Big _ => 0
    | Bool _ => 1
    | Box _ => 2
    | Bytevec _ => 3
    | Char _ => 4
    | Comp _ => 5
    | Cond _ => 6
    | Cont _ => 7
    | EnumSet _ => 8
    | Env _ => 9
    | Eof => 10
    | Fix _ => 11
    | Flo _ => 12
    | Hashtab _ => 13
    | MultiVal _ => 14
    | Nil => 15
    | Pair _ => 16
    | Param _ => 17
    | Port _ => 18
    | Proc _ => 19
    | Promise _ => 20
    | Rat _ => 21
    | Record _ => 22
    | Str _ => 23
    | Sym _ => 24
    | Syntax _ => 25
    | Uninit => 26
    | Vec _ => 27
    | Void => 28

  fun objShapeHint (v : scm_val) : int =
    case v of
      Str (arr, _) => Array.length arr
    | Vec (arr, _) => Array.length arr
    | Bytevec (arr, _) => Word8Array.length arr
    | Record (Rtd r, _) => #id r * 31 + #totalFields r
    | Cond vec => Vector.length vec
    | MultiVal vec => Vector.length vec
    | EnumSet (EnumUniverse u, _) => #id u
    | Port (PortState p) => #id p
    | Hashtab (HashtabState h) => #id h
    | Param (id, _, _) => id
    | Sym (id, _) => id
    | _ => 0

  val objIdBucketCount = 256
  val objIdBuckets : (scm_val * int) list array = Array.array (objIdBucketCount, [])
  val nextObjId = ref 1

  fun sameHeapObj (a : scm_val, b : scm_val) : bool =
    if Runtime.same (a, b) then true
    else
      case (a, b) of
        (Pair (r1, _, _), Pair (r2, _, _)) => r1 = r2
      | (Str (a1, _), Str (a2, _)) => a1 = a2
      | (Vec (a1, _), Vec (a2, _)) => a1 = a2
      | (Bytevec (a1, _), Bytevec (a2, _)) => a1 = a2
      | (Box r1, Box r2) => r1 = r2
      | (Promise r1, Promise r2) => r1 = r2
      | (Record (_, a1), Record (_, a2)) => a1 = a2
      | (Port (PortState p1), Port (PortState p2)) => #id p1 = #id p2
      | (Hashtab (HashtabState h1), Hashtab (HashtabState h2)) => #id h1 = #id h2
      | (Param (id1, _, _), Param (id2, _, _)) => id1 = id2
      | (Proc p1, Proc p2) => Runtime.same (p1, p2)
      | (Cont c1, Cont c2) => Runtime.same (c1, c2)
      | (Cond v1, Cond v2) => Runtime.same (v1, v2)
      | (EnumSet e1, EnumSet e2) => Runtime.same (e1, e2)
      | (Env e1, Env e2) => Runtime.same (e1, e2)
      | (Syntax s1, Syntax s2) => Runtime.same (s1, s2)
      | _ => false

  fun lazyObjId (v : scm_val) : int =
    let
      val tag = objTag v
      val hint = objShapeHint v
      val idx = Int.mod (Int.abs (tag * 131 + hint), objIdBucketCount)
      val bucket = Array.sub (objIdBuckets, idx)
      fun find [] =
            let
              val id = !nextObjId
              val () = nextObjId := id + 1
              val () = Array.update (objIdBuckets, idx, (v, id) :: bucket)
            in
              id
            end
        | find ((x, id) :: rest) =
            if sameHeapObj (x, v) then id else find rest
    in
      find bucket
    end

  (* ---- Simple diagnostic formatter ---- *)

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n)) else Int.toString n

  fun fmtIntInf (z : IntInf.int) : string =
    if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
    else IntInf.toString z

  fun fmtReal (r : real) : string =
    if Real.isNan r then
      if Real.signBit r then "-nan.0" else "+nan.0"
    else if not (Real.isFinite r) then
      if Real.signBit r then "-inf.0" else "+inf.0"
    else if Real.== (r, 0.0) then
      if Real.signBit r then "-0.0" else "0.0"
    else
      let
        val {class, sign, digits, exp} = Real.toDecimal r
        val sgn = if sign then "-" else ""
        fun zeros k = if k <= 0 then "" else String.implode (List.tabulate (k, fn _ => #"0"))
        fun dsStr ds = String.implode (List.map (fn d => Char.chr (48 + d)) ds)
      in
        case class of
          IEEEReal.ZERO => sgn ^ "0.0"
        | _ =>
            (case digits of
               [] => sgn ^ "0.0"
             | d0 :: rest =>
                 let val len = List.length digits in
                   if exp >= 1 andalso exp <= 15 then
                     if len <= exp then sgn ^ dsStr digits ^ zeros (exp - len) ^ ".0"
                     else sgn ^ dsStr (List.take (digits, exp)) ^ "." ^ dsStr (List.drop (digits, exp))
                   else if exp >= ~3 andalso exp <= 0 then
                     sgn ^ "0." ^ zeros (~exp) ^ dsStr digits
                   else
                     sgn ^ String.str (Char.chr (48 + d0)) ^ "."
                     ^ (if List.null rest then "0" else dsStr rest)
                     ^ "e" ^ fmtInt (exp - 1)
                 end)
      end

  fun fmtRealNum (RFix n) = fmtInt n
    | fmtRealNum (RBig z) = fmtIntInf z
    | fmtRealNum (RRat q) = fmtIntInf (Rational.num q) ^ "/" ^ fmtIntInf (Rational.den q)
    | fmtRealNum (RFlo f) = fmtReal f

  fun fmtRealNumImag (rn : real_num) : string =
    case rn of
      RFix n => (if n >= 0 then "+" ^ fmtInt n else fmtInt n) ^ "i"
    | RBig z => (if IntInf.>= (z, IntInf.fromInt 0) then "+" ^ fmtIntInf z else fmtIntInf z) ^ "i"
    | RRat q =>
        let val s = fmtRealNum (RRat q) in
          (if Rational.sign q >= 0 then "+" ^ s else s) ^ "i"
        end
    | RFlo f =>
        let val s = fmtReal f in
          if String.size s > 0 andalso (String.sub (s, 0) = #"+" orelse String.sub (s, 0) = #"-") then
            s ^ "i"
          else
            "+" ^ s ^ "i"
        end

  fun formatSimple (v0 : scm_val) : string =
    let
      fun go (v : scm_val, visited : scm_val list) : string =
        case v of
          Nil => "()"
        | Bool true => "#t"
        | Bool false => "#f"
        | Void => "#<void>"
        | Eof => "#<eof>"
        | Uninit => "#<uninitialized>"
        | Char c => "#\\x" ^ Int.fmt StringCvt.HEX c
        | Fix n => fmtInt n
        | Big z => fmtIntInf z
        | Rat q => fmtIntInf (Rational.num q) ^ "/" ^ fmtIntInf (Rational.den q)
        | Flo f => fmtReal f
        | Comp (re, im) => fmtRealNum re ^ fmtRealNumImag im
        | Sym (_, s) => s
        | Str (arr, _) => "\"" ^ String.toString (strToUtf8 arr) ^ "\""
        | Bytevec (arr, _) =>
            let
              val n = Word8Array.length arr
              val xs = List.tabulate (n, fn i => Int.toString (Word8.toInt (Word8Array.sub (arr, i))))
            in
              "#u8(" ^ String.concatWith " " xs ^ ")"
            end
        | Box r => "#<box " ^ go (!r, v :: visited) ^ ">"
        | Proc _ => "#<procedure>"
        | Cont _ => "#<continuation>"
        | Record (Rtd r, _) => "#<record:" ^ #name r ^ ">"
        | Cond _ => "#<condition>"
        | Port (PortState p) => "#<port:" ^ #name p ^ ">"
        | Promise _ => "#<promise>"
        | Param (id, _, _) => "#<parameter:" ^ Int.toString id ^ ">"
        | Hashtab _ => "#<hashtable>"
        | EnumSet _ => "#<enum-set>"
        | Env _ => "#<environment>"
        | Syntax _ => "#<syntax>"
        | MultiVal vec =>
            let val xs = Vector.foldr (fn (x, acc) => go (x, visited) :: acc) [] vec in
              "#<values " ^ String.concatWith " " xs ^ ">"
            end
        | Pair _ =>
            if List.exists (fn x => eq (x, v)) visited then "#<cycle>"
            else
              let
                val vis' = v :: visited
                fun walk (cur, acc) =
                  case cur of
                    Nil => "(" ^ String.concatWith " " (List.rev acc) ^ ")"
                  | Pair (ca, cd, _) =>
                      let
                        val aStr = go (!ca, vis')
                        val next = !cd
                      in
                        if List.exists (fn x => eq (x, next)) vis' then
                          "(" ^ String.concatWith " " (List.rev (aStr :: acc)) ^ " . #<cycle>)"
                        else
                          walk (next, aStr :: acc)
                      end
                  | _ => "(" ^ String.concatWith " " (List.rev acc) ^ " . " ^ go (cur, vis') ^ ")"
              in
                walk (v, [])
              end
        | Vec (arr, _) =>
            if List.exists (fn x => eq (x, v)) visited then "#<cycle>"
            else
              let
                val vis' = v :: visited
                val xs = Array.foldr (fn (x, acc) => go (x, vis') :: acc) [] arr
              in
                "#(" ^ String.concatWith " " xs ^ ")"
              end
    in
      go (v0, [])
    end
end
