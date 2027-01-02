# signature NATIVE_IMAGE

[Native](../README.md) &rsaquo; **NATIVE_IMAGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/native/native\_image\_sig.sml](../../../../lib/native/native_image_sig.sml) |

## Synopsis

```sml
signature NATIVE_IMAGE
structure NativeImage :> NATIVE_IMAGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NativeImage`](../str/NativeImage.md) | An image of native code (NATIVE\_IMAGE): written by the back end beside the program, read by runtime/register/jit/aot.c, whose layout this one follows word for word. | [lib/native/native\_image.sml](../../../../lib/native/native_image.sml) |

An image of native code (docs/plans/performance/ir-and-optimization.md,
M13, delivery (a)): the code the back end made of a program's functions,
which the register VM places in its JIT's region beside the program
(runtime/register/jit/aot.c, `runevm --native`).

## Interface

<pre>
signature NATIVE_IMAGE =
sig
  type <a href="#type-set">set</a> = int vector
  val <a href="#val-setlength">setLength</a> : int -&gt; int
  type <a href="#type-landing">landing</a> = {<a href="#fld-landing.offset">offset</a> : int, <a href="#fld-landing.pc">pc</a> : int, <a href="#fld-landing.mask">mask</a> : IntInf.int, <a href="#fld-landing.set">set</a> : int}
  type <a href="#type-sync">sync</a> = {<a href="#fld-sync.pc">pc</a> : int, <a href="#fld-sync.set">set</a> : int}
  type <a href="#type-func">func</a> = {<a href="#fld-func.id">id</a> : int, <a href="#fld-func.start">start</a> : int, <a href="#fld-func.size">size</a> : int, <a href="#fld-func.regentry">regEntry</a> : int, <a href="#fld-func.frame">frame</a> : int, <a href="#fld-func.need">need</a> : int, <a href="#fld-func.landings">landings</a> : landing list,
               <a href="#fld-func.syncs">syncs</a> : sync list, <a href="#fld-func.sets">sets</a> : set list}
  type <a href="#type-image">image</a> = {<a href="#fld-image.layoutkey">layoutKey</a> : int, <a href="#fld-image.programhash">programHash</a> : int, <a href="#fld-image.programsize">programSize</a> : int, <a href="#fld-image.nprog">nprog</a> : int, <a href="#fld-image.funcs">funcs</a> : func list,
                <a href="#fld-image.code">code</a> : Word8Vector.vector, <a href="#fld-image.helpers">helpers</a> : (int * string) list, <a href="#fld-image.reals">reals</a> : (int * int) list, <a href="#fld-image.flags">flags</a> : int}
  val <a href="#val-version">version</a> : int
  val <a href="#val-hash">hash</a> : Word8Vector.vector -&gt; int
  val <a href="#val-encode">encode</a> : image -&gt; Word8Vector.vector
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; image
end
</pre>

### <a name="type-set"></a>`set`

```sml
type set = int vector
```

Which of a frame's slots past the 64th hold a value: bit i of the k-th number is of slot 64 + 16 k + i.

It has the [`setLength`](#val-setlength) of the frame's slots.

### <a name="val-setlength"></a>`setLength`

```sml
val setLength : int -> int
```

`setLength n` is how many numbers a set of a frame of `n` slots has: 0 up to 64, else four for each 64 past them.

**Example** `List.map NativeImage.setLength [1, 64, 65, 128, 129] = [0, 0, 4, 4, 8]`

### <a name="type-landing"></a>`landing`

```sml
type landing = {offset : int, pc : int, mask : IntInf.int, set : int}
```

A place the code is entered at from outside, by a return.

Its offset from the function's start, the bytecode's pc the frame
shows while it waits there, the frame's slots below 64 that hold a
value there (bit i, slot i), and, of a frame of more than 64, the
number among the function's sets, from 0, of that of its others.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-landing.offset"></a>`offset` | `int` |  |
| <a name="fld-landing.pc"></a>`pc` | `int` |  |
| <a name="fld-landing.mask"></a>`mask` | `IntInf.int` |  |
| <a name="fld-landing.set"></a>`set` | `int` |  |

### <a name="type-sync"></a>`sync`

```sml
type sync = {pc : int, set : int}
```

A place where the code of a frame of more than 64 slots calls into C.

The pc the frame shows there, its own among the function's, and the
number of the set of its slots past the 64th: which of the first 64
hold a value there the code tells the VM itself.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sync.pc"></a>`pc` | `int` |  |
| <a name="fld-sync.set"></a>`set` | `int` |  |

### <a name="type-func"></a>`func`

```sml
type func = {id : int, start : int, size : int, regEntry : int, frame : int, need : int, landings : landing list,
             syncs : sync list, sets : set list}
```

A function's code.

Its id, where it starts in the code and its size, the offset of its
entry for a known call (arguments in registers), its frame's slots,
the room it wants above its base and its landings; and, of a frame of
more than 64 slots, its syncs, and the sets that these and the
landings have, each once.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-func.id"></a>`id` | `int` |  |
| <a name="fld-func.start"></a>`start` | `int` |  |
| <a name="fld-func.size"></a>`size` | `int` |  |
| <a name="fld-func.regentry"></a>`regEntry` | `int` |  |
| <a name="fld-func.frame"></a>`frame` | `int` |  |
| <a name="fld-func.need"></a>`need` | `int` |  |
| <a name="fld-func.landings"></a>`landings` | `landing list` |  |
| <a name="fld-func.syncs"></a>`syncs` | `sync list` |  |
| <a name="fld-func.sets"></a>`sets` | `set list` |  |

### <a name="type-image"></a>`image`

```sml
type image = {layoutKey : int, programHash : int, programSize : int, nprog : int, funcs : func list,
              code : Word8Vector.vector, helpers : (int * string) list, reals : (int * int) list, flags : int}
```

An image: the native code of a program's functions.

The layout it is made for ([`NativeLayout.layoutKey`](../sig/NATIVE_LAYOUT.md#val-layoutkey)), the program's
file it goes with (its hash, [`hash`](#val-hash), and its size), the program's
functions, the functions it has, the code, the slots of the helpers to
fill (offset and name) and those of the real constants (offset and the
constant's index in the program's table), and flags: 1 where some
function gives results past its first in registers to its callers'
native code, which the loader refuses where the program has begun in
the interpreter; 2 where C is called by Windows's convention; 4 for
AArch64; 8 where some frame has raw slots, whose area beside the
stack the loader then makes; and 16 where the code is made for fibers,
as that of a program that spawns some is: without it the loader runs
one fiber alone.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-image.layoutkey"></a>`layoutKey` | `int` |  |
| <a name="fld-image.programhash"></a>`programHash` | `int` |  |
| <a name="fld-image.programsize"></a>`programSize` | `int` |  |
| <a name="fld-image.nprog"></a>`nprog` | `int` |  |
| <a name="fld-image.funcs"></a>`funcs` | `func list` |  |
| <a name="fld-image.code"></a>`code` | `Word8Vector.vector` |  |
| <a name="fld-image.helpers"></a>`helpers` | `(int * string) list` |  |
| <a name="fld-image.reals"></a>`reals` | `(int * int) list` |  |
| <a name="fld-image.flags"></a>`flags` | `int` |  |

### <a name="val-version"></a>`version`

```sml
val version : int
```

[`version`](#val-version) is the version of the layout [`encode`](#val-encode) writes.

### <a name="val-hash"></a>`hash`

```sml
val hash : Word8Vector.vector -> int
```

`hash v` is a hash of the bytes of `v` in 30 bits, which an int of 31
holds, by which an image names its program's file.

It takes three bytes at a time, little-endian, and the one or two that
are left one by one. The loader works out the same (`nat_hash`,
runtime/register/jit/aot.c).

**Example** `NativeImage.hash (Word8Vector.fromList []) = 0x011C9DC5`

### <a name="val-encode"></a>`encode`

```sml
val encode : image -> Word8Vector.vector
```

`encode i` is the file of the image `i`: a header of eleven 32-bit
words, then the helpers, the reals, the functions and the code.

The header holds "RNAT", [`version`](#val-version), the layout's key, the program's
hash and size, its functions, the image's functions, the code's
bytes, the helpers, the reals and the flags, little-endian; the
loader reads it so (runtime/register/jit/aot.c).

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> image
```

`decode v` is the image whose file `v` is, as [`encode`](#val-encode) wrote it.

Raises [`Fail`](../../basis/sig/GENERAL.md#exn-fail) where `v` is not such a file.

---

<sub>Generated by runedoc from lib/native/native\_image\_sig.sml; do not edit.</sub>
