# signature CL_VAL

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_VAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_val\_sig.sml](../../../../../lib/language/lisp/runtime/cl_val_sig.sml) |

## Synopsis

```sml
signature CL_VAL
structure ClVal :> CL_VAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClVal`](../str/ClVal.md) | Core Common Lisp runtime value representation, canonical `CL:NIL`/`CL:T` registries, and GC-safe lazy object identity ([`CL_VAL`](CL_VAL.md)). | [lib/language/lisp/runtime/cl\_val.sml](../../../../../lib/language/lisp/runtime/cl_val.sml) |

Core Common Lisp runtime value representation, canonical numeric
constructors, canonical `CL:NIL` / `CL:T` symbol registries, and GC-safe
lazy object identity ([`objId`](#val-objid)) (docs/plans/language/lisp.md, D5, D20, M7).

Constructor tag indices on [`cl_real`](#type-cl_real), [`cl_val`](#type-cl_val), and [`cl_fun`](#type-cl_fun) follow Rune's
strict ASCII alphabetical tag ordering and are pinned by `ClSupportAbi`.

Alphabetical constructor tags on [`cl_real`](#type-cl_real) (`0..4`):
  0 = Big, 1 = DoubleFloat, 2 = Fix, 3 = Ratio, 4 = SingleFloat

Alphabetical constructor tags on [`cl_val`](#type-cl_val) (`0..21`):
  0  = Arr          8  = Fun         16 = Restart
  1  = Bignum       9  = HashTab     17 = SFloat
  2  = Char         10 = Nil         18 = Stream
  3  = Clos         11 = Pathname    19 = Struct
  4  = Complex      12 = Pkg         20 = Sym
  5  = Cons         13 = RandomState 21 = Unbound
  6  = DFloat       14 = Rat
  7  = Fixnum       15 = Readtable

Alphabetical constructor tags on [`cl_fun`](#type-cl_fun) (`0..6`):
  0 = Fun0, 1 = Fun1, 2 = Fun2, 3 = Fun3, 4 = Fun4, 5 = FunN, 6 = FunNamed

## Contents

[Core runtime value datatypes](#core-runtime-value-datatypes) &middot;
[Global package &amp; symbol registries and canonical constants](#global-package--symbol-registries-and-canonical-constants) &middot;
[Fixnum bounds and numeric constructors](#fixnum-bounds-and-numeric-constructors) &middot;
[Symbol, cons, and string utilities](#symbol-cons-and-string-utilities) &middot;
[Monotonic IDs, tags, and GC-safe lazy object identity](#monotonic-ids-tags-and-gc-safe-lazy-object-identity)

## Interface

<pre>
signature CL_VAL =
sig
  datatype <a href="#type-cl_real">cl_real</a> =
      <a href="#con-big">Big</a> of IntInf.int
    | <a href="#con-doublefloat">DoubleFloat</a> of real
    | <a href="#con-fix">Fix</a> of int
    | <a href="#con-ratio">Ratio</a> of Rational.t
    | <a href="#con-singlefloat">SingleFloat</a> of real
  datatype <a href="#type-cl_array_elem_type">cl_array_elem_type</a> =
      <a href="#con-elemnil">ElemNil</a>
    | <a href="#con-elembit">ElemBit</a>
    | <a href="#con-elemu8">ElemU8</a>
    | <a href="#con-elemchar">ElemChar</a>
    | <a href="#con-elemdfloat">ElemDFloat</a>
    | <a href="#con-elemt">ElemT</a>
  datatype <a href="#type-hashtab_test">hashtab_test</a> =
      <a href="#con-hteq">HtEq</a>
    | <a href="#con-hteql">HtEql</a>
    | <a href="#con-htequal">HtEqual</a>
    | <a href="#con-htequalp">HtEqualp</a>
  datatype <a href="#type-path_comp">path_comp</a> =
      <a href="#con-pathunspec">PathUnspec</a>
    | <a href="#con-pathnil">PathNil</a>
    | <a href="#con-pathwild">PathWild</a>
    | <a href="#con-pathexact">PathExact</a> of string
    | <a href="#con-pathwildstr">PathWildStr</a> of {<a href="#fld-pathwildstr.prefix">prefix</a> : string, <a href="#fld-pathwildstr.suffix">suffix</a> : string}
  datatype <a href="#type-path_dir_item">path_dir_item</a> =
      <a href="#con-dirlit">DirLit</a> of string
    | <a href="#con-dirwild">DirWild</a>
    | <a href="#con-dirwildinferiors">DirWildInferiors</a>
    | <a href="#con-dirup">DirUp</a>
    | <a href="#con-dirback">DirBack</a>
  datatype <a href="#type-path_dir">path_dir</a> =
      <a href="#con-dirunspec">DirUnspec</a>
    | <a href="#con-dirabs">DirAbs</a> of path_dir_item list
    | <a href="#con-dirrel">DirRel</a> of path_dir_item list
  datatype <a href="#type-path_version">path_version</a> =
      <a href="#con-verunspec">VerUnspec</a>
    | <a href="#con-vernil">VerNil</a>
    | <a href="#con-vernewest">VerNewest</a>
    | <a href="#con-verwild">VerWild</a>
    | <a href="#con-verint">VerInt</a> of int
  datatype <a href="#type-stream_dir">stream_dir</a> =
      <a href="#con-streamin">StreamIn</a>
    | <a href="#con-streamout">StreamOut</a>
    | <a href="#con-streaminout">StreamInOut</a>
    | <a href="#con-streamprobe">StreamProbe</a>
  datatype <a href="#type-stream_elem_type">stream_elem_type</a> =
      <a href="#con-streamchar">StreamChar</a>
    | <a href="#con-streamu8">StreamU8</a>
    | <a href="#con-streams8">StreamS8</a>
  datatype <a href="#type-cl_val">cl_val</a> =
      <a href="#con-arr">Arr</a> of cl_array
    | <a href="#con-bignum">Bignum</a> of IntInf.int
    | <a href="#con-char">Char</a> of int
    | <a href="#con-clos">Clos</a> of cl_clos_instance
    | <a href="#con-complex">Complex</a> of cl_real * cl_real
    | <a href="#con-cons">Cons</a> of cl_val ref * cl_val ref
    | <a href="#con-dfloat">DFloat</a> of real
    | <a href="#con-fixnum">Fixnum</a> of int
    | <a href="#con-fun">Fun</a> of cl_fun
    | <a href="#con-hashtab">HashTab</a> of cl_hashtab
    | <a href="#con-nil">Nil</a>
    | <a href="#con-pathname">Pathname</a> of cl_pathname
    | <a href="#con-pkg">Pkg</a> of ClPackage.package
    | <a href="#con-randomstate">RandomState</a> of Random.gen ref
    | <a href="#con-rat">Rat</a> of Rational.t
    | <a href="#con-readtable">Readtable</a> of cl_readtable
    | <a href="#con-restart">Restart</a> of cl_restart
    | <a href="#con-sfloat">SFloat</a> of real
    | <a href="#con-stream">Stream</a> of cl_stream
    | <a href="#con-struct">Struct</a> of cl_struct
    | <a href="#con-sym">Sym</a> of cl_val ClSym.cell
    | <a href="#con-unbound">Unbound</a>
  and <a href="#type-cl_fun">cl_fun</a> =
      <a href="#con-fun0">Fun0</a> of unit -&gt; cl_val
    | <a href="#con-fun1">Fun1</a> of cl_val -&gt; cl_val
    | <a href="#con-fun2">Fun2</a> of cl_val * cl_val -&gt; cl_val
    | <a href="#con-fun3">Fun3</a> of cl_val * cl_val * cl_val -&gt; cl_val
    | <a href="#con-fun4">Fun4</a> of cl_val * cl_val * cl_val * cl_val -&gt; cl_val
    | <a href="#con-funn">FunN</a> of cl_val vector -&gt; cl_val
    | <a href="#con-funnamed">FunNamed</a> of string * cl_fun
  and <a href="#type-cl_array_data">cl_array_data</a> =
      <a href="#con-datanil">DataNil</a> of int
    | <a href="#con-databit">DataBit</a> of Word8Array.array
    | <a href="#con-datau8">DataU8</a> of Word8Array.array
    | <a href="#con-datachar">DataChar</a> of int array
    | <a href="#con-datadfloat">DataDFloat</a> of RealArray.array
    | <a href="#con-datat">DataT</a> of cl_val array
  and <a href="#type-cl_array">cl_array</a> = <a href="#con-clarray">ClArray</a> of {
    <a href="#fld-clarray.id">id</a> : int,
    <a href="#fld-clarray.elemtype">elemType</a> : cl_array_elem_type,
    <a href="#fld-clarray.dims">dims</a> : int list ref,
    <a href="#fld-clarray.totalsize">totalSize</a> : int ref,
    <a href="#fld-clarray.data">data</a> : cl_array_data ref,
    <a href="#fld-clarray.fillptr">fillPtr</a> : int option ref,
    <a href="#fld-clarray.adjustable">adjustable</a> : bool,
    <a href="#fld-clarray.displacedto">displacedTo</a> : cl_array option ref,
    <a href="#fld-clarray.displacedoffset">displacedOffset</a> : int ref
  }
  and <a href="#type-cl_hashtab">cl_hashtab</a> = <a href="#con-clhashtab">ClHashTab</a> of {
    <a href="#fld-clhashtab.id">id</a> : int,
    <a href="#fld-clhashtab.test">test</a> : hashtab_test,
    <a href="#fld-clhashtab.buckets">buckets</a> : (cl_val * cl_val) list array ref,
    <a href="#fld-clhashtab.count">count</a> : int ref,
    <a href="#fld-clhashtab.rehashsize">rehashSize</a> : real,
    <a href="#fld-clhashtab.rehashsizeval">rehashSizeVal</a> : cl_val,
    <a href="#fld-clhashtab.rehashthreshold">rehashThreshold</a> : real
  }
  and <a href="#type-class_wrapper">class_wrapper</a> = <a href="#con-classwrapper">ClassWrapper</a> of {
    <a href="#fld-classwrapper.id">id</a> : int,
    <a href="#fld-classwrapper.classobj">classObj</a> : cl_val ref,
    <a href="#fld-classwrapper.classname">className</a> : ClSym.sym,
    <a href="#fld-classwrapper.slotnames">slotNames</a> : ClSym.sym vector,
    <a href="#fld-classwrapper.obsolete">obsolete</a> : bool ref,
    <a href="#fld-classwrapper.updatefn">updateFn</a> : (cl_clos_instance -&gt; unit) option ref
  }
  and <a href="#type-cl_clos_instance">cl_clos_instance</a> = <a href="#con-clclosinstance">ClClosInstance</a> of {
    <a href="#fld-clclosinstance.id">id</a> : int,
    <a href="#fld-clclosinstance.wrapper">wrapper</a> : class_wrapper ref,
    <a href="#fld-clclosinstance.slots">slots</a> : cl_val array ref,
    <a href="#fld-clclosinstance.funcallable">funcallable</a> : cl_fun option ref
  }
  and <a href="#type-cl_struct_desc">cl_struct_desc</a> = <a href="#con-clstructdesc">ClStructDesc</a> of {
    <a href="#fld-clstructdesc.id">id</a> : int,
    <a href="#fld-clstructdesc.name">name</a> : ClSym.sym,
    <a href="#fld-clstructdesc.parent">parent</a> : cl_struct_desc option,
    <a href="#fld-clstructdesc.slotnames">slotNames</a> : ClSym.sym vector,
    <a href="#fld-clstructdesc.printfn">printFn</a> : cl_fun option
  }
  and <a href="#type-cl_struct">cl_struct</a> = <a href="#con-clstruct">ClStruct</a> of {
    <a href="#fld-clstruct.id">id</a> : int,
    <a href="#fld-clstruct.desc">desc</a> : cl_struct_desc,
    <a href="#fld-clstruct.slots">slots</a> : cl_val array
  }
  and <a href="#type-cl_restart">cl_restart</a> = <a href="#con-clrestart">ClRestart</a> of {
    <a href="#fld-clrestart.id">id</a> : int,
    <a href="#fld-clrestart.name">name</a> : ClSym.sym,
    <a href="#fld-clrestart.function">function</a> : cl_fun,
    <a href="#fld-clrestart.interactive">interactive</a> : cl_fun option,
    <a href="#fld-clrestart.report">report</a> : cl_fun option,
    <a href="#fld-clrestart.test">test</a> : cl_fun option,
    <a href="#fld-clrestart.conditions">conditions</a> : cl_val list ref
  }
  and <a href="#type-cl_readtable">cl_readtable</a> = <a href="#con-clreadtable">ClReadtable</a> of {
    <a href="#fld-clreadtable.id">id</a> : int,
    <a href="#fld-clreadtable.casemode">caseMode</a> : int ref,
    <a href="#fld-clreadtable.payload">payload</a> : exn option ref
  }
  and <a href="#type-cl_pathname">cl_pathname</a> = <a href="#con-clpathname">ClPathname</a> of {
    <a href="#fld-clpathname.id">id</a> : int,
    <a href="#fld-clpathname.host">host</a> : string option,
    <a href="#fld-clpathname.device">device</a> : string option,
    <a href="#fld-clpathname.directory">directory</a> : path_dir,
    <a href="#fld-clpathname.name">name</a> : path_comp,
    <a href="#fld-clpathname.ptype">ptype</a> : path_comp,
    <a href="#fld-clpathname.version">version</a> : path_version,
    <a href="#fld-clpathname.logical">logical</a> : bool
  }
  and <a href="#type-stream_backing">stream_backing</a> =
      <a href="#con-streamstdin">StreamStdIn</a>
    | <a href="#con-streamstdout">StreamStdOut</a>
    | <a href="#con-streamstderr">StreamStdErr</a>
    | <a href="#con-streamtextfilein">StreamTextFileIn</a> of {<a href="#fld-streamtextfilein.path">path</a> : string, <a href="#fld-streamtextfilein.ins">ins</a> : TextIO.instream}
    | <a href="#con-streamtextfileout">StreamTextFileOut</a> of {<a href="#fld-streamtextfileout.path">path</a> : string, <a href="#fld-streamtextfileout.outs">outs</a> : TextIO.outstream}
    | <a href="#con-streambinfilein">StreamBinFileIn</a> of {<a href="#fld-streambinfilein.path">path</a> : string, <a href="#fld-streambinfilein.ins">ins</a> : BinIO.instream}
    | <a href="#con-streambinfileout">StreamBinFileOut</a> of {<a href="#fld-streambinfileout.path">path</a> : string, <a href="#fld-streambinfileout.outs">outs</a> : BinIO.outstream}
    | <a href="#con-streamstringin">StreamStringIn</a> of {<a href="#fld-streamstringin.codes">codes</a> : int array, <a href="#fld-streamstringin.cursor">cursor</a> : int ref, <a href="#fld-streamstringin.endidx">endIdx</a> : int}
    | <a href="#con-streamstringout">StreamStringOut</a> of {<a href="#fld-streamstringout.chunks">chunks</a> : int list list ref, <a href="#fld-streamstringout.len">len</a> : int ref}
    | <a href="#con-streamsynonym">StreamSynonym</a> of cl_val ClSym.cell
    | <a href="#con-streambroadcast">StreamBroadcast</a> of cl_stream list
    | <a href="#con-streamconcatenated">StreamConcatenated</a> of cl_stream list ref
    | <a href="#con-streamtwoway">StreamTwoWay</a> of {<a href="#fld-streamtwoway.input">input</a> : cl_stream, <a href="#fld-streamtwoway.output">output</a> : cl_stream}
    | <a href="#con-streamecho">StreamEcho</a> of {<a href="#fld-streamecho.input">input</a> : cl_stream, <a href="#fld-streamecho.output">output</a> : cl_stream}
    | <a href="#con-streamgray">StreamGray</a> of exn
  and <a href="#type-cl_stream">cl_stream</a> = <a href="#con-clstream">ClStream</a> of {
    <a href="#fld-clstream.id">id</a> : int,
    <a href="#fld-clstream.dir">dir</a> : stream_dir,
    <a href="#fld-clstream.elemtype">elemType</a> : stream_elem_type,
    <a href="#fld-clstream.closed">closed</a> : bool ref,
    <a href="#fld-clstream.unreadchars">unreadChars</a> : int list ref,
    <a href="#fld-clstream.unreadbytes">unreadBytes</a> : Word8.word list ref,
    <a href="#fld-clstream.column">column</a> : int ref,
    <a href="#fld-clstream.backing">backing</a> : stream_backing
  }
  val <a href="#val-pkgregistry">pkgRegistry</a> : ClPackage.registry
  val <a href="#val-symregistry">symRegistry</a> : cl_val ClSym.registry
  val <a href="#val-tval">tVal</a> : cl_val
  val <a href="#val-istruthy">isTruthy</a> : cl_val -&gt; bool
  val <a href="#val-boolval">boolVal</a> : bool -&gt; cl_val
  val <a href="#val-fixnumwidth">fixnumWidth</a> : int
  val <a href="#val-fixmin">fixMin</a> : IntInf.int
  val <a href="#val-fixmax">fixMax</a> : IntInf.int
  val <a href="#val-fitsfixnum">fitsFixnum</a> : IntInf.int -&gt; bool
  val <a href="#val-intinftoval">intInfToVal</a> : IntInf.int -&gt; cl_val
  val <a href="#val-valtointinf">valToIntInf</a> : cl_val -&gt; IntInf.int option
  val <a href="#val-rattoval">ratToVal</a> : Rational.t -&gt; cl_val
  val <a href="#val-realtosingle">realToSingle</a> : real -&gt; real
  val <a href="#val-realtoval">realToVal</a> : cl_real -&gt; cl_val
  val <a href="#val-valtoreal">valToReal</a> : cl_val -&gt; cl_real option
  val <a href="#val-makecomplex">makeComplex</a> : cl_real * cl_real -&gt; cl_val
  val <a href="#val-symtoval">symToVal</a> : ClSym.sym -&gt; cl_val
  val <a href="#val-resolvesym">resolveSym</a> : cl_val -&gt; ClSym.sym option
  val <a href="#val-interninpkg">internInPkg</a> : string * string -&gt; cl_val
  val <a href="#val-interncl">internCl</a> : string -&gt; cl_val
  val <a href="#val-internkw">internKw</a> : string -&gt; cl_val
  val <a href="#val-makeuninterned">makeUninterned</a> : string -&gt; cl_val
  val <a href="#val-cons">cons</a> : cl_val * cl_val -&gt; cl_val
  val <a href="#val-listtosml">listToSml</a> : cl_val -&gt; cl_val list option
  val <a href="#val-smltolist">smlToList</a> : cl_val list -&gt; cl_val
  val <a href="#val-makestring">makeString</a> : string -&gt; cl_val
  val <a href="#val-strtoutf8">strToUtf8</a> : cl_array -&gt; string
  val <a href="#val-freshobjid">freshObjId</a> : unit -&gt; int
  val <a href="#val-valtag">valTag</a> : cl_val -&gt; int
  val <a href="#val-realtag">realTag</a> : cl_real -&gt; int
  val <a href="#val-funtag">funTag</a> : cl_fun -&gt; int
  val <a href="#val-objid">objId</a> : cl_val -&gt; int
end
</pre>

## Core runtime value datatypes

### <a name="type-cl_real"></a>`cl_real`

```sml
datatype cl_real =
    Big of IntInf.int
  | DoubleFloat of real
  | Fix of int
  | Ratio of Rational.t
  | SingleFloat of real
```

Real component of a Common Lisp complex number.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-big"></a>`Big` | `IntInf.int` | exact arbitrary-precision integer |
| <a name="con-doublefloat"></a>`DoubleFloat` | `real` | IEEE-754 binary64 double-float |
| <a name="con-fix"></a>`Fix` | `int` | exact 63-bit immediate fixnum |
| <a name="con-ratio"></a>`Ratio` | `Rational.t` | exact non-integral canonical ratio |
| <a name="con-singlefloat"></a>`SingleFloat` | `real` | IEEE-754 binary32 single-float |

### <a name="type-cl_array_elem_type"></a>`cl_array_elem_type`

```sml
datatype cl_array_elem_type =
    ElemNil
  | ElemBit
  | ElemU8
  | ElemChar
  | ElemDFloat
  | ElemT
```

Specialized element type of a Common Lisp array.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-elemnil"></a>`ElemNil` |  | `NIL` empty-element array |
| <a name="con-elembit"></a>`ElemBit` |  | `BIT` `(0/1)` packed array |
| <a name="con-elemu8"></a>`ElemU8` |  | `(UNSIGNED-BYTE 8)` packed octet array |
| <a name="con-elemchar"></a>`ElemChar` |  | `CHARACTER` Unicode scalar array |
| <a name="con-elemdfloat"></a>`ElemDFloat` |  | `DOUBLE-FLOAT` packed binary64 array |
| <a name="con-elemt"></a>`ElemT` |  | general `T` boxed element array |

### <a name="type-hashtab_test"></a>`hashtab_test`

```sml
datatype hashtab_test =
    HtEq
  | HtEql
  | HtEqual
  | HtEqualp
```

Hash-table equivalence predicate selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hteq"></a>`HtEq` |  | `EQ` identity test |
| <a name="con-hteql"></a>`HtEql` |  | `EQL` numeric/character/identity test |
| <a name="con-htequal"></a>`HtEqual` |  | `EQUAL` structural test |
| <a name="con-htequalp"></a>`HtEqualp` |  | `EQUALP` case-insensitive/numeric structural test |

### <a name="type-path_comp"></a>`path_comp`

```sml
datatype path_comp =
    PathUnspec
  | PathNil
  | PathWild
  | PathExact of string
  | PathWildStr of {prefix : string, suffix : string}
```

Pathname component pattern.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pathunspec"></a>`PathUnspec` |  | `:UNSPECIFIC` / unspecified |
| <a name="con-pathnil"></a>`PathNil` |  | `NIL` component |
| <a name="con-pathwild"></a>`PathWild` |  | `:WILD` wildcard |
| <a name="con-pathexact"></a>`PathExact` | `string` | literal component string |
| <a name="con-pathwildstr"></a>`PathWildStr` | `{prefix : string, suffix : string}` | `*`\-wildcard component |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pathwildstr.prefix"></a>`prefix` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pathwildstr.suffix"></a>`suffix` | `string` |  |

### <a name="type-path_dir_item"></a>`path_dir_item`

```sml
datatype path_dir_item =
    DirLit of string
  | DirWild
  | DirWildInferiors
  | DirUp
  | DirBack
```

Pathname directory segment.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirlit"></a>`DirLit` | `string` | literal directory name |
| <a name="con-dirwild"></a>`DirWild` |  | `:WILD` single-level wildcard |
| <a name="con-dirwildinferiors"></a>`DirWildInferiors` |  | `:WILD-INFERIORS` recursive wildcard |
| <a name="con-dirup"></a>`DirUp` |  | `:UP` parent directory |
| <a name="con-dirback"></a>`DirBack` |  | `:BACK` syntactic parent directory |

### <a name="type-path_dir"></a>`path_dir`

```sml
datatype path_dir =
    DirUnspec
  | DirAbs of path_dir_item list
  | DirRel of path_dir_item list
```

Pathname directory list classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirunspec"></a>`DirUnspec` |  | `:UNSPECIFIC` / `NIL` |
| <a name="con-dirabs"></a>`DirAbs` | `path_dir_item list` | `:ABSOLUTE` directory path |
| <a name="con-dirrel"></a>`DirRel` | `path_dir_item list` | `:RELATIVE` directory path |

### <a name="type-path_version"></a>`path_version`

```sml
datatype path_version =
    VerUnspec
  | VerNil
  | VerNewest
  | VerWild
  | VerInt of int
```

Pathname version specifier.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-verunspec"></a>`VerUnspec` |  | `:UNSPECIFIC` |
| <a name="con-vernil"></a>`VerNil` |  | `NIL` |
| <a name="con-vernewest"></a>`VerNewest` |  | `:NEWEST` |
| <a name="con-verwild"></a>`VerWild` |  | `:WILD` |
| <a name="con-verint"></a>`VerInt` | `int` | explicit positive version integer |

### <a name="type-stream_dir"></a>`stream_dir`

```sml
datatype stream_dir =
    StreamIn
  | StreamOut
  | StreamInOut
  | StreamProbe
```

Stream I/O direction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-streamin"></a>`StreamIn` |  | input-only stream |
| <a name="con-streamout"></a>`StreamOut` |  | output-only stream |
| <a name="con-streaminout"></a>`StreamInOut` |  | bidirectional stream |
| <a name="con-streamprobe"></a>`StreamProbe` |  | closed probe stream |

### <a name="type-stream_elem_type"></a>`stream_elem_type`

```sml
datatype stream_elem_type =
    StreamChar
  | StreamU8
  | StreamS8
```

Stream element representation kind.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-streamchar"></a>`StreamChar` |  | character stream |
| <a name="con-streamu8"></a>`StreamU8` |  | `(UNSIGNED-BYTE 8)` binary stream |
| <a name="con-streams8"></a>`StreamS8` |  | `(SIGNED-BYTE 8)` binary stream |

### <a name="type-cl_val"></a>`cl_val`

```sml
datatype cl_val =
    Arr of cl_array
  | Bignum of IntInf.int
  | Char of int
  | Clos of cl_clos_instance
  | Complex of cl_real * cl_real
  | Cons of cl_val ref * cl_val ref
  | DFloat of real
  | Fixnum of int
  | Fun of cl_fun
  | HashTab of cl_hashtab
  | Nil
  | Pathname of cl_pathname
  | Pkg of ClPackage.package
  | RandomState of Random.gen ref
  | Rat of Rational.t
  | Readtable of cl_readtable
  | Restart of cl_restart
  | SFloat of real
  | Stream of cl_stream
  | Struct of cl_struct
  | Sym of cl_val ClSym.cell
  | Unbound
```

Canonical Common Lisp runtime value (`D20`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arr"></a>`Arr` | `cl_array` | vector, string, bit-vector, or multi-dim array |
| <a name="con-bignum"></a>`Bignum` | `IntInf.int` | arbitrary-precision integer outside fixnum range |
| <a name="con-char"></a>`Char` | `int` | Unicode scalar codepoint `0..#x10FFFF` |
| <a name="con-clos"></a>`Clos` | `cl_clos_instance` | CLOS standard/funcallable instance |
| <a name="con-complex"></a>`Complex` | `cl_real * cl_real` | canonical complex number |
| <a name="con-cons"></a>`Cons` | `cl_val ref * cl_val ref` | mutable 2-ref cons cell |
| <a name="con-dfloat"></a>`DFloat` | `real` | IEEE-754 binary64 double-float (`LONG-FLOAT`) |
| <a name="con-fixnum"></a>`Fixnum` | `int` | 63-bit signed immediate integer |
| <a name="con-fun"></a>`Fun` | `cl_fun` | compiled or primitive function |
| <a name="con-hashtab"></a>`HashTab` | `cl_hashtab` | GC-safe hash table |
| <a name="con-nil"></a>`Nil` |  | canonical `CL:NIL` / `'()` / false |
| <a name="con-pathname"></a>`Pathname` | `cl_pathname` | physical or logical pathname |
| <a name="con-pkg"></a>`Pkg` | `ClPackage.package` | ANSI package |
| <a name="con-randomstate"></a>`RandomState` | `Random.gen ref` | mutable `*RANDOM-STATE*` |
| <a name="con-rat"></a>`Rat` | `Rational.t` | canonical non-integral exact ratio |
| <a name="con-readtable"></a>`Readtable` | `cl_readtable` | readtable wrapper |
| <a name="con-restart"></a>`Restart` | `cl_restart` | active condition restart descriptor |
| <a name="con-sfloat"></a>`SFloat` | `real` | IEEE-754 binary32 single-float (`SHORT-FLOAT`) |
| <a name="con-stream"></a>`Stream` | `cl_stream` | ANSI or Gray stream |
| <a name="con-struct"></a>`Struct` | `cl_struct` | `DEFSTRUCT` or built-in condition struct |
| <a name="con-sym"></a>`Sym` | `cl_val ClSym.cell` | symbol cell (excluding `CL:NIL`) |
| <a name="con-unbound"></a>`Unbound` |  | sentinel for unbound variable/slot cells |

### <a name="type-cl_fun"></a>`cl_fun`

```sml
datatype cl_fun =
    Fun0 of unit -> cl_val
  | Fun1 of cl_val -> cl_val
  | Fun2 of cl_val * cl_val -> cl_val
  | Fun3 of cl_val * cl_val * cl_val -> cl_val
  | Fun4 of cl_val * cl_val * cl_val * cl_val -> cl_val
  | FunN of cl_val vector -> cl_val
  | FunNamed of string * cl_fun
```

Direct-style callable function representation (`D3`, `D22`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fun0"></a>`Fun0` | `unit -> cl_val` | 0-argument function |
| <a name="con-fun1"></a>`Fun1` | `cl_val -> cl_val` | 1-argument function |
| <a name="con-fun2"></a>`Fun2` | `cl_val * cl_val -> cl_val` | 2-argument function |
| <a name="con-fun3"></a>`Fun3` | `cl_val * cl_val * cl_val -> cl_val` | 3-argument function |
| <a name="con-fun4"></a>`Fun4` | `cl_val * cl_val * cl_val * cl_val -> cl_val` | 4-argument function |
| <a name="con-funn"></a>`FunN` | `cl_val vector -> cl_val` | variadic/optional/keyword function |
| <a name="con-funnamed"></a>`FunNamed` | `string * cl_fun` | named wrapper for diagnostics |

### <a name="type-cl_array_data"></a>`cl_array_data`

```sml
datatype cl_array_data =
    DataNil of int
  | DataBit of Word8Array.array
  | DataU8 of Word8Array.array
  | DataChar of int array
  | DataDFloat of RealArray.array
  | DataT of cl_val array
```

Backing storage of a specialized or general array.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-datanil"></a>`DataNil` | `int` | empty-element array backing length |
| <a name="con-databit"></a>`DataBit` | `Word8Array.array` | bit-packed storage |
| <a name="con-datau8"></a>`DataU8` | `Word8Array.array` | byte-packed storage |
| <a name="con-datachar"></a>`DataChar` | `int array` | Unicode codepoint storage |
| <a name="con-datadfloat"></a>`DataDFloat` | `RealArray.array` | unboxed binary64 storage |
| <a name="con-datat"></a>`DataT` | `cl_val array` | boxed general storage |

### <a name="type-cl_array"></a>`cl_array`

```sml
datatype cl_array = ClArray of {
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
```

Common Lisp array descriptor supporting rank \>= 0, fill pointers,
adjustability, and displacement.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clarray"></a>`ClArray` | `{ id : int, elemType : cl_array_elem_type, dims : int list ref, totalSize : int ref, data : cl_array_data ref, fillPtr : int option ref, adjustable : bool, displacedTo : cl_array option ref, displacedOffset : int ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clarray.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clarray.elemtype"></a>`elemType` | `cl_array_elem_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clarray.dims"></a>`dims` | `int list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clarray.totalsize"></a>`totalSize` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clarray.data"></a>`data` | `cl_array_data ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clarray.fillptr"></a>`fillPtr` | `int option ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clarray.adjustable"></a>`adjustable` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clarray.displacedto"></a>`displacedTo` | `cl_array option ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clarray.displacedoffset"></a>`displacedOffset` | `int ref` |  |

### <a name="type-cl_hashtab"></a>`cl_hashtab`

```sml
datatype cl_hashtab = ClHashTab of {
  id : int,
  test : hashtab_test,
  buckets : (cl_val * cl_val) list array ref,
  count : int ref,
  rehashSize : real,
  rehashSizeVal : cl_val,
  rehashThreshold : real
}
```

GC-safe hash table state.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clhashtab"></a>`ClHashTab` | `{ id : int, test : hashtab_test, buckets : (cl_val * cl_val) list array ref, count : int ref, rehashSize : real, rehashSizeVal : cl_val, rehashThreshold : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clhashtab.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clhashtab.test"></a>`test` | `hashtab_test` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clhashtab.buckets"></a>`buckets` | `(cl_val * cl_val) list array ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clhashtab.count"></a>`count` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clhashtab.rehashsize"></a>`rehashSize` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clhashtab.rehashsizeval"></a>`rehashSizeVal` | `cl_val` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clhashtab.rehashthreshold"></a>`rehashThreshold` | `real` |  |

### <a name="type-class_wrapper"></a>`class_wrapper`

```sml
datatype class_wrapper = ClassWrapper of {
  id : int,
  classObj : cl_val ref,
  className : ClSym.sym,
  slotNames : ClSym.sym vector,
  obsolete : bool ref,
  updateFn : (cl_clos_instance -> unit) option ref
}
```

Metaobject-first CLOS class wrapper (`D22`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classwrapper"></a>`ClassWrapper` | `{ id : int, classObj : cl_val ref, className : ClSym.sym, slotNames : ClSym.sym vector, obsolete : bool ref, updateFn : (cl_clos_instance -> unit) option ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-classwrapper.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-classwrapper.classobj"></a>`classObj` | `cl_val ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-classwrapper.classname"></a>`className` | `ClSym.sym` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-classwrapper.slotnames"></a>`slotNames` | `ClSym.sym vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-classwrapper.obsolete"></a>`obsolete` | `bool ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-classwrapper.updatefn"></a>`updateFn` | `(cl_clos_instance -> unit) option ref` |  |

### <a name="type-cl_clos_instance"></a>`cl_clos_instance`

```sml
datatype cl_clos_instance = ClClosInstance of {
  id : int,
  wrapper : class_wrapper ref,
  slots : cl_val array ref,
  funcallable : cl_fun option ref
}
```

CLOS standard or funcallable instance.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clclosinstance"></a>`ClClosInstance` | `{ id : int, wrapper : class_wrapper ref, slots : cl_val array ref, funcallable : cl_fun option ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clclosinstance.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clclosinstance.wrapper"></a>`wrapper` | `class_wrapper ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clclosinstance.slots"></a>`slots` | `cl_val array ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clclosinstance.funcallable"></a>`funcallable` | `cl_fun option ref` |  |

### <a name="type-cl_struct_desc"></a>`cl_struct_desc`

```sml
datatype cl_struct_desc = ClStructDesc of {
  id : int,
  name : ClSym.sym,
  parent : cl_struct_desc option,
  slotNames : ClSym.sym vector,
  printFn : cl_fun option
}
```

Structure type descriptor for `DEFSTRUCT` and core conditions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clstructdesc"></a>`ClStructDesc` | `{ id : int, name : ClSym.sym, parent : cl_struct_desc option, slotNames : ClSym.sym vector, printFn : cl_fun option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstructdesc.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstructdesc.name"></a>`name` | `ClSym.sym` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstructdesc.parent"></a>`parent` | `cl_struct_desc option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstructdesc.slotnames"></a>`slotNames` | `ClSym.sym vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstructdesc.printfn"></a>`printFn` | `cl_fun option` |  |

### <a name="type-cl_struct"></a>`cl_struct`

```sml
datatype cl_struct = ClStruct of {
  id : int,
  desc : cl_struct_desc,
  slots : cl_val array
}
```

Structure instance.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clstruct"></a>`ClStruct` | `{ id : int, desc : cl_struct_desc, slots : cl_val array }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstruct.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstruct.desc"></a>`desc` | `cl_struct_desc` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstruct.slots"></a>`slots` | `cl_val array` |  |

### <a name="type-cl_restart"></a>`cl_restart`

```sml
datatype cl_restart = ClRestart of {
  id : int,
  name : ClSym.sym,
  function : cl_fun,
  interactive : cl_fun option,
  report : cl_fun option,
  test : cl_fun option,
  conditions : cl_val list ref
}
```

Dynamic restart descriptor.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clrestart"></a>`ClRestart` | `{ id : int, name : ClSym.sym, function : cl_fun, interactive : cl_fun option, report : cl_fun option, test : cl_fun option, conditions : cl_val list ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clrestart.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clrestart.name"></a>`name` | `ClSym.sym` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clrestart.function"></a>`function` | `cl_fun` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clrestart.interactive"></a>`interactive` | `cl_fun option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clrestart.report"></a>`report` | `cl_fun option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clrestart.test"></a>`test` | `cl_fun option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clrestart.conditions"></a>`conditions` | `cl_val list ref` |  |

### <a name="type-cl_readtable"></a>`cl_readtable`

```sml
datatype cl_readtable = ClReadtable of {
  id : int,
  caseMode : int ref,
  payload : exn option ref
}
```

Readtable carrier bridging `runtime` and `syntax`/`eval`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clreadtable"></a>`ClReadtable` | `{ id : int, caseMode : int ref, payload : exn option ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clreadtable.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clreadtable.casemode"></a>`caseMode` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clreadtable.payload"></a>`payload` | `exn option ref` |  |

### <a name="type-cl_pathname"></a>`cl_pathname`

```sml
datatype cl_pathname = ClPathname of {
  id : int,
  host : string option,
  device : string option,
  directory : path_dir,
  name : path_comp,
  ptype : path_comp,
  version : path_version,
  logical : bool
}
```

Structured physical or logical pathname.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clpathname"></a>`ClPathname` | `{ id : int, host : string option, device : string option, directory : path_dir, name : path_comp, ptype : path_comp, version : path_version, logical : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clpathname.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clpathname.host"></a>`host` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clpathname.device"></a>`device` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clpathname.directory"></a>`directory` | `path_dir` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clpathname.name"></a>`name` | `path_comp` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clpathname.ptype"></a>`ptype` | `path_comp` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clpathname.version"></a>`version` | `path_version` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clpathname.logical"></a>`logical` | `bool` |  |

### <a name="type-stream_backing"></a>`stream_backing`

```sml
datatype stream_backing =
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
```

Backing implementation of the 7 ANSI stream classes and Gray streams.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-streamstdin"></a>`StreamStdIn` |  |  |
| <a name="con-streamstdout"></a>`StreamStdOut` |  |  |
| <a name="con-streamstderr"></a>`StreamStdErr` |  |  |
| <a name="con-streamtextfilein"></a>`StreamTextFileIn` | `{path : string, ins : TextIO.instream}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamtextfilein.path"></a>`path` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamtextfilein.ins"></a>`ins` | `TextIO.instream` |  |
| <a name="con-streamtextfileout"></a>`StreamTextFileOut` | `{path : string, outs : TextIO.outstream}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamtextfileout.path"></a>`path` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamtextfileout.outs"></a>`outs` | `TextIO.outstream` |  |
| <a name="con-streambinfilein"></a>`StreamBinFileIn` | `{path : string, ins : BinIO.instream}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streambinfilein.path"></a>`path` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streambinfilein.ins"></a>`ins` | `BinIO.instream` |  |
| <a name="con-streambinfileout"></a>`StreamBinFileOut` | `{path : string, outs : BinIO.outstream}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streambinfileout.path"></a>`path` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streambinfileout.outs"></a>`outs` | `BinIO.outstream` |  |
| <a name="con-streamstringin"></a>`StreamStringIn` | `{codes : int array, cursor : int ref, endIdx : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamstringin.codes"></a>`codes` | `int array` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamstringin.cursor"></a>`cursor` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamstringin.endidx"></a>`endIdx` | `int` |  |
| <a name="con-streamstringout"></a>`StreamStringOut` | `{chunks : int list list ref, len : int ref}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamstringout.chunks"></a>`chunks` | `int list list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamstringout.len"></a>`len` | `int ref` |  |
| <a name="con-streamsynonym"></a>`StreamSynonym` | `cl_val ClSym.cell` |  |
| <a name="con-streambroadcast"></a>`StreamBroadcast` | `cl_stream list` |  |
| <a name="con-streamconcatenated"></a>`StreamConcatenated` | `cl_stream list ref` |  |
| <a name="con-streamtwoway"></a>`StreamTwoWay` | `{input : cl_stream, output : cl_stream}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamtwoway.input"></a>`input` | `cl_stream` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamtwoway.output"></a>`output` | `cl_stream` |  |
| <a name="con-streamecho"></a>`StreamEcho` | `{input : cl_stream, output : cl_stream}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamecho.input"></a>`input` | `cl_stream` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamecho.output"></a>`output` | `cl_stream` |  |
| <a name="con-streamgray"></a>`StreamGray` | `exn` |  |

### <a name="type-cl_stream"></a>`cl_stream`

```sml
datatype cl_stream = ClStream of {
  id : int,
  dir : stream_dir,
  elemType : stream_elem_type,
  closed : bool ref,
  unreadChars : int list ref,
  unreadBytes : Word8.word list ref,
  column : int ref,
  backing : stream_backing
}
```

Runtime Common Lisp stream object.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clstream"></a>`ClStream` | `{ id : int, dir : stream_dir, elemType : stream_elem_type, closed : bool ref, unreadChars : int list ref, unreadBytes : Word8.word list ref, column : int ref, backing : stream_backing }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstream.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstream.dir"></a>`dir` | `stream_dir` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstream.elemtype"></a>`elemType` | `stream_elem_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstream.closed"></a>`closed` | `bool ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstream.unreadchars"></a>`unreadChars` | `int list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstream.unreadbytes"></a>`unreadBytes` | `Word8.word list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstream.column"></a>`column` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clstream.backing"></a>`backing` | `stream_backing` |  |

## Global package &amp; symbol registries and canonical constants

### <a name="val-pkgregistry"></a>`pkgRegistry`

```sml
val pkgRegistry : ClPackage.registry
```

Global ANSI package registry (`CL`, `CL-USER`, `KEYWORD`).

### <a name="val-symregistry"></a>`symRegistry`

```sml
val symRegistry : cl_val ClSym.registry
```

Global Lisp-2 symbol cell registry backing [`ClVal.Sym`](#con-sym) and [`ClVal.Nil`](#con-nil).

### <a name="val-tval"></a>`tVal`

```sml
val tVal : cl_val
```

Canonical `CL:T` runtime value.

### <a name="val-istruthy"></a>`isTruthy`

```sml
val isTruthy : cl_val -> bool
```

`isTruthy v` returns `false` iff `v` is [`Nil`](#con-nil).

### <a name="val-boolval"></a>`boolVal`

```sml
val boolVal : bool -> cl_val
```

`boolVal b` returns [`tVal`](#val-tval) when `b` is `true`, else [`Nil`](#con-nil).

## Fixnum bounds and numeric constructors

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

`fitsFixnum z` returns `true` iff `z` fits in a 63-bit signed fixnum.

### <a name="val-intinftoval"></a>`intInfToVal`

```sml
val intInfToVal : IntInf.int -> cl_val
```

`intInfToVal z` returns [`Fixnum`](#con-fixnum) when `z` fits in 63 bits, else `Bignum z`.

### <a name="val-valtointinf"></a>`valToIntInf`

```sml
val valToIntInf : cl_val -> IntInf.int option
```

`valToIntInf v` extracts an exact integer from [`Fixnum`](#con-fixnum) or [`Bignum`](#con-bignum).

### <a name="val-rattoval"></a>`ratToVal`

```sml
val ratToVal : Rational.t -> cl_val
```

`ratToVal q` returns [`Fixnum`](#con-fixnum) or [`Bignum`](#con-bignum) when `q` is integral, else `Rat q`.

### <a name="val-realtosingle"></a>`realToSingle`

```sml
val realToSingle : real -> real
```

`realToSingle r` rounds binary64 `r` to nearest IEEE-754 binary32 single-float.

### <a name="val-realtoval"></a>`realToVal`

```sml
val realToVal : cl_real -> cl_val
```

`realToVal r` projects a [`cl_real`](#type-cl_real) to canonical [`cl_val`](#type-cl_val).

### <a name="val-valtoreal"></a>`valToReal`

```sml
val valToReal : cl_val -> cl_real option
```

`valToReal v` converts real [`cl_val`](#type-cl_val) to `SOME r`, else `NONE`.

### <a name="val-makecomplex"></a>`makeComplex`

```sml
val makeComplex : cl_real * cl_real -> cl_val
```

`makeComplex (re, im)` constructs a canonical complex or real [`cl_val`](#type-cl_val) per CLHS section 12.1.5.5.

## Symbol, cons, and string utilities

### <a name="val-symtoval"></a>`symToVal`

```sml
val symToVal : ClSym.sym -> cl_val
```

`symToVal s` maps [`ClSym.nilSym`](../sig/CL_SYM.md#val-nilsym) to [`Nil`](#con-nil) and any other `s` to its [`Sym`](#con-sym) cell.

### <a name="val-resolvesym"></a>`resolveSym`

```sml
val resolveSym : cl_val -> ClSym.sym option
```

`resolveSym v` resolves [`Nil`](#con-nil) to `SOME ClSym.nilSym` and `Sym c` to `SOME (ClSym.cellSym c)`.

### <a name="val-interninpkg"></a>`internInPkg`

```sml
val internInPkg : string * string -> cl_val
```

`internInPkg (pkgName, symName)` interns `symName` in `pkgName` (raising [`ClPackage.PackageError`](../sig/CL_PACKAGE.md#exn-packageerror) if absent).

### <a name="val-interncl"></a>`internCl`

```sml
val internCl : string -> cl_val
```

`internCl name` interns `name` in `COMMON-LISP`.

### <a name="val-internkw"></a>`internKw`

```sml
val internKw : string -> cl_val
```

`internKw name` interns `name` in `KEYWORD`.

### <a name="val-makeuninterned"></a>`makeUninterned`

```sml
val makeUninterned : string -> cl_val
```

`makeUninterned name` creates a fresh uninterned [`Sym`](#con-sym).

### <a name="val-cons"></a>`cons`

```sml
val cons : cl_val * cl_val -> cl_val
```

`cons (a, d)` allocates a mutable 2-ref cons cell.

### <a name="val-listtosml"></a>`listToSml`

```sml
val listToSml : cl_val -> cl_val list option
```

`listToSml v` converts a proper finite list ([`Nil`](#con-nil) / [`Cons`](#con-cons)) to `SOME xs`, returning `NONE` on dotted or cyclic lists.

### <a name="val-smltolist"></a>`smlToList`

```sml
val smlToList : cl_val list -> cl_val
```

`smlToList xs` builds a proper Common Lisp list from `xs`.

### <a name="val-makestring"></a>`makeString`

```sml
val makeString : string -> cl_val
```

`makeString s` decodes UTF-8 string `s` into a mutable [`Arr`](#con-arr) string.

### <a name="val-strtoutf8"></a>`strToUtf8`

```sml
val strToUtf8 : cl_array -> string
```

`strToUtf8 arr` encodes [`ElemChar`](#con-elemchar) array `arr` to a UTF-8 string.

## Monotonic IDs, tags, and GC-safe lazy object identity

### <a name="val-freshobjid"></a>`freshObjId`

```sml
val freshObjId : unit -> int
```

`freshObjId ()` allocates a unique monotonic positive subsystem ID.

### <a name="val-valtag"></a>`valTag`

```sml
val valTag : cl_val -> int
```

`valTag v` returns the alphabetical constructor tag `0..21` of `v`.

### <a name="val-realtag"></a>`realTag`

```sml
val realTag : cl_real -> int
```

`realTag r` returns the alphabetical constructor tag `0..4` of `r`.

### <a name="val-funtag"></a>`funTag`

```sml
val funTag : cl_fun -> int
```

`funTag f` returns the alphabetical constructor tag `0..6` of `f`.

### <a name="val-objid"></a>`objId`

```sml
val objId : cl_val -> int
```

`objId v` returns a deterministic GC-safe monotonic positive ID for `v`.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_val\_sig.sml; do not edit.</sub>
