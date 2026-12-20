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

   Area: Compiler and languages *)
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
