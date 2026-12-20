# signature SCM_VAL

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_VAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 52 of 52 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_val\_sig.sml](../../../../../lib/language/scheme/runtime/scm_val_sig.sml) |

## Synopsis

```sml
signature SCM_VAL
structure ScmVal :> SCM_VAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmVal`](../str/ScmVal.md) |  | [lib/language/scheme/runtime/scm\_val.sml](../../../../../lib/language/scheme/runtime/scm_val.sml) |

Core Scheme runtime value representation, canonical numeric constructors,
symbol interning, `eq?`/`eqv?`, and GC-safe lazy object identity
(docs/plans/language/scheme.md, D19-D22, M7).

Constructor tag indices on real\_num, scm\_val, proc\_val, winder,
cont\_val, and promise\_state follow Rune's strict lexicographic
tag ordering and are mirrored identically by the lowering pass.

Alphabetical constructor tags on [`real_num`](#type-real_num) (`0..3`):
  0 = RBig, 1 = RFix, 2 = RFlo, 3 = RRat

Alphabetical constructor tags on [`scm_val`](#type-scm_val) (`0..28`):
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

Alphabetical constructor tags on [`proc_val`](#type-proc_val) (`0..6`):
  0 = CaseLam, 1 = Proc0, 2 = Proc1, 3 = Proc2, 4 = Proc3, 5 = Proc4, 6 = ProcN

Alphabetical constructor tags on [`winder`](#type-winder) (`0`):
  0 = Winder

Alphabetical constructor tags on [`cont_val`](#type-cont_val) (`0`):
  0 = ContVal

Alphabetical constructor tags on [`promise_state`](#type-promise_state) (`0..1`):
  0 = PromiseDone, 1 = PromiseLazy

## Contents

[Core runtime value datatypes](#core-runtime-value-datatypes) &middot;
[Fixnum bounds and numeric canonicalization](#fixnum-bounds-and-numeric-canonicalization) &middot;
[Symbols, strings, pairs, lists, vectors, and truthiness](#symbols-strings-pairs-lists-vectors-and-truthiness) &middot;
[Equality, GC-safe lazy object IDs, and tags](#equality-gc-safe-lazy-object-ids-and-tags)

## Interface

<pre>
signature SCM_VAL =
sig
  datatype <a href="#type-real_num">real_num</a> =
      <a href="#con-rbig">RBig</a> of IntInf.int
    | <a href="#con-rfix">RFix</a> of int
    | <a href="#con-rflo">RFlo</a> of real
    | <a href="#con-rrat">RRat</a> of Rational.t
  datatype <a href="#type-scm_val">scm_val</a> =
      <a href="#con-big">Big</a> of IntInf.int
    | <a href="#con-bool">Bool</a> of bool
    | <a href="#con-box">Box</a> of scm_val ref
    | <a href="#con-bytevec">Bytevec</a> of Word8Array.array * bool
    | <a href="#con-char">Char</a> of int
    | <a href="#con-comp">Comp</a> of real_num * real_num
    | <a href="#con-cond">Cond</a> of scm_val vector
    | <a href="#con-cont">Cont</a> of cont_val
    | <a href="#con-enumset">EnumSet</a> of enum_universe * bool vector
    | <a href="#con-env">Env</a> of exn
    | <a href="#con-eof">Eof</a>
    | <a href="#con-fix">Fix</a> of int
    | <a href="#con-flo">Flo</a> of real
    | <a href="#con-hashtab">Hashtab</a> of hashtable_state
    | <a href="#con-multival">MultiVal</a> of scm_val vector
    | <a href="#con-nil">Nil</a>
    | <a href="#con-pair">Pair</a> of scm_val ref * scm_val ref * bool
    | <a href="#con-param">Param</a> of int * scm_val ref * proc_val option
    | <a href="#con-port">Port</a> of port_state
    | <a href="#con-proc">Proc</a> of proc_val
    | <a href="#con-promise">Promise</a> of promise_state ref
    | <a href="#con-rat">Rat</a> of Rational.t
    | <a href="#con-record">Record</a> of rtd * scm_val array
    | <a href="#con-str">Str</a> of int array * bool
    | <a href="#con-sym">Sym</a> of int * string
    | <a href="#con-syntax">Syntax</a> of exn
    | <a href="#con-uninit">Uninit</a>
    | <a href="#con-vec">Vec</a> of scm_val array * bool
    | <a href="#con-void">Void</a>
  and <a href="#type-proc_val">proc_val</a> =
      <a href="#con-caselam">CaseLam</a> of proc_val * proc_val * proc_val * proc_val * proc_val * proc_val
    | <a href="#con-proc0">Proc0</a> of (scm_val -&gt; unit) -&gt; unit
    | <a href="#con-proc1">Proc1</a> of ((scm_val -&gt; unit) * scm_val) -&gt; unit
    | <a href="#con-proc2">Proc2</a> of ((scm_val -&gt; unit) * scm_val * scm_val) -&gt; unit
    | <a href="#con-proc3">Proc3</a> of ((scm_val -&gt; unit) * scm_val * scm_val * scm_val) -&gt; unit
    | <a href="#con-proc4">Proc4</a> of ((scm_val -&gt; unit) * scm_val * scm_val * scm_val * scm_val) -&gt; unit
    | <a href="#con-procn">ProcN</a> of ((scm_val -&gt; unit) * scm_val vector) -&gt; unit
  and <a href="#type-winder">winder</a> =
      <a href="#con-winder">Winder</a> of int * proc_val * proc_val
  and <a href="#type-cont_val">cont_val</a> =
      <a href="#con-contval">ContVal</a> of (scm_val -&gt; unit) * winder list * proc_val list * (int * scm_val ref) list
  and <a href="#type-promise_state">promise_state</a> =
      <a href="#con-promisedone">PromiseDone</a> of scm_val
    | <a href="#con-promiselazy">PromiseLazy</a> of proc_val
  and <a href="#type-rtd">rtd</a> = <a href="#con-rtd">Rtd</a> of {
    <a href="#fld-rtd.id">id</a> : int,
    <a href="#fld-rtd.name">name</a> : string,
    <a href="#fld-rtd.uid">uid</a> : string option,
    <a href="#fld-rtd.sealed">sealed</a> : bool,
    <a href="#fld-rtd.opaque">opaque</a> : bool,
    <a href="#fld-rtd.parent">parent</a> : rtd option,
    <a href="#fld-rtd.fields">fields</a> : (string * bool) vector,
    <a href="#fld-rtd.totalfields">totalFields</a> : int,
    <a href="#fld-rtd.parentcount">parentCount</a> : int
  }
  and <a href="#type-rcd">rcd</a> = <a href="#con-rcd">Rcd</a> of {
    <a href="#fld-rcd.rtd">rtd</a> : rtd,
    <a href="#fld-rcd.parentrcd">parentRcd</a> : rcd option,
    <a href="#fld-rcd.protocol">protocol</a> : proc_val option
  }
  and <a href="#type-port_codec">port_codec</a> =
      <a href="#con-codeclatin1">CodecLatin1</a>
    | <a href="#con-codecutf8">CodecUtf8</a>
    | <a href="#con-codecutf16">CodecUtf16</a>
  and <a href="#type-port_eol">port_eol</a> =
      <a href="#con-eolnone">EolNone</a>
    | <a href="#con-eollf">EolLf</a>
    | <a href="#con-eolcr">EolCr</a>
    | <a href="#con-eolcrlf">EolCrlf</a>
    | <a href="#con-eolnel">EolNel</a>
    | <a href="#con-eolcrnel">EolCrnel</a>
    | <a href="#con-eolls">EolLs</a>
  and <a href="#type-port_err_mode">port_err_mode</a> =
      <a href="#con-errignore">ErrIgnore</a>
    | <a href="#con-errraise">ErrRaise</a>
    | <a href="#con-errreplace">ErrReplace</a>
  and <a href="#type-transcoder">transcoder</a> = <a href="#con-transcoder">Transcoder</a> of {
    <a href="#fld-transcoder.codec">codec</a> : port_codec,
    <a href="#fld-transcoder.eolstyle">eolStyle</a> : port_eol,
    <a href="#fld-transcoder.errormode">errorMode</a> : port_err_mode
  }
  and <a href="#type-port_dir">port_dir</a> =
      <a href="#con-portin">PortIn</a>
    | <a href="#con-portout">PortOut</a>
    | <a href="#con-portinout">PortInOut</a>
  and <a href="#type-buffer_mode">buffer_mode</a> =
      <a href="#con-bufnone">BufNone</a>
    | <a href="#con-bufline">BufLine</a>
    | <a href="#con-bufblock">BufBlock</a>
  and <a href="#type-custom_port_ops">custom_port_ops</a> = <a href="#con-customportops">CustomPortOps</a> of {
    <a href="#fld-customportops.readfn">readFn</a> : (Word8Array.array * int * int -&gt; int) option,
    <a href="#fld-customportops.writefn">writeFn</a> : (Word8Vector.vector * int * int -&gt; int) option,
    <a href="#fld-customportops.readstrfn">readStrFn</a> : (int array * int * int -&gt; int) option,
    <a href="#fld-customportops.writestrfn">writeStrFn</a> : (int array * int * int -&gt; int) option,
    <a href="#fld-customportops.getposfn">getPosFn</a> : (unit -&gt; int) option,
    <a href="#fld-customportops.setposfn">setPosFn</a> : (int -&gt; unit) option,
    <a href="#fld-customportops.closefn">closeFn</a> : (unit -&gt; unit) option
  }
  and <a href="#type-port_backing">port_backing</a> =
      <a href="#con-backstdin">BackStdIn</a>
    | <a href="#con-backstdout">BackStdOut</a>
    | <a href="#con-backstderr">BackStdErr</a>
    | <a href="#con-backfile">BackFile</a> of {
        <a href="#fld-backfile.fd">fd</a> : Posix.IO.file_desc,
        <a href="#fld-backfile.path">path</a> : string
      }
    | <a href="#con-backbytesin">BackBytesIn</a> of {
        <a href="#fld-backbytesin.bytes">bytes</a> : Word8Vector.vector,
        <a href="#fld-backbytesin.cursor">cursor</a> : int ref
      }
    | <a href="#con-backbytesout">BackBytesOut</a> of {
        <a href="#fld-backbytesout.chunks">chunks</a> : Word8Vector.vector list ref,
        <a href="#fld-backbytesout.len">len</a> : int ref
      }
    | <a href="#con-backstrin">BackStrIn</a> of {
        <a href="#fld-backstrin.codes">codes</a> : int array,
        <a href="#fld-backstrin.cursor">cursor</a> : int ref
      }
    | <a href="#con-backstrout">BackStrOut</a> of {
        <a href="#fld-backstrout.chunks">chunks</a> : int list list ref,
        <a href="#fld-backstrout.len">len</a> : int ref
      }
    | <a href="#con-backcustombin">BackCustomBin</a> of custom_port_ops
    | <a href="#con-backcustomtxt">BackCustomTxt</a> of custom_port_ops
    | <a href="#con-backtranscoded">BackTranscoded</a> of {
        <a href="#fld-backtranscoded.inner">inner</a> : port_state,
        <a href="#fld-backtranscoded.transcoder">transcoder</a> : transcoder,
        <a href="#fld-backtranscoded.utf16little">utf16Little</a> : bool option ref,
        <a href="#fld-backtranscoded.pendingcr">pendingCR</a> : bool ref
      }
  and <a href="#type-port_state">port_state</a> = <a href="#con-portstate">PortState</a> of {
    <a href="#fld-portstate.id">id</a> : int,
    <a href="#fld-portstate.name">name</a> : string,
    <a href="#fld-portstate.dir">dir</a> : port_dir,
    <a href="#fld-portstate.textual">textual</a> : bool,
    <a href="#fld-portstate.closed">closed</a> : bool ref,
    <a href="#fld-portstate.transcoder">transcoder</a> : transcoder option,
    <a href="#fld-portstate.buffermode">bufferMode</a> : buffer_mode ref,
    <a href="#fld-portstate.pos">pos</a> : int ref,
    <a href="#fld-portstate.lookaheadbytes">lookaheadBytes</a> : Word8.word list ref,
    <a href="#fld-portstate.lookaheadchars">lookaheadChars</a> : int list ref,
    <a href="#fld-portstate.pendingcr">pendingCR</a> : bool ref,
    <a href="#fld-portstate.backing">backing</a> : port_backing
  }
  and <a href="#type-hashtab_kind">hashtab_kind</a> =
      <a href="#con-hteq">HtEq</a>
    | <a href="#con-hteqv">HtEqv</a>
    | <a href="#con-htgeneric">HtGeneric</a> of proc_val * proc_val
  and <a href="#type-hashtable_state">hashtable_state</a> = <a href="#con-hashtabstate">HashtabState</a> of {
    <a href="#fld-hashtabstate.id">id</a> : int,
    <a href="#fld-hashtabstate.kind">kind</a> : hashtab_kind,
    <a href="#fld-hashtabstate.mutable">mutable</a> : bool,
    <a href="#fld-hashtabstate.buckets">buckets</a> : (scm_val * scm_val) list array ref,
    <a href="#fld-hashtabstate.size">size</a> : int ref
  }
  and <a href="#type-enum_universe">enum_universe</a> = <a href="#con-enumuniverse">EnumUniverse</a> of {
    <a href="#fld-enumuniverse.id">id</a> : int,
    <a href="#fld-enumuniverse.symbols">symbols</a> : string vector,
    <a href="#fld-enumuniverse.indexmap">indexMap</a> : int StringMap.map
  }
  val <a href="#val-fixnumwidth">fixnumWidth</a> : int
  val <a href="#val-fixmin">fixMin</a> : IntInf.int
  val <a href="#val-fixmax">fixMax</a> : IntInf.int
  val <a href="#val-fitsfixnum">fitsFixnum</a> : IntInf.int -&gt; bool
  val <a href="#val-intinftoval">intInfToVal</a> : IntInf.int -&gt; scm_val
  val <a href="#val-rattoval">ratToVal</a> : Rational.t -&gt; scm_val
  val <a href="#val-realnumtoval">realNumToVal</a> : real_num -&gt; scm_val
  val <a href="#val-valtorealnum">valToRealNum</a> : scm_val -&gt; real_num option
  val <a href="#val-isexactzeroreal">isExactZeroReal</a> : real_num -&gt; bool
  val <a href="#val-makecomp">makeComp</a> : real_num * real_num -&gt; scm_val
  val <a href="#val-internsym">internSym</a> : string -&gt; scm_val
  val <a href="#val-symid">symId</a> : scm_val -&gt; int
  val <a href="#val-symname">symName</a> : scm_val -&gt; string
  val <a href="#val-makestr">makeStr</a> : string * bool -&gt; scm_val
  val <a href="#val-strtoutf8">strToUtf8</a> : int array -&gt; string
  val <a href="#val-cons">cons</a> : scm_val * scm_val -&gt; scm_val
  val <a href="#val-consimm">consImm</a> : scm_val * scm_val -&gt; scm_val
  val <a href="#val-listtosml">listToSml</a> : scm_val -&gt; scm_val list option
  val <a href="#val-smltolist">smlToList</a> : scm_val list -&gt; scm_val
  val <a href="#val-smltolistimm">smlToListImm</a> : scm_val list -&gt; scm_val
  val <a href="#val-istruthy">isTruthy</a> : scm_val -&gt; bool
  val <a href="#val-freshportid">freshPortId</a> : unit -&gt; int
  val <a href="#val-freshhashtabid">freshHashtabId</a> : unit -&gt; int
  val <a href="#val-freshrtdid">freshRtdId</a> : unit -&gt; int
  val <a href="#val-freshenumid">freshEnumId</a> : unit -&gt; int
  val <a href="#val-freshparamid">freshParamId</a> : unit -&gt; int
  val <a href="#val-eq">eq</a> : scm_val * scm_val -&gt; bool
  val <a href="#val-eqvreal">eqvReal</a> : real * real -&gt; bool
  val <a href="#val-eqv">eqv</a> : scm_val * scm_val -&gt; bool
  val <a href="#val-lazyobjid">lazyObjId</a> : scm_val -&gt; int
  val <a href="#val-objtag">objTag</a> : scm_val -&gt; int
  val <a href="#val-formatsimple">formatSimple</a> : scm_val -&gt; string
end
</pre>

## Core runtime value datatypes

### <a name="type-real_num"></a>`real_num`

```sml
datatype real_num =
    RBig of IntInf.int
  | RFix of int
  | RFlo of real
  | RRat of Rational.t
```

Real component of a Scheme complex number, preserving exactness.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rbig"></a>`RBig` | `IntInf.int` |  |
| <a name="con-rfix"></a>`RFix` | `int` |  |
| <a name="con-rflo"></a>`RFlo` | `real` |  |
| <a name="con-rrat"></a>`RRat` | `Rational.t` |  |

### <a name="type-scm_val"></a>`scm_val`

```sml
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
```

Canonical Scheme runtime value with flat [`Fix`](#con-fix) and [`Flo`](#con-flo) constructors.

[`Pair`](#con-pair) holds two mutable `ref` cells and a mutability flag; [`MultiVal`](#con-multival)
carries 0 or \>= 2 values; [`Env`](#con-env) and [`Syntax`](#con-syntax) carry opaque `exn` payloads.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-big"></a>`Big` | `IntInf.int` |  |
| <a name="con-bool"></a>`Bool` | `bool` |  |
| <a name="con-box"></a>`Box` | `scm_val ref` |  |
| <a name="con-bytevec"></a>`Bytevec` | `Word8Array.array * bool` |  |
| <a name="con-char"></a>`Char` | `int` |  |
| <a name="con-comp"></a>`Comp` | `real_num * real_num` |  |
| <a name="con-cond"></a>`Cond` | `scm_val vector` |  |
| <a name="con-cont"></a>`Cont` | `cont_val` |  |
| <a name="con-enumset"></a>`EnumSet` | `enum_universe * bool vector` |  |
| <a name="con-env"></a>`Env` | `exn` |  |
| <a name="con-eof"></a>`Eof` |  |  |
| <a name="con-fix"></a>`Fix` | `int` |  |
| <a name="con-flo"></a>`Flo` | `real` |  |
| <a name="con-hashtab"></a>`Hashtab` | `hashtable_state` |  |
| <a name="con-multival"></a>`MultiVal` | `scm_val vector` |  |
| <a name="con-nil"></a>`Nil` |  |  |
| <a name="con-pair"></a>`Pair` | `scm_val ref * scm_val ref * bool` |  |
| <a name="con-param"></a>`Param` | `int * scm_val ref * proc_val option` |  |
| <a name="con-port"></a>`Port` | `port_state` |  |
| <a name="con-proc"></a>`Proc` | `proc_val` |  |
| <a name="con-promise"></a>`Promise` | `promise_state ref` |  |
| <a name="con-rat"></a>`Rat` | `Rational.t` |  |
| <a name="con-record"></a>`Record` | `rtd * scm_val array` |  |
| <a name="con-str"></a>`Str` | `int array * bool` |  |
| <a name="con-sym"></a>`Sym` | `int * string` |  |
| <a name="con-syntax"></a>`Syntax` | `exn` |  |
| <a name="con-uninit"></a>`Uninit` |  |  |
| <a name="con-vec"></a>`Vec` | `scm_val array * bool` |  |
| <a name="con-void"></a>`Void` |  |  |

### <a name="type-proc_val"></a>`proc_val`

```sml
datatype proc_val =
    CaseLam of proc_val * proc_val * proc_val * proc_val * proc_val * proc_val
  | Proc0 of (scm_val -> unit) -> unit
  | Proc1 of ((scm_val -> unit) * scm_val) -> unit
  | Proc2 of ((scm_val -> unit) * scm_val * scm_val) -> unit
  | Proc3 of ((scm_val -> unit) * scm_val * scm_val * scm_val) -> unit
  | Proc4 of ((scm_val -> unit) * scm_val * scm_val * scm_val * scm_val) -> unit
  | ProcN of ((scm_val -> unit) * scm_val vector) -> unit
```

CPS procedure representation (`D22`: specialized `0..4`\-arg entries,
packed variadic [`ProcN`](#con-procn), and 6-slot [`CaseLam`](#con-caselam)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-caselam"></a>`CaseLam` | `proc_val * proc_val * proc_val * proc_val * proc_val * proc_val` |  |
| <a name="con-proc0"></a>`Proc0` | `(scm_val -> unit) -> unit` |  |
| <a name="con-proc1"></a>`Proc1` | `((scm_val -> unit) * scm_val) -> unit` |  |
| <a name="con-proc2"></a>`Proc2` | `((scm_val -> unit) * scm_val * scm_val) -> unit` |  |
| <a name="con-proc3"></a>`Proc3` | `((scm_val -> unit) * scm_val * scm_val * scm_val) -> unit` |  |
| <a name="con-proc4"></a>`Proc4` | `((scm_val -> unit) * scm_val * scm_val * scm_val * scm_val) -> unit` |  |
| <a name="con-procn"></a>`ProcN` | `((scm_val -> unit) * scm_val vector) -> unit` |  |

### <a name="type-winder"></a>`winder`

```sml
datatype winder =
    Winder of int * proc_val * proc_val
```

Active `dynamic-wind` frame: `(winderId, beforeProc, afterProc)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-winder"></a>`Winder` | `int * proc_val * proc_val` |  |

### <a name="type-cont_val"></a>`cont_val`

```sml
datatype cont_val =
    ContVal of (scm_val -> unit) * winder list * proc_val list * (int * scm_val ref) list
```

Reified multi-shot continuation capturing `(k, winders, handlers, params)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-contval"></a>`ContVal` | `(scm_val -> unit) * winder list * proc_val list * (int * scm_val ref) list` |  |

### <a name="type-promise_state"></a>`promise_state`

```sml
datatype promise_state =
    PromiseDone of scm_val
  | PromiseLazy of proc_val
```

R7RS iterative `delay-force` promise state.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-promisedone"></a>`PromiseDone` | `scm_val` |  |
| <a name="con-promiselazy"></a>`PromiseLazy` | `proc_val` |  |

### <a name="type-rtd"></a>`rtd`

```sml
datatype rtd = Rtd of {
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
```

Unified R6RS and R7RS/SRFI-9 record type descriptor.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rtd"></a>`Rtd` | `{ id : int, name : string, uid : string option, sealed : bool, opaque : bool, parent : rtd option, fields : (string * bool) vector, totalFields : int, parentCount : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rtd.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rtd.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rtd.uid"></a>`uid` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rtd.sealed"></a>`sealed` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rtd.opaque"></a>`opaque` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rtd.parent"></a>`parent` | `rtd option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rtd.fields"></a>`fields` | `(string * bool) vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rtd.totalfields"></a>`totalFields` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rtd.parentcount"></a>`parentCount` | `int` |  |

### <a name="type-rcd"></a>`rcd`

```sml
datatype rcd = Rcd of {
  rtd : rtd,
  parentRcd : rcd option,
  protocol : proc_val option
}
```

Record constructor descriptor.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rcd"></a>`Rcd` | `{ rtd : rtd, parentRcd : rcd option, protocol : proc_val option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rcd.rtd"></a>`rtd` | `rtd` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rcd.parentrcd"></a>`parentRcd` | `rcd option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rcd.protocol"></a>`protocol` | `proc_val option` |  |

### <a name="type-port_codec"></a>`port_codec`

```sml
datatype port_codec =
    CodecLatin1
  | CodecUtf8
  | CodecUtf16
```

Transcoder character encoding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-codeclatin1"></a>`CodecLatin1` |  |  |
| <a name="con-codecutf8"></a>`CodecUtf8` |  |  |
| <a name="con-codecutf16"></a>`CodecUtf16` |  |  |

### <a name="type-port_eol"></a>`port_eol`

```sml
datatype port_eol =
    EolNone
  | EolLf
  | EolCr
  | EolCrlf
  | EolNel
  | EolCrnel
  | EolLs
```

Transcoder end-of-line normalization style.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eolnone"></a>`EolNone` |  |  |
| <a name="con-eollf"></a>`EolLf` |  |  |
| <a name="con-eolcr"></a>`EolCr` |  |  |
| <a name="con-eolcrlf"></a>`EolCrlf` |  |  |
| <a name="con-eolnel"></a>`EolNel` |  |  |
| <a name="con-eolcrnel"></a>`EolCrnel` |  |  |
| <a name="con-eolls"></a>`EolLs` |  |  |

### <a name="type-port_err_mode"></a>`port_err_mode`

```sml
datatype port_err_mode =
    ErrIgnore
  | ErrRaise
  | ErrReplace
```

Transcoder decoding/encoding error handling mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-errignore"></a>`ErrIgnore` |  |  |
| <a name="con-errraise"></a>`ErrRaise` |  |  |
| <a name="con-errreplace"></a>`ErrReplace` |  |  |

### <a name="type-transcoder"></a>`transcoder`

```sml
datatype transcoder = Transcoder of {
  codec : port_codec,
  eolStyle : port_eol,
  errorMode : port_err_mode
}
```

Port transcoder specification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-transcoder"></a>`Transcoder` | `{ codec : port_codec, eolStyle : port_eol, errorMode : port_err_mode }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-transcoder.codec"></a>`codec` | `port_codec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-transcoder.eolstyle"></a>`eolStyle` | `port_eol` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-transcoder.errormode"></a>`errorMode` | `port_err_mode` |  |

### <a name="type-port_dir"></a>`port_dir`

```sml
datatype port_dir =
    PortIn
  | PortOut
  | PortInOut
```

Port direction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-portin"></a>`PortIn` |  |  |
| <a name="con-portout"></a>`PortOut` |  |  |
| <a name="con-portinout"></a>`PortInOut` |  |  |

### <a name="type-buffer_mode"></a>`buffer_mode`

```sml
datatype buffer_mode =
    BufNone
  | BufLine
  | BufBlock
```

Port buffer mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bufnone"></a>`BufNone` |  |  |
| <a name="con-bufline"></a>`BufLine` |  |  |
| <a name="con-bufblock"></a>`BufBlock` |  |  |

### <a name="type-custom_port_ops"></a>`custom_port_ops`

```sml
datatype custom_port_ops = CustomPortOps of {
  readFn : (Word8Array.array * int * int -> int) option,
  writeFn : (Word8Vector.vector * int * int -> int) option,
  readStrFn : (int array * int * int -> int) option,
  writeStrFn : (int array * int * int -> int) option,
  getPosFn : (unit -> int) option,
  setPosFn : (int -> unit) option,
  closeFn : (unit -> unit) option
}
```

Custom port callback bundle.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-customportops"></a>`CustomPortOps` | `{ readFn : (Word8Array.array * int * int -> int) option, writeFn : (Word8Vector.vector * int * int -> int) option, readStrFn : (int array * int * int -> int) option, writeStrFn : (int array * int * int -> int) option, getPosFn : (unit -> int) option, setPosFn : (int -> unit) option, closeFn : (unit -> unit) option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customportops.readfn"></a>`readFn` | `(Word8Array.array * int * int -> int) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customportops.writefn"></a>`writeFn` | `(Word8Vector.vector * int * int -> int) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customportops.readstrfn"></a>`readStrFn` | `(int array * int * int -> int) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customportops.writestrfn"></a>`writeStrFn` | `(int array * int * int -> int) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customportops.getposfn"></a>`getPosFn` | `(unit -> int) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customportops.setposfn"></a>`setPosFn` | `(int -> unit) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customportops.closefn"></a>`closeFn` | `(unit -> unit) option` |  |

### <a name="type-port_backing"></a>`port_backing`

```sml
datatype port_backing =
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
```

Mutable backing store of a Scheme port.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-backstdin"></a>`BackStdIn` |  |  |
| <a name="con-backstdout"></a>`BackStdOut` |  |  |
| <a name="con-backstderr"></a>`BackStdErr` |  |  |
| <a name="con-backfile"></a>`BackFile` | `{ fd : Posix.IO.file_desc, path : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backfile.fd"></a>`fd` | `Posix.IO.file_desc` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backfile.path"></a>`path` | `string` |  |
| <a name="con-backbytesin"></a>`BackBytesIn` | `{ bytes : Word8Vector.vector, cursor : int ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backbytesin.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backbytesin.cursor"></a>`cursor` | `int ref` |  |
| <a name="con-backbytesout"></a>`BackBytesOut` | `{ chunks : Word8Vector.vector list ref, len : int ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backbytesout.chunks"></a>`chunks` | `Word8Vector.vector list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backbytesout.len"></a>`len` | `int ref` |  |
| <a name="con-backstrin"></a>`BackStrIn` | `{ codes : int array, cursor : int ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backstrin.codes"></a>`codes` | `int array` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backstrin.cursor"></a>`cursor` | `int ref` |  |
| <a name="con-backstrout"></a>`BackStrOut` | `{ chunks : int list list ref, len : int ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backstrout.chunks"></a>`chunks` | `int list list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backstrout.len"></a>`len` | `int ref` |  |
| <a name="con-backcustombin"></a>`BackCustomBin` | `custom_port_ops` |  |
| <a name="con-backcustomtxt"></a>`BackCustomTxt` | `custom_port_ops` |  |
| <a name="con-backtranscoded"></a>`BackTranscoded` | `{ inner : port_state, transcoder : transcoder, utf16Little : bool option ref, pendingCR : bool ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backtranscoded.inner"></a>`inner` | `port_state` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backtranscoded.transcoder"></a>`transcoder` | `transcoder` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backtranscoded.utf16little"></a>`utf16Little` | `bool option ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backtranscoded.pendingcr"></a>`pendingCR` | `bool ref` |  |

### <a name="type-port_state"></a>`port_state`

```sml
datatype port_state = PortState of {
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
```

Runtime Scheme port object.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-portstate"></a>`PortState` | `{ id : int, name : string, dir : port_dir, textual : bool, closed : bool ref, transcoder : transcoder option, bufferMode : buffer_mode ref, pos : int ref, lookaheadBytes : Word8.word list ref, lookaheadChars : int list ref, pendingCR : bool ref, backing : port_backing }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.dir"></a>`dir` | `port_dir` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.textual"></a>`textual` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.closed"></a>`closed` | `bool ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.transcoder"></a>`transcoder` | `transcoder option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.buffermode"></a>`bufferMode` | `buffer_mode ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.pos"></a>`pos` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.lookaheadbytes"></a>`lookaheadBytes` | `Word8.word list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.lookaheadchars"></a>`lookaheadChars` | `int list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.pendingcr"></a>`pendingCR` | `bool ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-portstate.backing"></a>`backing` | `port_backing` |  |

### <a name="type-hashtab_kind"></a>`hashtab_kind`

```sml
datatype hashtab_kind =
    HtEq
  | HtEqv
  | HtGeneric of proc_val * proc_val
```

Hash table lookup mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hteq"></a>`HtEq` |  |  |
| <a name="con-hteqv"></a>`HtEqv` |  |  |
| <a name="con-htgeneric"></a>`HtGeneric` | `proc_val * proc_val` |  |

### <a name="type-hashtable_state"></a>`hashtable_state`

```sml
datatype hashtable_state = HashtabState of {
  id : int,
  kind : hashtab_kind,
  mutable : bool,
  buckets : (scm_val * scm_val) list array ref,
  size : int ref
}
```

Mutable Scheme hash table state.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hashtabstate"></a>`HashtabState` | `{ id : int, kind : hashtab_kind, mutable : bool, buckets : (scm_val * scm_val) list array ref, size : int ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hashtabstate.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hashtabstate.kind"></a>`kind` | `hashtab_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hashtabstate.mutable"></a>`mutable` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hashtabstate.buckets"></a>`buckets` | `(scm_val * scm_val) list array ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hashtabstate.size"></a>`size` | `int ref` |  |

### <a name="type-enum_universe"></a>`enum_universe`

```sml
datatype enum_universe = EnumUniverse of {
  id : int,
  symbols : string vector,
  indexMap : int StringMap.map
}
```

R6RS enumeration universe.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-enumuniverse"></a>`EnumUniverse` | `{ id : int, symbols : string vector, indexMap : int StringMap.map }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-enumuniverse.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-enumuniverse.symbols"></a>`symbols` | `string vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-enumuniverse.indexmap"></a>`indexMap` | `int StringMap.map` |  |

## Fixnum bounds and numeric canonicalization

### <a name="val-fixnumwidth"></a>`fixnumWidth`

```sml
val fixnumWidth : int
```

Width in bits of immediate fixnums (`63` on Rune VMs).

### <a name="val-fixmin"></a>`fixMin`

```sml
val fixMin : IntInf.int
```

Minimum immediate fixnum as [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) (`-2^62`).

### <a name="val-fixmax"></a>`fixMax`

```sml
val fixMax : IntInf.int
```

Maximum immediate fixnum as [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) (`2^62 - 1`).

### <a name="val-fitsfixnum"></a>`fitsFixnum`

```sml
val fitsFixnum : IntInf.int -> bool
```

`fitsFixnum z` is `true` iff `z` fits in a 63-bit signed fixnum.

### <a name="val-intinftoval"></a>`intInfToVal`

```sml
val intInfToVal : IntInf.int -> scm_val
```

`intInfToVal z` returns [`Fix`](#con-fix) when `z` fits in 63 bits, else `Big z`.

### <a name="val-rattoval"></a>`ratToVal`

```sml
val ratToVal : Rational.t -> scm_val
```

`ratToVal q` normalizes `q` to [`Fix`](#con-fix), [`Big`](#con-big), or `Rat q`.

### <a name="val-realnumtoval"></a>`realNumToVal`

```sml
val realNumToVal : real_num -> scm_val
```

`realNumToVal r` projects a [`real_num`](#type-real_num) to canonical [`scm_val`](#type-scm_val).

### <a name="val-valtorealnum"></a>`valToRealNum`

```sml
val valToRealNum : scm_val -> real_num option
```

`valToRealNum v` converts real [`scm_val`](#type-scm_val) ([`Fix`](#con-fix)/[`Big`](#con-big)/[`Rat`](#con-rat)/[`Flo`](#con-flo)) to `SOME r`, else `NONE`.

### <a name="val-isexactzeroreal"></a>`isExactZeroReal`

```sml
val isExactZeroReal : real_num -> bool
```

`isExactZeroReal r` is `true` iff `r` is exact `0`.

### <a name="val-makecomp"></a>`makeComp`

```sml
val makeComp : real_num * real_num -> scm_val
```

`makeComp (re, im)` constructs a canonical complex or real [`scm_val`](#type-scm_val),
collapsing to real only when `im` is exact `0`.

## Symbols, strings, pairs, lists, vectors, and truthiness

### <a name="val-internsym"></a>`internSym`

```sml
val internSym : string -> scm_val
```

`internSym name` interns symbol `name` in the global symbol table.

### <a name="val-symid"></a>`symId`

```sml
val symId : scm_val -> int
```

`symId v` returns the integer symbol id of `Sym (id, _)`, or `~1` otherwise.

### <a name="val-symname"></a>`symName`

```sml
val symName : scm_val -> string
```

`symName v` returns the UTF-8 spelling of `Sym (_, s)`, or `""` otherwise.

### <a name="val-makestr"></a>`makeStr`

```sml
val makeStr : string * bool -> scm_val
```

`makeStr (s, mutable)` decodes UTF-8 string `s` into a Scheme [`Str`](#con-str).

### <a name="val-strtoutf8"></a>`strToUtf8`

```sml
val strToUtf8 : int array -> string
```

`strToUtf8 arr` encodes scalar array `arr` into a UTF-8 `string`.

### <a name="val-cons"></a>`cons`

```sml
val cons : scm_val * scm_val -> scm_val
```

`cons (a, d)` allocates a mutable Scheme pair.

### <a name="val-consimm"></a>`consImm`

```sml
val consImm : scm_val * scm_val -> scm_val
```

`consImm (a, d)` allocates an immutable Scheme pair.

### <a name="val-listtosml"></a>`listToSml`

```sml
val listToSml : scm_val -> scm_val list option
```

`listToSml v` converts a proper finite list to `SOME xs`, returning `NONE`
on improper or cyclic lists.

### <a name="val-smltolist"></a>`smlToList`

```sml
val smlToList : scm_val list -> scm_val
```

`smlToList xs` builds a mutable proper Scheme list from `xs`.

### <a name="val-smltolistimm"></a>`smlToListImm`

```sml
val smlToListImm : scm_val list -> scm_val
```

`smlToListImm xs` builds an immutable proper Scheme list from `xs`.

### <a name="val-istruthy"></a>`isTruthy`

```sml
val isTruthy : scm_val -> bool
```

`isTruthy v` is `false` only for `Bool false`, and `true` for all other
values including [`Nil`](#con-nil).

### <a name="val-freshportid"></a><a name="val-freshhashtabid"></a><a name="val-freshrtdid"></a><a name="val-freshenumid"></a><a name="val-freshparamid"></a>`freshPortId`, `freshHashtabId`, `freshRtdId`, `freshEnumId`, `freshParamId`

```sml
val freshPortId : unit -> int
val freshHashtabId : unit -> int
val freshRtdId : unit -> int
val freshEnumId : unit -> int
val freshParamId : unit -> int
```

`freshPortId ()`, `freshHashtabId ()`, `freshRtdId ()`, `freshEnumId ()`,
`freshParamId ()` allocate monotonic subsystem identifiers.

## Equality, GC-safe lazy object IDs, and tags

### <a name="val-eq"></a>`eq`

```sml
val eq : scm_val * scm_val -> bool
```

`eq (a, b)` implements Scheme `eq?`.

### <a name="val-eqvreal"></a>`eqvReal`

```sml
val eqvReal : real * real -> bool
```

`eqvReal (a, b)` implements IEEE-754 `eqv?` on [`real`](../../../basis/sig/REAL.md#val-fromint) (signed-zero and NaN aware).

### <a name="val-eqv"></a>`eqv`

```sml
val eqv : scm_val * scm_val -> bool
```

`eqv (a, b)` implements Scheme `eqv?`.

### <a name="val-lazyobjid"></a>`lazyObjId`

```sml
val lazyObjId : scm_val -> int
```

`lazyObjId v` returns a deterministic monotonic positive ID for `v`.

IDs are assigned lazily via a GC-safe `ptr_eq` bucketed side table without
ever hashing raw memory addresses.

### <a name="val-objtag"></a>`objTag`

```sml
val objTag : scm_val -> int
```

`objTag v` returns the alphabetical constructor tag `0..28` of `v`.

### <a name="val-formatsimple"></a>`formatSimple`

```sml
val formatSimple : scm_val -> string
```

`formatSimple v` formats `v` safely for error messages and diagnostics.

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_val\_sig.sml; do not edit.</sub>
