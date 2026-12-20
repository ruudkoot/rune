# signature HS_CLASSES

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; **HS_CLASSES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/language/haskell/classes\_sig.sml](../../../../../lib/language/haskell/classes_sig.sml) |

## Synopsis

```sml
signature HS_CLASSES
structure HsClasses :> HS_CLASSES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HsClasses`](../str/HsClasses.md) |  | [lib/language/haskell/classes.sml](../../../../../lib/language/haskell/classes.sml) |

The classes and instances of Haskell 98's checker (the haskell98
roadmap's M13; the Report's 4.3): every class and instance of the
program, for entailment. Instances are not names: every instance a
program declares, or derives, is in force in all of it.

## Interface

<pre>
signature HS_CLASSES =
sig
  type <a href="#type-class">class</a> = {<a href="#fld-class.key">key</a> : string, <a href="#fld-class.supers">supers</a> : HsTypes.pred list, <a href="#fld-class.methods">methods</a> : string list, <a href="#fld-class.kinds">kinds</a> : HsTypes.kind list,
                <a href="#fld-class.defaults">defaults</a> : string list, <a href="#fld-class.fundeps">fundeps</a> : (int list * int list) list}
  datatype <a href="#type-overlap">overlap</a> = <a href="#con-exclusive">Exclusive</a> | <a href="#con-overlappable">Overlappable</a> | <a href="#con-overlapping">Overlapping</a> | <a href="#con-overlaps">Overlaps</a> | <a href="#con-incoherent">Incoherent</a>
  type <a href="#type-instance">instance</a> = {<a href="#fld-instance.id">id</a> : string, <a href="#fld-instance.cls">cls</a> : string, <a href="#fld-instance.tycon">tycon</a> : string, <a href="#fld-instance.vars">vars</a> : int, <a href="#fld-instance.head">head</a> : HsTypes.ty list,
                   <a href="#fld-instance.ctx">ctx</a> : HsTypes.pred list, <a href="#fld-instance.derived">derived</a> : bool, <a href="#fld-instance.home">home</a> : string, <a href="#fld-instance.overlap">overlap</a> : overlap}
  val <a href="#val-simplehead">simpleHead</a> : string * int -&gt; HsTypes.ty list
  val <a href="#val-flexid">flexId</a> : string * HsTypes.ty list -&gt; string
  val <a href="#val-issimple">isSimple</a> : class -&gt; bool
  val <a href="#val-supertag">superTag</a> : class * (int * HsTypes.pred) -&gt; string
  val <a href="#val-supernames">superNames</a> : class -&gt; string list
  type <a href="#type-env">env</a>
  val <a href="#val-empty">empty</a> : env
  val <a href="#val-addclass">addClass</a> : env * class -&gt; env
  val <a href="#val-addinstance">addInstance</a> : env * instance -&gt; env
  val <a href="#val-withcontext">withContext</a> : env * string * HsTypes.pred list -&gt; env
  val <a href="#val-findclass">findClass</a> : env * string -&gt; class option
  val <a href="#val-findinstance">findInstance</a> : env * string * string -&gt; instance option
  val <a href="#val-instances">instances</a> : env -&gt; instance list
  val <a href="#val-instancebyid">instanceById</a> : env * string -&gt; instance option
  val <a href="#val-ofclass">ofClass</a> : env * string -&gt; instance list
  val <a href="#val-bymatching">byMatching</a> : env * string -&gt; bool
  val <a href="#val-instancesof">instancesOf</a> : env * string list -&gt; instance list
  val <a href="#val-classlist">classList</a> : env -&gt; class list
  val <a href="#val-classesat">classesAt</a> : env * string list -&gt; class list
  val <a href="#val-instanceid">instanceId</a> : string * string -&gt; string
  val <a href="#val-showinstance">showInstance</a> : string -&gt; string
  val <a href="#val-superpath">superPath</a> : env * string * string -&gt; string list option
  val <a href="#val-superclasses">superclasses</a> : env * string -&gt; string list
end
</pre>

### <a name="type-class"></a>`class`

```sml
type class = {key : string, supers : HsTypes.pred list, methods : string list, kinds : HsTypes.kind list,
              defaults : string list, fundeps : (int list * int list) list}
```

A class: its key, its superclasses' assertions, its methods' keys,
in order, its parameters' kinds, its defaults and its dependencies.

A class of Haskell 98 has one parameter, and each of its superclasses'
assertions is at it. The assertions are over the parameters, `TGen 0`
to `TGen (n - 1)`. The defaults are keys, in the methods' order: what
an instance of another module that leaves a method out is made of
(4.3.2), so that a default given or taken away moves the class's
fingerprint. The superclasses are the direct ones, and the defaults
the methods it gives a default. A functional dependency is the places
of the parameters that determine and of those they determine, each in
order, as the class writes it (the haskell2010 roadmap's M23); a class
without FunctionalDependencies has none.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class.key"></a>`key` | `string` |  |
| <a name="fld-class.supers"></a>`supers` | `HsTypes.pred list` |  |
| <a name="fld-class.methods"></a>`methods` | `string list` |  |
| <a name="fld-class.kinds"></a>`kinds` | `HsTypes.kind list` |  |
| <a name="fld-class.defaults"></a>`defaults` | `string list` |  |
| <a name="fld-class.fundeps"></a>`fundeps` | `(int list * int list) list` |  |

### <a name="type-overlap"></a>`overlap`

```sml
datatype overlap = Exclusive | Overlappable | Overlapping | Overlaps | Incoherent
```

How an instance may overlap another, by GHC's pragmas (the roadmap's
M22).

Not at all, as Haskell 98's; a more specific one may take its place
(OVERLAPPABLE); it may take a less specific one's (OVERLAPPING); both
(OVERLAPS, and every instance of a module under OverlappingInstances);
or both, and chosen whatever another that is not chosen could match
once a type is known (INCOHERENT).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exclusive"></a>`Exclusive` |  |  |
| <a name="con-overlappable"></a>`Overlappable` |  |  |
| <a name="con-overlapping"></a>`Overlapping` |  |  |
| <a name="con-overlaps"></a>`Overlaps` |  |  |
| <a name="con-incoherent"></a>`Incoherent` |  |  |

### <a name="type-instance"></a>`instance`

```sml
type instance = {id : string, cls : string, tycon : string, vars : int, head : HsTypes.ty list,
                 ctx : HsTypes.pred list, derived : bool, home : string, overlap : overlap}
```

An instance `C t1 ... tn`: its identity, class, type constructor,
number of variables, and head over `TGen 0` to `TGen (vars - 1)`.

With them, its context over the same variables, whether it is
derived, the module that declares it, and how it may overlap another.
The type constructor is that of a head of Haskell 98's shape,
`C (T a1 ... ak)`, by which [`findInstance`](#val-findinstance) finds it, where the
instance overlaps none; "" for any other, found by matching its head
([`ofClass`](#val-ofclass)), whose identity is its head written flat ([`flexId`](#val-flexid)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-instance.id"></a>`id` | `string` |  |
| <a name="fld-instance.cls"></a>`cls` | `string` |  |
| <a name="fld-instance.tycon"></a>`tycon` | `string` |  |
| <a name="fld-instance.vars"></a>`vars` | `int` |  |
| <a name="fld-instance.head"></a>`head` | `HsTypes.ty list` |  |
| <a name="fld-instance.ctx"></a>`ctx` | `HsTypes.pred list` |  |
| <a name="fld-instance.derived"></a>`derived` | `bool` |  |
| <a name="fld-instance.home"></a>`home` | `string` |  |
| <a name="fld-instance.overlap"></a>`overlap` | `overlap` |  |

### <a name="val-simplehead"></a>`simpleHead`

```sml
val simpleHead : string * int -> HsTypes.ty list
```

`simpleHead (tycon, vars)` is the head of Haskell 98's shape at
`tycon`, of `vars` variables: `[T a1 ... ak]`.

### <a name="val-flexid"></a>`flexId`

```sml
val flexId : string * HsTypes.ty list -> string
```

`flexId (cls, head)` is the identity of an instance found by
matching: its class and its head written flat, as Core reads one
name, `C@{Prelude.Int,g0}`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : class -> bool
```

`isSimple c` is whether `c` is of Haskell 98's shape: one parameter,
each superclass's assertion at it.

Its superclasses' dictionaries are named by their classes; another
class's by [`superTag`](#val-supertag).

### <a name="val-supertag"></a>`superTag`

```sml
val superTag : class * (int * HsTypes.pred) -> string
```

`superTag (c, (i, s))` names the field of `c`'s dictionary of its
`i`th superclass assertion `s`: the class of `s` where `c` is simple,
else that and `i`, `S/i`.

### <a name="val-supernames"></a>`superNames`

```sml
val superNames : class -> string list
```

`superNames c` is the classes of `c`'s superclasses' assertions, in
order.

### <a name="type-env"></a>`env`

```sml
type env
```

The classes and instances of a program.

### <a name="val-empty"></a>`empty`

```sml
val empty : env
```

No class and no instance.

### <a name="val-addclass"></a>`addClass`

```sml
val addClass : env * class -> env
```

`addClass (env, c)` is `env` with the class `c`.

### <a name="val-addinstance"></a>`addInstance`

```sml
val addInstance : env * instance -> env
```

`addInstance (env, i)` is `env` with the instance `i`.

### <a name="val-withcontext"></a>`withContext`

```sml
val withContext : env * string * HsTypes.pred list -> env
```

`withContext (env, id, ctx)` is `env` with the context of the
instance `id` replaced, as deriving's fixpoint does.

### <a name="val-findclass"></a>`findClass`

```sml
val findClass : env * string -> class option
```

`findClass (env, key)` is the class of `key`.

### <a name="val-findinstance"></a>`findInstance`

```sml
val findInstance : env * string * string -> instance option
```

`findInstance (env, cls, tycon)` is the instance of `cls` at `tycon`,
a read of the instance's, found or not (HsUsage, H2).

### <a name="val-instances"></a>`instances`

```sml
val instances : env -> instance list
```

`instances env` is every instance of `env`.

### <a name="val-instancebyid"></a>`instanceById`

```sml
val instanceById : env * string -> instance option
```

`instanceById (env, id)` is the instance `id`, a read of nothing.

### <a name="val-ofclass"></a>`ofClass`

```sml
val ofClass : env * string -> instance list
```

`ofClass (env, cls)` is every instance of the class `cls`, by their
identities, a read of them all (HsUsage's instance of `cls` at "",
the roadmap's M22).

### <a name="val-bymatching"></a>`byMatching`

```sml
val byMatching : env * string -> bool
```

`byMatching (env, cls)` is whether the instances of `cls` are found by
matching their heads.

They are where the class has several parameters, or an instance of it
is not of Haskell 98's shape or may overlap.

### <a name="val-instancesof"></a>`instancesOf`

```sml
val instancesOf : env * string list -> instance list
```

`instancesOf (env, homes)` is every instance of `env` that a module of
`homes` declares, in the order of `instances env`.

It costs as those, not as every instance (build-cache-issues.md,
issue 39).

### <a name="val-classlist"></a>`classList`

```sml
val classList : env -> class list
```

`classList env` is every class of `env`.

### <a name="val-classesat"></a>`classesAt`

```sml
val classesAt : env * string list -> class list
```

`classesAt (env, prefixes)` is every class of `env` whose key begins
with one of `prefixes`.

A prefix's classes come after those of the prefixes before it, each
prefix's in the order of `classList env`.

### <a name="val-instanceid"></a>`instanceId`

```sml
val instanceId : string * string -> string
```

`instanceId (cls, tycon)` is the identity of the instance of `cls`
at `tycon`.

### <a name="val-showinstance"></a>`showInstance`

```sml
val showInstance : string -> string
```

`showInstance id` is the instance `id` as a message names it: its
class and its type constructor.

### <a name="val-superpath"></a>`superPath`

```sml
val superPath : env * string * string -> string list option
```

`superPath (env, c, s)` is the classes from `c` to its superclass `s`,
`c` first and `s` last.

Each is the direct superclass of the one before, by the classes of its
assertions ([`superNames`](#val-supernames)); NONE where `s` is no superclass of `c`.

### <a name="val-superclasses"></a>`superclasses`

```sml
val superclasses : env * string -> string list
```

`superclasses (env, c)` is every superclass of `c`, through, by the
classes of their assertions.

---

<sub>Generated by runedoc from lib/language/haskell/classes\_sig.sml; do not edit.</sub>
