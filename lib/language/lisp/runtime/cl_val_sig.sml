(* Core Common Lisp runtime value representation, canonical numeric
   constructors, canonical `CL:NIL` / `CL:T` symbol registries, and GC-safe
   lazy object identity (`objId`) (docs/plans/language/lisp.md, D5, D20, M7).

   Constructor tag indices on `cl_real`, `cl_val`, and `cl_fun` follow Rune's
   strict ASCII alphabetical tag ordering and are pinned by `ClSupportAbi`.

   Alphabetical constructor tags on `cl_real` (`0..4`):
     0 = Big, 1 = DoubleFloat, 2 = Fix, 3 = Ratio, 4 = SingleFloat

   Alphabetical constructor tags on `cl_val` (`0..21`):
     0  = Arr          8  = Fun         16 = Restart
     1  = Bignum       9  = HashTab     17 = SFloat
     2  = Char         10 = Nil         18 = Stream
     3  = Clos         11 = Pathname    19 = Struct
     4  = Complex      12 = Pkg         20 = Sym
     5  = Cons         13 = RandomState 21 = Unbound
     6  = DFloat       14 = Rat
     7  = Fixnum       15 = Readtable

   Alphabetical constructor tags on `cl_fun` (`0..6`):
     0 = Fun0, 1 = Fun1, 2 = Fun2, 3 = Fun3, 4 = Fun4, 5 = FunN, 6 = FunNamed

   Area: Compiler and languages *)
signature CL_VAL =
sig
  (* ---- Core runtime value datatypes ---- *)

  (* Real component of a Common Lisp complex number. *)
  datatype cl_real =
      Big of IntInf.int       (* exact arbitrary-precision integer *)
    | DoubleFloat of real     (* IEEE-754 binary64 double-float *)
    | Fix of int              (* exact 63-bit immediate fixnum *)
    | Ratio of Rational.t     (* exact non-integral canonical ratio *)
    | SingleFloat of real     (* IEEE-754 binary32 single-float *)

  (* Specialized element type of a Common Lisp array. *)
  datatype cl_array_elem_type =
      ElemNil     (* `NIL` empty-element array *)
    | ElemBit     (* `BIT` `(0/1)` packed array *)
    | ElemU8      (* `(UNSIGNED-BYTE 8)` packed octet array *)
    | ElemChar    (* `CHARACTER` Unicode scalar array *)
    | ElemDFloat  (* `DOUBLE-FLOAT` packed binary64 array *)
    | ElemT       (* general `T` boxed element array *)

  (* Hash-table equivalence predicate selector. *)
  datatype hashtab_test =
      HtEq      (* `EQ` identity test *)
    | HtEql     (* `EQL` numeric/character/identity test *)
    | HtEqual   (* `EQUAL` structural test *)
    | HtEqualp  (* `EQUALP` case-insensitive/numeric structural test *)

  (* Pathname component pattern. *)
  datatype path_comp =
      PathUnspec          (* `:UNSPECIFIC` / unspecified *)
    | PathNil             (* `NIL` component *)
    | PathWild            (* `:WILD` wildcard *)
    | PathExact of string (* literal component string *)
    | PathWildStr of {prefix : string, suffix : string} (* `*`-wildcard component *)

  (* Pathname directory segment. *)
  datatype path_dir_item =
      DirLit of string    (* literal directory name *)
    | DirWild             (* `:WILD` single-level wildcard *)
    | DirWildInferiors    (* `:WILD-INFERIORS` recursive wildcard *)
    | DirUp               (* `:UP` parent directory *)
    | DirBack             (* `:BACK` syntactic parent directory *)

  (* Pathname directory list classification. *)
  datatype path_dir =
      DirUnspec                     (* `:UNSPECIFIC` / `NIL` *)
    | DirAbs of path_dir_item list  (* `:ABSOLUTE` directory path *)
    | DirRel of path_dir_item list  (* `:RELATIVE` directory path *)

  (* Pathname version specifier. *)
  datatype path_version =
      VerUnspec        (* `:UNSPECIFIC` *)
    | VerNil           (* `NIL` *)
    | VerNewest        (* `:NEWEST` *)
    | VerWild          (* `:WILD` *)
    | VerInt of int    (* explicit positive version integer *)

  (* Stream I/O direction. *)
  datatype stream_dir =
      StreamIn      (* input-only stream *)
    | StreamOut     (* output-only stream *)
    | StreamInOut   (* bidirectional stream *)
    | StreamProbe   (* closed probe stream *)

  (* Stream element representation kind. *)
  datatype stream_elem_type =
      StreamChar    (* character stream *)
    | StreamU8      (* `(UNSIGNED-BYTE 8)` binary stream *)
    | StreamS8      (* `(SIGNED-BYTE 8)` binary stream *)

  (* Canonical Common Lisp runtime value (`D20`). *)
  datatype cl_val =
      Arr of cl_array                    (* vector, string, bit-vector, or multi-dim array *)
    | Bignum of IntInf.int               (* arbitrary-precision integer outside fixnum range *)
    | Char of int                        (* Unicode scalar codepoint `0..#x10FFFF` *)
    | Clos of cl_clos_instance           (* CLOS standard/funcallable instance *)
    | Complex of cl_real * cl_real       (* canonical complex number *)
    | Cons of cl_val ref * cl_val ref    (* mutable 2-ref cons cell *)
    | DFloat of real                     (* IEEE-754 binary64 double-float (`LONG-FLOAT`) *)
    | Fixnum of int                      (* 63-bit signed immediate integer *)
    | Fun of cl_fun                      (* compiled or primitive function *)
    | HashTab of cl_hashtab              (* GC-safe hash table *)
    | Nil                                (* canonical `CL:NIL` / `'()` / false *)
    | Pathname of cl_pathname            (* physical or logical pathname *)
    | Pkg of ClPackage.package           (* ANSI package *)
    | RandomState of Random.gen ref      (* mutable `*RANDOM-STATE*` *)
    | Rat of Rational.t                  (* canonical non-integral exact ratio *)
    | Readtable of cl_readtable          (* readtable wrapper *)
    | Restart of cl_restart              (* active condition restart descriptor *)
    | SFloat of real                     (* IEEE-754 binary32 single-float (`SHORT-FLOAT`) *)
    | Stream of cl_stream                (* ANSI or Gray stream *)
    | Struct of cl_struct                (* `DEFSTRUCT` or built-in condition struct *)
    | Sym of cl_val ClSym.cell           (* symbol cell (excluding `CL:NIL`) *)
    | Unbound                            (* sentinel for unbound variable/slot cells *)

  (* Direct-style callable function representation (`D3`, `D22`). *)
  and cl_fun =
      Fun0 of unit -> cl_val                                     (* 0-argument function *)
    | Fun1 of cl_val -> cl_val                                   (* 1-argument function *)
    | Fun2 of cl_val * cl_val -> cl_val                          (* 2-argument function *)
    | Fun3 of cl_val * cl_val * cl_val -> cl_val                 (* 3-argument function *)
    | Fun4 of cl_val * cl_val * cl_val * cl_val -> cl_val        (* 4-argument function *)
    | FunN of cl_val vector -> cl_val                            (* variadic/optional/keyword function *)
    | FunNamed of string * cl_fun                                (* named wrapper for diagnostics *)

  (* Backing storage of a specialized or general array. *)
  and cl_array_data =
      DataNil of int                 (* empty-element array backing length *)
    | DataBit of Word8Array.array    (* bit-packed storage *)
    | DataU8 of Word8Array.array     (* byte-packed storage *)
    | DataChar of int array          (* Unicode codepoint storage *)
    | DataDFloat of RealArray.array  (* unboxed binary64 storage *)
    | DataT of cl_val array          (* boxed general storage *)

  (* Common Lisp array descriptor supporting rank >= 0, fill pointers,
     adjustability, and displacement. *)
  and cl_array = ClArray of {
    id : int,
    elemType : cl_array_elem_type,
    dims : int list ref,
    totalSize : int ref,
    data : cl_array_data ref,
    fillPtr : int option ref,
    adjustable : bool,
    displacedTo : cl_array option ref,
    displacedOffset : int ref
  }

  (* GC-safe hash table state. *)
  and cl_hashtab = ClHashTab of {
    id : int,
    test : hashtab_test,
    buckets : (cl_val * cl_val) list array ref,
    count : int ref,
    rehashSize : real,
    rehashSizeVal : cl_val,
    rehashThreshold : real
  }

  (* Metaobject-first CLOS class wrapper (`D22`). *)
  and class_wrapper = ClassWrapper of {
    id : int,
    classObj : cl_val ref,
    className : ClSym.sym,
    slotNames : ClSym.sym vector,
    obsolete : bool ref,
    updateFn : (cl_clos_instance -> unit) option ref
  }

  (* CLOS standard or funcallable instance. *)
  and cl_clos_instance = ClClosInstance of {
    id : int,
    wrapper : class_wrapper ref,
    slots : cl_val array ref,
    funcallable : cl_fun option ref
  }

  (* Structure type descriptor for `DEFSTRUCT` and core conditions. *)
  and cl_struct_desc = ClStructDesc of {
    id : int,
    name : ClSym.sym,
    parent : cl_struct_desc option,
    slotNames : ClSym.sym vector,
    printFn : cl_fun option
  }

  (* Structure instance. *)
  and cl_struct = ClStruct of {
    id : int,
    desc : cl_struct_desc,
    slots : cl_val array
  }

  (* Dynamic restart descriptor. *)
  and cl_restart = ClRestart of {
    id : int,
    name : ClSym.sym,
    function : cl_fun,
    interactive : cl_fun option,
    report : cl_fun option,
    test : cl_fun option,
    conditions : cl_val list ref
  }

  (* Readtable carrier bridging `runtime` and `syntax`/`eval`. *)
  and cl_readtable = ClReadtable of {
    id : int,
    caseMode : int ref,
    payload : exn option ref
  }

  (* Structured physical or logical pathname. *)
  and cl_pathname = ClPathname of {
    id : int,
    host : string option,
    device : string option,
    directory : path_dir,
    name : path_comp,
    ptype : path_comp,
    version : path_version,
    logical : bool
  }

  (* Backing implementation of the 7 ANSI stream classes and Gray streams. *)
  and stream_backing =
      StreamStdIn
    | StreamStdOut
    | StreamStdErr
    | StreamTextFileIn of {path : string, ins : TextIO.instream}
    | StreamTextFileOut of {path : string, outs : TextIO.outstream}
    | StreamBinFileIn of {path : string, ins : BinIO.instream}
    | StreamBinFileOut of {path : string, outs : BinIO.outstream}
    | StreamStringIn of {codes : int array, cursor : int ref, endIdx : int}
    | StreamStringOut of {chunks : int list list ref, len : int ref}
    | StreamSynonym of cl_val ClSym.cell
    | StreamBroadcast of cl_stream list
    | StreamConcatenated of cl_stream list ref
    | StreamTwoWay of {input : cl_stream, output : cl_stream}
    | StreamEcho of {input : cl_stream, output : cl_stream}
    | StreamGray of exn

  (* Runtime Common Lisp stream object. *)
  and cl_stream = ClStream of {
    id : int,
    dir : stream_dir,
    elemType : stream_elem_type,
    closed : bool ref,
    unreadChars : int list ref,
    unreadBytes : Word8.word list ref,
    column : int ref,
    backing : stream_backing
  }

  (* ---- Global package & symbol registries and canonical constants ---- *)

  (* Global ANSI package registry (`CL`, `CL-USER`, `KEYWORD`). *)
  val pkgRegistry : ClPackage.registry

  (* Global Lisp-2 symbol cell registry backing `ClVal.Sym` and `ClVal.Nil`. *)
  val symRegistry : cl_val ClSym.registry

  (* Canonical `CL:T` runtime value. *)
  val tVal : cl_val

  (* `isTruthy v` returns `false` iff `v` is `Nil`. *)
  val isTruthy : cl_val -> bool

  (* `boolVal b` returns `tVal` when `b` is `true`, else `Nil`. *)
  val boolVal : bool -> cl_val

  (* ---- Fixnum bounds and numeric constructors ---- *)

  (* Width in bits of immediate fixnums (`63` on Rune VMs). *)
  val fixnumWidth : int

  (* Minimum immediate fixnum as `IntInf.int` (`-2^62`). *)
  val fixMin : IntInf.int

  (* Maximum immediate fixnum as `IntInf.int` (`2^62 - 1`). *)
  val fixMax : IntInf.int

  (* `fitsFixnum z` returns `true` iff `z` fits in a 63-bit signed fixnum. *)
  val fitsFixnum : IntInf.int -> bool

  (* `intInfToVal z` returns `Fixnum` when `z` fits in 63 bits, else `Bignum z`. *)
  val intInfToVal : IntInf.int -> cl_val

  (* `valToIntInf v` extracts an exact integer from `Fixnum` or `Bignum`. *)
  val valToIntInf : cl_val -> IntInf.int option

  (* `ratToVal q` returns `Fixnum` or `Bignum` when `q` is integral, else `Rat q`. *)
  val ratToVal : Rational.t -> cl_val

  (* `realToSingle r` rounds binary64 `r` to nearest IEEE-754 binary32 single-float. *)
  val realToSingle : real -> real

  (* `realToVal r` projects a `cl_real` to canonical `cl_val`. *)
  val realToVal : cl_real -> cl_val

  (* `valToReal v` converts real `cl_val` to `SOME r`, else `NONE`. *)
  val valToReal : cl_val -> cl_real option

  (* `makeComplex (re, im)` constructs a canonical complex or real `cl_val` per CLHS section 12.1.5.5. *)
  val makeComplex : cl_real * cl_real -> cl_val

  (* ---- Symbol, cons, and string utilities ---- *)

  (* `symToVal s` maps `ClSym.nilSym` to `Nil` and any other `s` to its `Sym` cell. *)
  val symToVal : ClSym.sym -> cl_val

  (* `resolveSym v` resolves `Nil` to `SOME ClSym.nilSym` and `Sym c` to `SOME (ClSym.cellSym c)`. *)
  val resolveSym : cl_val -> ClSym.sym option

  (* `internInPkg (pkgName, symName)` interns `symName` in `pkgName` (raising `ClPackage.PackageError` if absent). *)
  val internInPkg : string * string -> cl_val

  (* `internCl name` interns `name` in `COMMON-LISP`. *)
  val internCl : string -> cl_val

  (* `internKw name` interns `name` in `KEYWORD`. *)
  val internKw : string -> cl_val

  (* `makeUninterned name` creates a fresh uninterned `Sym`. *)
  val makeUninterned : string -> cl_val

  (* `cons (a, d)` allocates a mutable 2-ref cons cell. *)
  val cons : cl_val * cl_val -> cl_val

  (* `listToSml v` converts a proper finite list (`Nil` / `Cons`) to `SOME xs`, returning `NONE` on dotted or cyclic lists. *)
  val listToSml : cl_val -> cl_val list option

  (* `smlToList xs` builds a proper Common Lisp list from `xs`. *)
  val smlToList : cl_val list -> cl_val

  (* `makeString s` decodes UTF-8 string `s` into a mutable `Arr` string. *)
  val makeString : string -> cl_val

  (* `strToUtf8 arr` encodes `ElemChar` array `arr` to a UTF-8 string. *)
  val strToUtf8 : cl_array -> string

  (* ---- Monotonic IDs, tags, and GC-safe lazy object identity ---- *)

  (* `freshObjId ()` allocates a unique monotonic positive subsystem ID. *)
  val freshObjId : unit -> int

  (* `valTag v` returns the alphabetical constructor tag `0..21` of `v`. *)
  val valTag : cl_val -> int

  (* `realTag r` returns the alphabetical constructor tag `0..4` of `r`. *)
  val realTag : cl_real -> int

  (* `funTag f` returns the alphabetical constructor tag `0..6` of `f`. *)
  val funTag : cl_fun -> int

  (* `objId v` returns a deterministic GC-safe monotonic positive ID for `v`. *)
  val objId : cl_val -> int
end
