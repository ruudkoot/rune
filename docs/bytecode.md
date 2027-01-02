# Rune bytecode (`.rbc`) and VM

`rune` emits a single `.rbc` file per program (basis library included);
`runevm-stack` loads, validates and interprets it. The instruction set and the
primitives are described in `src/isa/stack.sml` and `src/isa/prims.sml`,
from which `runeisa` writes `runtime/stack/opcodes.def`, `runtime/prims.def` and the tables
of the VM and the compiler; `make check-docs` verifies every opcode and
primitive they define is mentioned here.

## File format

All integers are little-endian. `u8`/`u32`/`i32`/`i64` are unsigned 8-bit,
unsigned 32-bit, signed 32-bit and signed 64-bit two's complement.

```
magic       4 bytes   "RUNE"
version     u32       6
fingerprint u32       of the instruction set the file is of (below)
nconsts     u32
consts      nconsts × constant
nglobals    u32       number of global slots
nfuncs      u32
funcs       nfuncs × { code_offset u32, nlocals u32, name_len u32, name bytes }
            # name is what the source called the function, qualified by the
            # structures it is in (`StringCvt.padLeft`); `fn` where nothing
            # names it, `while` for the loop of a while, `<toplevel>` for the
            # program itself. `--disasm` and a fatal error print it.
code_len    u32
code        code_len bytes
nfiles      u32
files       nfiles × { len u32, bytes }      # the sources, as given on the command line
nlines      u32
table_len   u32
lines       table_len bytes                  # nlines entries; see below
nnames      u32
names       nnames × { len u32, bytes }      # of the functions inlined, each once
ninlined    u32
frames_len  u32
frames      frames_len bytes                 # ninlined frames; see below
nmeta       u32                              # 0, or nfuncs: the representations; see below
meta        nmeta × { arity u32, nregs u32, reps nregs × u8,
                      nblocks u32, blocks nblocks × { pc u32, nparams u32, params nparams × u32 },
                      nloops u32, loops nloops × u32 }
```

The version is `6`, and it changes when the layout does (`rbcVersion` in
`src/isa/stack.sml`). A file of version `1`, which has no debug section,
`2`, which has no fingerprint, `3`, whose line table knows nothing of
inlined functions, `4`, which has no representations section, or `5`,
whose ints and words were of 64 bits and which had no constant or
representation of `Int64.int` and `Word64.word`, is refused like any other
version the VM does not know.

**The representations** say, per function, what the compiler knows of it
beside its code, for a target that keeps values out of their tagged slots
(the JIT's tier 2, [plans/jit.md](plans/jit.md), M8): its arity; what each
of its registers holds, as a number -- `0` anything, `1` an int, `2` a
word, `3` a real, `4` a char, `5` a nullary constructor (a bool, an
order), `6` a value in the heap (a tuple, a string, an array, a ref, a
closure, an exception, a datatype of non-nullary constructors only; but a
datatype whose values a front end makes by `unsafe_cast` of another type's,
as rhc's transparent newtype's are its field's, may hold any word), `7`
either a nullary constructor or a value in the heap (a list), `8` unit,
`9` an `Int64.int` and `10` a `Word64.word` (64 bits where an int and a
word are the VM's 63: an immediate, or a small object for a number past
them) -- a register being shared only among values of one representation
(`lib/compiler/backend/regs.sml`); its blocks, each by the `pc` it begins at and
the registers of its parameters, so that the SSA form the compiler had
can be had again; and the `pc`s of its loop heads. The register bytecode
carries the section (`nmeta` is `nfuncs`); the stack bytecode none
(`nmeta` is `0`), and a hand-made file of either may say `0`. The loader
holds the section to the code: a block or a loop begins at an instruction
of its function, and where an instruction says what it writes -- `INT`,
`CONST`, `UNIT`, `CON0`, `CONTAG`, the allocating ones, a `PRIM` whose
result its description types (`prim_result` in `runtime/prims_table.h`) --
the register's representation agrees, or the file is refused ("the
representation of register d of f disagrees with the code at pc").

**The fingerprint** says which instruction set a file is of. `runeisa`
works it out from the descriptions of `src/isa` -- the instructions' names,
operands, stack effects and flow, and the primitives' names, arities and results'
representations (what the loader holds a primitive's register to), in order; for the
register bytecode also which primitives are called by `PRIMPUSH`, those that may
save an image or make the world or the running fiber another -- and writes it into
the generated tables; a VM refuses a file of another instruction set with
"bytecode of another instruction set", and an image of one (whose magic carries the fingerprint) as not an image of this
`runevm`. So an opcode or a primitive may be added, removed or moved, or a
primitive's result change its representation (`file_flush` and `file_close`,
from unit to bool): a file made before is refused rather than read with
another meaning. The
instructions of suspensions (`FORCE`, `ENTER`, `BLACKHOLE`, `UPDATE`) and
the primitives of `IntInf.int` are in both sets' fingerprints, which
`runtime/stack/opcodes.def` and `runtime/register/regs.def` say at their
head, so a file made before them is refused.

**The line table** says where each instruction came from, which is what
`--disasm` prints beside it and what a stack trace reads. Its entries are in
order of `pc`, and each holds the position of the instructions from its `pc`
up to the next entry's; the entry covering a `pc` is the last one that begins
at or before it. Every function's code begins with an entry of its own, where
the function is declared if its first instruction has no position
([ir.md](ir.md), *Positions*), so an instruction is never attributed to
whatever was compiled before it.

An entry is five numbers -- the difference in `pc`, in file, in line, in
column and in inlined frame from the entry before it, counting from
`0, 0, 0, 0, 0`. Each is written
seven bits at a time, least significant first, with the top bit of a byte
saying that another follows; the three that may be negative are folded to a
natural number first (`n` becomes `2n`, and `-n` becomes `2n - 1`) so that a
small difference stays one byte either way. The table is about four bytes an
entry, and costs 14% of a file: `examples/nqueens.rbc` is 46,672 bytes where
without it it would be 41,077. A variable, a constant, a selector and a
`_prim` carry no position of their own -- none of them can fail or call, so
the position of whatever contains them is the one worth having -- which is
what keeps the table to that, and the compiler within its budgets.

The loader refuses a table that does not decode, that has bytes left over, or
whose `pc` is past the code, whose file is not one the table names, or whose
line or column is below 1 (`tests/runtime`). The positions themselves are the
compiler's business: `make check-positions` verifies that every one of them
names a line its file really has.

**Inlined functions.** Where the compiler put a function's code into
another's (middle-end M10), the entries of that code name the function it
came from: their fifth number is a frame of the `frames` table, numbered
from 1 (0: none). A frame is the inlined function's name, where it was
called from, and the frame that call is itself in (0: none; always an
earlier frame): five natural numbers, written seven bits at a time as the
line table's are -- the name's place in `names`, the file, the line, the
column, and the frame. A trace (`vm_print_trace`, `Runtime.trace`) shows each as a
frame of its own: the inlined function at the entry's position, then the
function it was called from at the frame's place, and so on out to the
function whose code it is -- the frames the program would show had nothing
been inlined. A frame inlined in tail position has no place (file, line
and column 0): it took the place of the function it was called from, as a
tail call's frame does, and that function is not shown. The loader
refuses a frame that does not decode, whose name or file is not one the
tables have, or whose parent is not earlier, and a table with bytes left
over.

A constant is a `u8` kind followed by its payload:

| kind | payload | value |
|---|---|---|
| 0 | `i64` | int |
| 1 | `i64` | word (reinterpreted as unsigned) |
| 2 | `u32 len`, ASCII | real, in C `strtod` syntax |
| 3 | `u32 len`, bytes | string |
| 4 | `u8` | char |
| 5 | `i64` | `Int64.int` |
| 6 | `i64` | `Word64.word` (reinterpreted as unsigned) |

An int or a word is 63 bits, and the loader refuses a constant of kind 0
or 1 that is not (a file compiled with `--int-bits=64`, for a VM built to
keep 64).

Functions are listed in increasing `code_offset`; a function's code extends to
the next function's offset (or the end of the code). Function 0 is the program
entry point: the VM calls it with argument `()` and halts when it returns.
`nlocals ≥ 1` is the frame size; local 0 is the argument.

### What is checked

The loader refuses a file, with a message and status 2 and before anything of
it runs, where its structure is not what the VM relies on without a look
(`runtime/loader.c`, and `validate_program_from` of each instruction set,
`runtime/stack/isa_stack.c` and `runtime/register/isa_regs.c`). A count or a
length that the rest of the file cannot bear out is refused before a table of
its size is made. Of the code:

* **Instructions.** An unknown opcode, a truncated instruction, a jump to
  what is no instruction or out of its function, and a constant, global,
  function, local, primitive or builtin exception that there is none of. A
  tag operand is at most 65,535, what an object's header holds, but `CON0`'s
  and `JUMPIFNOTTAG`'s, which may be a nullary constructor's, an immediate,
  are at most 2^30 - 1 (`TAG_BOXED_MAX`, `TAG_IMM_MAX` in `runtime/value.h`;
  [ir.md](ir.md), *Tags by name*); `CONN` makes an object of one field or
  more, and the lowest word of a `SWITCHWORD` is from 0 to 2^30 - 1. A
  switch's table is `JUMP`s of its function, which nothing else jumps into.
* **The end of a function.** Every function has code, and none runs off its
  end.
* **The stack.** In the stack bytecode the stack is as deep on every way to an
  instruction, and never less than the instruction takes. In the register
  bytecode nothing lies above the registers but what a call or a raise
  leaves: a `RESULT` is right after a call or a `PRIMPUSH`, which nothing
  else is after, no jump goes to one, and a `CATCH` is where a handler begins
  and is come to in no other way.
* **Handlers.** As many of the function are installed on every way to an
  instruction, one at least where `POPHANDLER` removes one, and none where a
  `RET`, a `RETN` or a tail call leaves the function: a raise finds no
  handler of a frame that is gone.
* **Arguments.** A known call gives no more than its function has locals. A
  closure that says how many parameters it has (`ARITY`, right after its
  `CLOSURE`; `CLOSUREN`) has from 2 to 64, and no more than its function has
  locals; a call that says how many arguments it gives (`CALLN`,
  `TAILCALLN`) gives from 2 to 64: the VM makes a function for each number
  of the one with each of the other (*Calls through a closure*), of which
  the compiler makes no more than 8. A `RETN` returns from 2 to 16 values,
  and a `RESULTX` takes one that a `RETN` may have left.
* **The representations**, where the file has them: what is said above. A
  unit has the section where the program it is linked to has it, since
  compiled code goes by it.

An image is held to the same (*Resource limits and images*).

### What is trusted

The check is of structure, not of types, and the VM is no sandbox:

* **What a value is.** An instruction that takes a value of another kind than
  it asks for, a tuple's field that is not there, a call of what is no
  closure: the loop and tier 1 of the JIT look at every value, and stop the
  program (`fatal error`, status 2). Tier 2 and native code go by the
  representations and by the shape of a value that the compiler has seen to,
  without a look: with a section that is wrong where the loader cannot tell, or
  code that takes a value for what it is not, they read or write outside an
  object. The tag of a constructor `DECON` and `FIELD` take for granted
  everywhere (`--checked` tests it). A check of the types in the VM is
  planned ([plans/correctness/vm-verifier.md](plans/correctness/vm-verifier.md)).
* **What a primitive does.** A program may do what its user may: files,
  processes, foreign functions, and the raw addresses of the `address_`
  primitives, which read and write where they are told to.
* **Native code** (`P.nat`, and what an executable holds) is the machine's,
  and runs as it stands. `nat_load` holds its tables to the file and to the
  program, so that one that is cut short, another program's or of tables that
  say what is not there is refused; what the instructions themselves are is
  not looked at.
* **An executable's own bytecode** is not checked at all
  ([native.md](native.md), *Executables*), but with `--check-bytecode`.

So run a program, an image or native code of somebody else's as you would
any executable of theirs. The check is there for what is damaged, for what
another version made, and for the compiler's own faults.

### Units (`.rbu`)

A unit's file ([units.md](units.md)) is the code of one unit, numbered
from 0 as a program's is, and what a linker needs to put it beside the
units before it. `rune --units --emit-units DIR` writes one per unit;
`rune -o P.rbc` given unit files, in order, links them into the program
`rune --units` makes of the same sources, byte for byte (`make
check-units`).

```
magic       4 bytes   "RUNU"
version     u32       4
fingerprint u32       of the instruction set its code is of
kind        u32       0: bytecode of that set (native code later)
identity    len u32, bytes   the unit's identity (below)
nunits      u32
units       nunits × { len u32, bytes }   the identities of the units it names
            ... a program's file from nconsts to the representations section,
                its functions, globals, constants, labels, files and inlined
                frames the unit's own, numbered from 0 ...
globals     nglobals × key        the name of each global it names, by index
nimports    u32
imports     nimports × { index u32, key }   a function of a unit before it, by its index here;
                                            the unit's own place and number -1: the next unit's top level
nexports    u32
exports     nexports × { number u32, index u32 }   its functions another unit may call by name
ndeclared   u32       its functions where the representations section has them, else 0
declared    ndeclared × { result u8, ncaptures u32, captures ncaptures × u8 }
                      what each function returns and each slot of its closures holds
nglobalreps u32       nglobals for the register bytecode, else 0
globalreps  nglobalreps × u8   what each global it names holds, where the unit sets it
ncalls      u32       the functions of other units it calls
calls       ncalls × { index u32, arity i32, nmasks u32, masks nmasks × u32, result u32 }
                      by its index here: the arguments it passes (-1: calls of two arities),
                      the representations of each and of what it takes the result as
nreads      u32       nglobals for the register bytecode, else 0
reads       nreads × u32   the representations it reads each global it names as
key         { place u32, number i32 }   a unit's place among those named, 0 being the unit itself,
                                        and the name's number there
```

What the unit *declares*, from Lower (version 3), is for the check of the
register code (`RegVerify`; [ir.md](ir.md), *The register target*):
representations by the numbers of *The representations* below, `0` where
nothing is said, as for a global another unit sets. What it *expects*
(version 4) is for the link's check of the interfaces
([units.md](units.md), *Linking*): a mask has bit `r` set for each
representation `r` it was seen at, `0` where none was. A program's file has
none of it; the VM's loader skips both.

A unit names what units declared by a *key*: the identity of the unit that
declared it and the number the unit's basis gave it
([units.md](units.md), *Names*). The identity is the unit's name and the
hash of its basis, so that a unit names the same things whatever was
compiled before it, and a unit compiled in one compile links with units
of another. The globals whose key is the unit's own are those it sets. A
unit's function 0 is its top level, which ends in a tail call of the next
unit's; a unit's other functions follow it, and an index past them names
an import.

### The units section of a program

A program that `rune --units` linked from units, and that loads units
([units.md](units.md), *Dynamic modules*), ends, after its representations
section, with what each of its units exports, so that a unit loaded into it
while it runs (`Runtime.load`, a dynamic module) can name them by the units'
identities, as it names those of units loaded before it. Linked from unit
files (`rune -o P.rbc A.rbu ...`), a program has it by the same test. Any
other program has none, a program compiled whole among them, and its file
ends with the representations section; a VM that reads one stops there too.

```
nunits      u32
units       nunits × { identity: len u32, bytes;
                       nexports u32;
                       exports nexports × { kind u32, number u32, index u32 } }
            kind 0 a function, by its index in the program; 1 a global
```

A function export numbered `~1` is reserved for the unit's top-level
function. The linker emits it even for a unit with no public declarations;
a successful runtime link publishes it after checking the code.
`rt_linked_units` (the primitive behind `Runtime.linkedUnits`) lists these
identities in first-link order. Referenced names from a failed link are not
listed. The marker records linkage, not execution of the initializer.

The compiler also emits internal source-provenance entries named
`\001RuneSource:HASH:IDENTITY`, with the same reserved function export.
`HASH` is the 32-digit hash (`Pickle.hash`) of the compiler identity, target, source mode
and decoded-source hash from the checked basis, separated by colons. These
are metadata, filtered from `Runtime.linkedUnits`. The compiler adapter
uses them to check host-library source before sharing a unit: its
interface identity alone can survive implementation-only changes.
New unit files preserve this record as an unreferenced entry in their
named-units table. The SML reader retains it in the immutable unit record,
so linking emitted unit files reproduces the original program's inventory
without requiring checked-basis companions. Older units may lack it;
sharing such a host unit through the API is refused. The entry uses the
existing file layouts and is preserved by image serialization.
The runtime ignores a provenance record after raw linking replaces the
unit's reserved function export. The API checks current provenance before
each run and namespaces its own execution units per session; portable
artifact identities are unaffected.

### A unit's basis (`.rbi`)

Beside its code, `--emit-units` writes each unit's basis, what the
compiles after it need of it ([units.md](units.md), *The export basis*):

```
used        3 × varint   what the unit's compile used of each kind of name
source      varint len, bytes   the hash of its source, by which the
                                compiler library checks a source it is
                                given (CompilerApi.readUnit, readMid)
mode        varint len, bytes   how the source was read: ascii, unicode or
                                unicode=latin1 (units.md, Source modes)
offsets     varint n, n × varint   where in its source, and in the others
                                their positions name, the functions copied
                                into the units that name them begin
magic       3 bytes   "RBI"
version     varint    33 (UnitBasis.version)
probe       varint len, bytes   the probe of the compiler's hash
                                (Pickle.probe): a basis made by a
                                compiler whose hash gives other values
                                is not read
name        varint len, bytes   the unit's name
hash        varint len, bytes   the hash of its identity
static      varint len, bytes   the hash of its static layer
units       varint n, n × string   the identities of the units it names
imports     3 × (varint n, n × (varint, varint))   of each kind of name, what
                                it names of other units: the unit's place
                                in units, and the name's number there
referred    varint n, n × varint   the units whose signatures the static
                                layer refers to, by their places in units
counts      3 × varint   its own names of each kind
size        varint    the bytes of the static layer
            ... the static layer: the fixity directives, the environment,
                the signatures, the functors (each its signature: its
                parameter's and its body's summary) and the overloading it
                declared, and of its own type names each's constructors
                and how they lie ...
            ... the ABI layer: as the static layer met them, each value's and
                exception's stamp and flags, each reference's stamps and
                flags, each functor's global and each overloading's
                targets; then each functor's function's Mid and hash where
                it is marked to be inlined, its functions copied into the
                units that name them (each its global and its Mid) and the
                hash of each, the schemes of the globals those name that nothing
                else types, and the tables of its own names and type names.
                A name of a kind is written as built in, the unit's own (a
                number), or another unit's (its place in imports) ...
```

Version 32 (ir-and-optimization M9 again) writes, after the primitive function
a value is, its worker and how that takes its arguments -- the fields of a
tuple, each whole or its own fields, or how many of a curried function's --
and the constant it is, where it is one (*A unit's basis* of
[units.md](units.md), *The export basis*); and the functions copied into the
units that name them are also those of no more than 6 nodes and those that take
a function and are not polymorphic. Version 31 (its M4) takes from what a call
of a function does whether it never returns.

Version 30 (ir-and-optimization M9) keeps the hashes of the functions copied
into the units that name them after all of those functions, and the offsets of
a function's positions from the first of them in each source, that first offset
going before the basis with the hash of the source, in no identity: text put
before such a function moves none of the basis's bytes, and where it moves
lines, the function's hash alone. And there are more of them:
the functions copied into the units that name them are those a library marks,
those that only apply a primitive, and the small polymorphic ones that take a
function or test equality (*A unit's basis* of [units.md](units.md), *The
export basis*), and a body names an earlier unit's function where it has a
copy of it. Version 29 (its M4) writes, beside a function's being known by
name, what a call of it does.

Version 23 (the build-system roadmap's M4) writes a reference's stamps that
an earlier reference of the unit has as a byte 2 and that one's place among
the references whose stamps were written, in the order written: MLton's
functors refer to the same structures again and again.

Version 22 (the build-system roadmap's M4) names the unit of a reference by
its place in `referred`, in the order the static layer meets them: units
holds them in the order both layers meet them, which is not a compile's and
an analysis's alike. The sidecar has of a reference a byte, 0 where its
origins are those of the structure it is, or 1 and its origins.

Version 21 (the build-system roadmap's M4) writes a reference's stamps and
flags as runs: of stamps a byte for the name's form (built in, own, import),
the first's number and how many follow it, and of flags the flag and how many.

Version 20 (the build-system roadmap's M4) lets an environment with origins
be a reference, as one with none: the sidecar holds its origins and each of
its structures' in the order of their names, so that an analysis writes the
static layer a compile writes.

Version 19 (the build-system roadmap's M4) writes the two layers of
[units.md](units.md), *The export basis*, each its own bytes, the static layer
whole before the rest of the ABI layer; the header gains the static layer's
hash and its size. A reader goes through both at once, and an analysis reads
what a compile wrote: the static layer's bytes are the same.

Version 18 (the build-system roadmap's M4) names an earlier unit's names by
a table, and takes the hash of the identity out of the reader's hands. The
bytes hold no identity of another unit where a hash reads them: what the
identity hashes is the magic, the version, the probe, the name and the counts,
the bytes after the header, and what each import is ([units.md](units.md), *The
export basis*). That last is worked out from the session as the basis is
written, and no reader needs it, so the header holds the hash.

Version 17 (the build-system roadmap's M4) keeps of a body a later unit
copies its Mid, a marked functor's parameter's open datatypes and one hash,
the one the usages `inl` and `inlv` compared (since version 30 a value's
fingerprint in place of `inlv`): what the copies take of the
globals the body names, and its lines, went only into that hash, and no
reader kept them. So a basis written again from what loading it left is the
same bytes (`UnitBasis.exportAgain`), which every unit compiled at lint level
2 is held to (`basis-rt`).

Version 16 (the build-system roadmap's M4) moves the origins version 7
added out of the basis, into a sidecar that `UnitBasis.export` gives beside
it and `UnitBasis.load` reads beside it, in the order the basis meets them:
an environment's list of origins after its structures, a signature's and a
functor's origin, and each type name's. No hash covers the sidecar, so a
comment that moves a span moves no identity. A batch compile records no
origin, its sidecar is empty, and `--emit-units` and a cache entry hold
none. A body kept for a later unit to copy stays in the basis with its
positions, since the copy's line table is in that unit's code.

Version 14 (functors-units' M11) begins each environment with a byte: 0
and the environment whole, as before, or 1 and a reference to a structure
of a signature written before, renamed. That is the signature by its unit
(a varint: 0 this unit, whose signatures come before its functors; n + 1
the unit at place n of the header's, since version 22 of `referred`) and its name, the path in it (a
list of strings), the image of each of the structure's own type names in
the order of their first occurrence in it (type functions), and its
values' stamps and whether they are global: each a byte, 0 where they are
the structure's own, or 1 and the list (names; booleans), in the order of
the values by name and then each structure's in turn. Only the
environments of a unit's signatures and functors are references; a unit
of another name loaded in the place of the one named reads the reference
in its signature, as it reads every other name of it, by the paths
([units.md](units.md), *The export basis*).

Version 13 (functors-units' M10) adds, after the functors, the functions
a later unit that names one copies: those marked to be inlined (`inline
val`) and those that only apply a primitive, each its global and its Mid
as the expansion left it, with the functions of the unit it calls and,
like a marked functor's, what it takes of the globals it names; a
position in another unit's source is that unit's name. Then the schemes
of the unit's globals those name that nothing else types, each as a
function of no parameter whose result is the global's type ([units.md](units.md),
*The export basis*).

Version 9 adds the probe, and every hash is rx2fw, two lanes of 63 bits
in 32 hexadecimal digits ([plans/functors-units.md](plans/functors-units.md),
D11), so every identity changed.

Version 11 (functors-units' M7) writes a functor as its signature and the
global of its function to which it is compiled, and the function's Mid
where it is marked to be inlined (its positions in the unit's own source
by nothing but that): no place of its body, which loading no longer
parses again, no declaration environment, signatures, functors or
`allowPrim` of its body, and no list of what its body's names were bound
to; the source's hash and mode are gone from the prefix; each value's
entry says the global it is another of (`Expand.globalAliases`) and the
primitive it applies, and each type name's entry ends with the layout a
functor's body fixed for it, where it has one ([units.md](units.md), *The
export basis*). Version 10 was the prototype's form, under the flag.

Version 8 changed no field: the usages a cache entry keeps were
fingerprinted without the equality of type variables and of a signature's
local names (docs/plans/build-cache-issues.md, issue 16), so an entry made
before is not trusted, and its unit is compiled again.

Version 7 added optional lexical binding origins to environments,
signatures, functors and type-constructor tables (since version 16 in a
sidecar). Static analysis records
source definitions, signature constraints and the lexical owner of copied
functor bodies separately from runtime stamps. Ordinary batch compilation
leaves tracking disabled. Earlier bases are rejected and caches rebuilt;
the bytecode instruction/file versions are unchanged.

Version 6 added a functor's summary (performance M3; version 5 the
source's mode): a cache or a unit file of an earlier version is not read,
and the unit is compiled again (S67 of `tests/incremental/SCENARIOS.md`).

Numbers are varints (seven bits a byte, the high bit set where another
follows; an integer zigzagged). The identity of the unit is its name, an
`@`, and `hash`.

## Values

Every value is one 64-bit word ([runtime.md](runtime.md), *Values and
objects*): an immediate -- `unit`, an `int` or a `word` (63 bits), a
`char`, a nullary constructor (`CON0` with its tag), a `real` whose
exponent allows it -- or a pointer to a heap object. Heap objects:

| kind | contents | used for |
|---|---|---|
| TUPLE | n fields | tuples, records (fields in canonical label order), vectors |
| CON | tag, 1 field or n | datatype constructors with an argument: its argument, or, where the constructor's declared argument is a tuple of n, those n fields (`CONN`; a datatype's tags are by its constructors' names sorted, but lists': `::` is tag 1 of head and tail, `nil` is `CON0 0`; [ir.md](ir.md), *Tags by name*) |
| CLOSURE | function index, environment fields | functions |
| STRING | bytes | strings |
| REF | 1 field | `ref` cells (identity equality) |
| ARRAY | n fields | arrays (identity equality) |
| EXN | constructor, payload | exception values |
| EXNCON | name string | exception constructors; identity is the address |
| REAL | 8 raw bytes | a real that has no immediate: zero, a subnormal, an infinity, NaN, or a number outside 2^-511 to 2^513 |
| BOX | 8 raw bytes | an `Int64.int` or a `Word64.word` that needs its 64th bit |
| THUNK | function index, captured fields; its state in the tag | a suspension of a lazy front end ([ir.md](ir.md), *Suspensions*): unevaluated (0), or under evaluation (1) once its code has said `BLACKHOLE`, when the collector follows none of its fields, the first of which names its evaluator, and those that wait for it, in a program that has spawned a fiber ([runtime.md](runtime.md), *Fibers*); or a selector, unevaluated, `3 + i` (`thunk_selector`), its first capture a tuple, or a value of a data type of one constructor, whose field `i` the collector gives what points to it once the tuple is evaluated (Wadler's rule; the haskell98 roadmap's D17), and `FORCE` gives the register or the top of the stack that holds it before it would `ENTER` it, on every engine ([runtime.md](runtime.md)) |
| IND | its value, then dead fields | a suspension that has its value, made in place by `UPDATE`; a force reads it, and the collector gives what points to one its value, but where a frame runs it (lazy ML's, pinned: the collector's mark `PAD_RUNNING`) or its value is a suspension or an indirection itself ([ir.md](ir.md), *Suspensions*) |

A `THUNK` is the closure `thunk_make` was given, its kind changed in place
(a copy of one that captures nothing, which may be shared), and `UPDATE`
makes it an `IND`. As it loads a program the VM notes whether any function
says `UPDATE` and not `BLACKHOLE` (`Program`'s `reruns`, in
`runtime/register/isa_regs.c` and `runtime/stack/isa_stack.c`): a
suspension in lazy ML's reading, which a force from inside its own code
runs again while it runs. Only then does the collector pin the indirections
a frame still runs (`gc_pin_running`, `PAD_RUNNING`) and guard its shortcut
of an indirection (`ind_may_shortcut`); a program of SML's or Haskell's,
whose suspensions say `BLACKHOLE` at their entry, never pays for either
([ir.md](ir.md), *Suspensions*; D57 and M26 of
[plans/language/haskell98.md](plans/language/haskell98.md)).

Booleans are `CON0 0` (`false`) and `CON0 1` (`true`). Records store their
fields sorted by label (numeric labels first, in numeric order, then
alphabetic), so a tuple `(a, b)` and the record `{1 = a, 2 = b}` are the same
object. Options are `CON0 0` (`NONE`) and `CON 1 x` (`SOME x`).

The heap is managed by a generational copying collector over chunks of 2
MiB -- a nursery of 4 MiB (`runevm-stack --nursery N`) that a minor
collection empties into the old space, which a full collection copies
([runtime.md](runtime.md), *The heap*); the heap's size doubles whenever it
is more than half full after a full collection, or the share `runevm-stack
--heap-fill P` gives, P percent.

## Machine state

* value stack (operands and frame locals; grows on demand),
* frame stack: `{function, return pc, base, closure}`; local `l` is `stack[base + l]`,
* handler stack: `{handler pc, saved sp, saved frame}`,
* globals, constants, and eight builtin exception constructors:
  `0 Match, 1 Bind, 2 Overflow, 3 Div, 4 Subscript, 5 Size, 6 Chr, 7 Domain`;
  and `Loop`, a constructor of the VM's own that no program names, made at the first
  loop, which `ENTER` raises of a suspension that its own fiber evaluates, or that a
  raise left under evaluation ([ir.md](ir.md), *Suspensions*).

Calling convention: push the closure, push the argument, `CALL`. The callee's
frame has the argument in local 0 and the remaining locals initialised to
`unit`; `RET` pops the frame and pushes the result. `TAILCALL` reuses the
current frame. A function called through a closure takes exactly one
argument (curried functions are nested closures; tuples are passed as one
value). A function the compiler knows -- one of the top level -- is called
without a closure: push its `n` arguments and `CALLK f, n`, and they are its
locals 0 to `n-1`; the frame has no closure, so such a function reads no
`ENV` or `SELF`. Every known call of a function passes it the same number of
arguments.

Exceptions: `PUSHHANDLER o` records the current stack and frame depth; `RAISE`
pops the innermost handler, restores its depths, pushes the exception value and
jumps to `o`. If no handler exists the VM prints
`runevm: uncaught exception NAME [payload]` and exits with status 1.

## Instructions

Each instruction is one opcode byte followed by zero or more `i32` operands.
Opcode numbers are assigned in the order of `src/isa/stack.sml`.

| Opcode | Operands | Effect |
|---|---|---|
| `HALT` | | Stop execution. |
| `CONST k` | constant index | Push constant `k`. |
| `INT i` | immediate | Push the int `i` (immediates are kept within ±2^30). |
| `UNIT` | | Push `()`. |
| `CON0 t` | tag | Push nullary constructor `t`. |
| `LOCAL l` / `SETLOCAL l` | slot | Push / pop frame local `l`. |
| `TEELOCAL l` | slot | Store the top of stack into local `l` and leave it there: `SETLOCAL l; LOCAL l` in one. |
| `ENV e` | slot | Push slot `e` of the current closure's environment. |
| `SELF` | | Push the current closure (used for self-recursion). |
| `GLOBAL g` / `SETGLOBAL g` | global | Push / pop global `g`. Reading an unset global is a fatal error. |
| `POP` | | Discard the top of stack. |
| `TUPLE n` | count | Pop `n` values (first pushed is field 0) and push a tuple; `n = 0` pushes `()`. |
| `SELECT i` | index | Pop a tuple, push field `i`. |
| `CON t` | tag | Pop a value, push `t` applied to it. |
| `DECON t` | tag | Pop a constructor value, of tag `t`, push its argument. The tag is tested only under `runevm-stack --checked`. |
| `CONN t, n` | tag, count | Pop `n` values (first pushed is field 0) and push `t` made of them: one object of `n` fields, the tag in its header -- how a constructor whose argument is a tuple of `n` is made (`lib/compiler/backend/rep.sml`). |
| `FIELD t, i` | tag, index | Pop a constructor value that `CONN` made, of tag `t`, push its field `i`. The tag is tested only under `runevm-stack --checked`. |
| `CONTAG` | | Pop a constructor value (nullary or not), push its tag as an int. |
| `CLOSURE f, n` | function, count | Pop `n` values into the environment of a new closure of function `f`. |
| `SETENV e` | slot | Pop value `v`, pop closure `c`, set `c.env[e] := v` (patches mutually recursive closures). |
| `CALL` / `TAILCALL` | | Pop argument, pop closure, call (replacing the frame for `TAILCALL`); a closure of more parameters than one, or a partial application, is the general path's (*Calls through a closure*, below). |
| `ARITY k` | count | The closure on top, just made by `CLOSURE`, takes `k` parameters, `k` from 2: `k` in its header's contag, which a call of more than one argument tests, and in field 0 not its function `f` but `-2 - f`, which a call of one finds negative (*Calls through a closure*, below). |
| `CALLN m` / `TAILCALLN m` | count | Call the closure `m - 1` below the top with the `m - 1` values above it, `m` from 3, which become its locals 0 to `m - 2` (replacing the frame for `TAILCALLN`); a closure of another number of parameters, or a partial application, is the general path's. |
| `CALLK f, n` / `TAILCALLK f, n` | function, count | Call function `f` with the `n` values on top of the stack as its locals 0 to `n-1`, and no closure (replacing the frame for `TAILCALLK`); `n` is at most `f`'s locals. |
| `RET` | | Return the top of stack to the caller. |
| `JUMP o` | offset | Jump to absolute code offset `o`. |
| `JUMPIFNOT o` / `JUMPIF o` | offset | Pop a bool, jump if false / true. |
| `JUMPIFNOTTAG o, t` | offset, tag | Pop a constructor value (nullary or not), jump unless its tag is `t`: what `CONTAG; INT t; PRIM poly_eq; JUMPIFNOT o` does, in one instruction, which is how the compiler tests a constructor in a match. |
| `SWITCH n` | count | Pop a constructor value; where its tag `t` is below `n`, jump to the target of the `t`-th of the `n` `JUMP`s that follow it (a table, never run itself), else go on after them. The loader checks that they are `JUMP`s of the same function. |
| `SWITCHINT n b` | count, immediate | Pop an int or a char `x`; where `x - b` is from 0 to below `n`, jump to the target of the `(x - b)`-th of the `n` `JUMP`s that follow it, as `SWITCH` does, else go on after them, as for an `x` below `b`: a dense run of a match's int or char constants ([plans/performance/big-adts.md](plans/performance/big-adts.md), M9), `b` an immediate below 0 where the run starts there (F3); appended last in both sets, it moved both fingerprints (stack `0x00b83124` to `0x00f9a5a6`, register `0x002a62f3` to `0x00c8d2a8`). |
| `SWITCHWORD n b` | count, immediate | Pop a word `w`; where `w - b`, unsigned, is below `n`, jump to the target of the `(w - b)`-th of the `n` `JUMP`s that follow it, as `SWITCHINT` does, else go on after them: a dense run of a match's word constants (word, Word8, Word16, Word32), from 0 to 2^30 - 1 ([plans/performance/big-adts.md](plans/performance/big-adts.md), F3). A value of another kind stops the program (`SWITCHWORD on non-word`), as one not an int or a char does `SWITCHINT`'s; on the VM that keeps 64 bits (`RUNE_INT64`) a word or an int past 63 bits is a box, in no table, and goes on after it, in the JIT too (where until F3 a box stopped the program). Appended last in both sets, it moved both fingerprints (stack `0x00f9a5a6` to `0x005813cf`, register `0x00c8d2a8` to `0x007de7ab`). |
| `PUSHHANDLER o` / `POPHANDLER` | offset | Install / remove an exception handler. |
| `RAISE` | | Pop an exception value and raise it. |
| `NEWEXN k` | string constant | Create a fresh exception constructor named `k`. |
| `BUILTINEXN i` | 0–7 | Push builtin exception constructor `i`. |
| `MKEXN` | | Pop payload, pop constructor, push an exception value. |
| `EXNCON` / `EXNARG` | | Pop an exception value, push its constructor / payload. |
| `PRIM p` | primitive | Invoke primitive `p`: pops its arguments (first pushed is the first argument) and pushes the result, or raises. |
| `FORCE o` | offset | Where the top of stack is no unevaluated suspension, replace it by its value -- what an indirection holds, else itself -- and jump to `o`; else leave it for the `ENTER` after ([ir.md](ir.md), *Suspensions*). |
| `ENTER` | | Pop argument, pop a suspension, and enter it as `CALL` enters a closure; one under evaluation is a loop, and the exception `Loop` is raised from here. |
| `BLACKHOLE` | | The suspension running goes under evaluation: its code has read what it captured, which the collector no longer follows. |
| `UPDATE` | | Pop a value; the suspension running becomes an indirection to it; one that is an indirection already, lazy ML's that a force from inside it updated first, holds it now. |

### What the stack target promises

The loader checks the structure of the code (*What is checked*). Of the stack
code it makes (`--target=stack`), the compiler promises more, and checks all of it from level 2 of
the lint ([ir.md](ir.md), *The check of the stack code*; `RbcCheck`,
`src/isa/rbccheck.sml`), on the file read back as the loader reads it
(`Rbc`, `src/isa/rbc.sml`):

* the height of the stack above the locals, and the number of handlers the
  function has installed, are the same on every path into an instruction;
* no path pops below the locals, jumps out of its function or runs off its
  end;
* no `RET` or `TAILCALL` is reached with a handler of the function installed,
  and no `POPHANDLER` without one;
* every operand fits an `int` of 31 bits;
* every function is given one number of arguments: what every known call of it
  passes (`CALLK`, `TAILCALLK`), one where it is made a closure (or the `k` of
  the `ARITY k` that follows that `CLOSURE`), one where it is the top level,
  and all its locals for one of the general path's (`<apply K R>`).

`runevm-stack` itself checks the first three on the ways that lead from a
function's entry, and neither of the last two but for what a call may give at the
most (*What is checked*).

## The register bytecode (runtime/register)

`runtime/register`'s loop (`bin/runevm`, `runtime/register/interp.c`; `runtime/register/README.md`
is the VM as built) runs a second instruction set, of 52 registers
instructions (`src/isa/regs.sml`; decision D4 of
[plans/middle-end.md](plans/middle-end.md)). `rune` makes it unless told
`--target=stack`, from `-O1`. Its `.rbc` is laid out as the stack bytecode's, with the
register instruction set's fingerprint (`runtime/register/regs.def`), so that each VM
refuses the other's file and image.

* **Registers** are the slots of the frame, from its base: register 0 is the
  argument (registers 0 to `n-1` the arguments of a known call), the others
  start as `unit`, and `nlocals` of the function table
  is their number. The collector sees every one, as it sees the locals of the
  stack bytecode, since the stack pointer stays above them. Above them a
  frame pushes only the arguments of a primitive, a call's result and the
  exception a raise leaves: the loader works out how deep that goes
  (`maxstack`: the widest primitive, or 1), a call makes room for it, and
  the loop's pushes do not check.
* **Operands** are `i32`, as in the stack bytecode; an instruction that takes
  a list of registers (`TUPLE`, `CLOSURE`, `PRIM`) has them last, as many as
  its count says or as its primitive's arity.
* **Calls** leave their result on the stack, as the stack bytecode's do, and
  the instruction after the call takes it into a register (`RESULT`); a
  handler's code begins with `CATCH`, which takes the exception a raise left
  there. `runtime/register` shares `runevm-stack`'s runtime this way (`build/librune.a`).
  The loop's `RET` writes the value into the register of the `RESULT` the
  caller goes on at and passes over that `RESULT`, so `--count` counts one
  instruction fewer for each call than the code has; a program resumed from
  an image at a `RESULT` takes its value from the stack as before. A
  function whose results go through the return area ([ir.md](ir.md),
  *Results in globals*; plans/ir/mid-proposals.md, M6) returns its first
  value so and the others with it, `RETN n s...`, into the return area
  (`VM.rets`: a worker's, 16 places, roots of the collector, `unit` at the
  start and after an image is loaded; no fiber keeps them, since nothing,
  a switch neither, comes between a `RETN` and the `RESULTX`s that read what it wrote):
  places 1 to `n-1`, which the `RESULTX d
  i` right after the caller's `RESULT` take into registers. Those are
  counted, in the loop and in compiled code alike; nothing else writes the
  area, so a place no `RETN` wrote since holds what one wrote before. The
  stack bytecode has no return area: there results keep their globals.
* **Primitives** done in the loop: the common case of the primitives that need
  nothing of the VM is done from the registers, with nothing pushed (`runtime/register/fastprim.h`), and
  the primitive itself is called for the rest -- an overflow, a divisor of
  zero, an index out of bounds. The result is the primitive's either way,
  which the oracle `register` of `tests/runner/oracles.sml` holds `tests/opt/prims.sml` to on both VMs.
* **A primitive that saves or restores an image** (`rt_save`, `rt_restore`,
  `posix_fork`) is `PRIMPUSH` and `RESULT`, so that a program resumed from
  an image finds its result where `RESULT` takes it; so is `rt_link`, which
  grows the program, so that the loop and compiled code hand the VM to the
  driver after it and the JIT's view of the program is made again; and so are
  those of the fibers (`fiber_spawn`, `fiber_yield`,
  `fiber_wait_park`, `fiber_wait_until`, `fiber_end`) and those that may
  wait for something outside the program (`time_sleep`, `posix_read`,
  `posix_write`, `posix_waitpid`, `net_connect`, `net_accept`, `net_recv`,
  `net_send`, `net_send_bytes`, `net_wait`, `foreign_blocking`,
  `file_read_vec`, `file_read_line`, `file_read_all`, `input_line`,
  `input_all`, `file_wait`, `os_poll`, `os_system`, `posix_exec`,
  `posix_exece`, `posix_spawn`,
  `proc_spawn`, `proc_wait`, `netdb_host_byname`, `netdb_host_byaddr`,
  `net_sendv`, `net_recvfrom`, `net_sendto`, `net_sendto_bytes`,
  `net_recvmsg`, `net_sendmsg`, `net_recvmmsg`, `net_sendmmsg`,
  `net_poller_wait`, `net_resolve`, `net_nameinfo`, `net_icmp_echo`,
  `net_recv_vec`, `net_recvfrom_vec`), so that a
  fiber that gave the worker away goes on at the
  `RESULT`, its value on its own stack ([runtime.md](runtime.md), *Fibers*). These
  are the primitives whose effects say they save an image, may make the
  world another or may switch fibers (`Isa.imagePrimitive`), and the
  compiler's list of them (`RegCodes.imagePrims`) is generated from that,
  as is the VM's of those that may switch (`prim_switches`,
  `runtime/prims_table.h`), `posix_fork` among them. A new primitive that may have to wait for the
  system has the effect `Switches` in `src/isa/prims.sml` and waits as
  `runtime/fiber.h` says (*fibers that wait for what is outside the program*).
  Such a primitive answers `PRIM_NEW_WORLD` or `PRIM_SWITCHED` where the
  loop is to take its state from the VM again; one called by `PRIM` may not.
* **The description says more than the loader checks**
  (`src/isa/regs.sml`): of each register operand, whether the instruction
  reads or writes it and what it holds -- a representation, or what the
  program says of what another operand names (a global's, a constant's, a
  primitive's result, a known callee's parameters); what it does beside its
  operands, above the registers (a primitive's arguments pushed, a call's
  result left for `RESULT`, the exception `CATCH` takes) and to the
  closure (`ENV`, `SELF`); what must come after it (`RESULT` after `CALL`,
  `CALLK` and `PRIMPUSH`, a `SWITCH`'s table of `JUMP`s, `CATCH` at a
  handler's start); and which primitives it may name. `runeisa` writes
  this into the compiler's `RegCodes`, for a check of the code the
  compiler makes ([plans/correctness/linting.md](plans/correctness/linting.md),
  D10); none of it is in the fingerprint, since none of it changes what a
  file means.
* **The JIT** (`docs/plans/jit.md`; `runtime/register/README.md`, The driver
  and Tier 1): `--jit=off|baseline|opt|all` says which functions get
  native code (`RUNEVM_JIT=MODE` in the environment where no `--jit=` is
  given, which `runevm-stack` ignores, since the compiler runs on it), `--jit-stats`
  prints at exit what the JIT did, and `--jit-check` runs a few bytes of
  code from memory for code, made as the JIT makes its own, and exits.
  `--jit-region=once|none` gives the JIT less than the system does: its
  memory mapped once, whose protection changes as code is added, or none, as
  in a sandbox that refuses more (runtime/register/README.md, *The region*).
  `runevm-stack` refuses all four
  options: the JIT is `runtime/register`'s. Compiled code counts, allocates
  and prints what the loop does: the oracle `jit` of `tests/runner/oracles.sml` holds it to that.
  `--trace` runs every instruction interpreted, whatever `--jit=` says.
  `--jit-only=LO-HI`, `odd` or `even` gives code to those functions alone:
  for finding one whose code is wrong by halving, and for the third run
  of the oracle `jit` of `tests/runner/oracles.sml`, in which calls, returns and raises cross between the
  tiers both ways. Under `--jit=opt`, the default since M10 (M6 to M9:
  `--jit=baseline`, tier 1 by the same counters), a function is
  compiled at its Nth call, or when its work -- the iterations of its
  loops and the calls it makes -- reaches N (`--jit-calls=N`,
  `--jit-work=N`; the defaults are the sweep's, plans/jit.md M6), and the interpreter goes on in a function's code
  wherever a run of instructions begins -- a loop's head, the instruction
  after a call, a handler -- the frame being the same; `--jit-stress=N`
  invalidates the callee's code at every Nth call into it, for testing
  that frames return to the interpreter from code that is gone.
  `--deopt-stress=N` makes compiled code leave for the interpreter at
  every Nth instruction boundary (plans/jit.md M11; runtime/register/README.md,
  Deoptimisation), a test that the frame is exact everywhere, which the
  oracle runs at N = 1. `--jit-returns=call` makes compiled code call by
  `call` and return by `ret`, the callee storing the return address as
  its frame's return word, so that the processor predicts returns;
  `--jit-returns=jmp`, the default, returns by a jump through the word
  the caller wrote (plans/native-frames.md, M7). `--jit-perf-map` writes `/tmp/perf-PID.map`, so that `perf record`
  names compiled functions (`jit1:NAME`, `jit2:NAME` by tier). `--jit-dump=DIR`
  writes the code of every function compiled into DIR, each part with
  the bytecode instruction it does and its role (the instruction's own
  work, or the protocol's: the count, a call's frame, a return, a slow
  path, ...), which `bin/rune-measure jit-dump` reads, and perf's jitdump of it
  for `perf inject --jit` and `perf annotate` (runtime/register/README.md,
  *What is measured, and how*). Under
  `--jit=opt` a function is compiled by the same counters at tier 2
  (plans/jit.md M9; runtime/register/README.md, Tier 2), whose code keeps ints,
  words, chars, nullary constructors and reals of the function's
  registers in machine registers and writes them back to their slots at
  every safepoint; `--jit-tier=N` (1 or 2) fixes the tier under any
  mode, so `--jit=all --jit-tier=2` compiles every function at tier 2,
  the fifth run of the oracle `jit` of `tests/runner/oracles.sml` (`RUNEVM_JIT_TIER=N` in the environment
  where no `--jit-tier=` is given, as `RUNEVM_JIT` for the mode: the
  Windows suite runs `tests/lang` at tier 2 so).

| Opcode | Operands | Effect |
|---|---|---|
| `HALT` | | Stop execution. |
| `MOVE d s` | registers | `d := s`. |
| `INT d i` | register, immediate | `d :=` the int `i`. |
| `CONST d k` | register, constant | `d :=` constant `k`. |
| `UNIT d` / `CON0 d t` | register, tag | `d := ()` / the nullary constructor `t`. |
| `GLOBAL d g` / `SETGLOBAL g s` | register, global | `d :=` global `g` / global `g := s`. |
| `ENV d e` / `SELF d` | register, slot | `d :=` slot `e` of the running closure / the running closure. |
| `CALL f x` / `TAILCALL f x` | registers | Call the closure in `f` with `x` (replacing the frame for `TAILCALL`); a closure of more parameters than one, or a partial application, is the general path's (*Calls through a closure*, below). |
| `CALLN f n a...` / `TAILCALLN f n a...` | register, count, registers | Call the closure in `f` with the `n` registers `a...`, `n` from 2, as its registers 0 to `n-1` (replacing the frame for `TAILCALLN`); a closure of another number of parameters, or a partial application, is the general path's. |
| `CALLK f n a...` / `TAILCALLK f n a...` | function, count, registers | Call function `f` with the registers `a...` as its registers 0 to `n-1`, and no closure (replacing the frame for `TAILCALLK`). |
| `RESULT d` | register | `d :=` what the call or `PRIMPUSH` before it left. |
| `RET s` | register | Return `s` to the caller. |
| `RETN n s...` / `RESULTX d i` | count, registers / register, place | Return the first of the `n` registers `s...`, `n` from 2 to 16, as `RET` does, and the others in places 1 to `n-1` of the return area / `d :=` place `i` of the return area, `i` from 1 to 15 (*Calls*, above). |
| `PRIM p d a...` | primitive, register, registers | `d :=` primitive `p` of the registers `a...`, or raise; the common case of some in the loop. |
| `PRIMPUSH p a...` | primitive, registers | Primitive `p` of `a...`, its result left for `RESULT`. |
| `TUPLE d n a...` | register, count, registers | `d :=` a tuple of `a...`; `n = 0` gives `()`. |
| `CLOSURE d f n a...` | register, function, count, registers | `d :=` a closure of function `f` capturing `a...`. |
| `CLOSUREN d f k n a...` | register, function, count, count, registers | `d :=` a closure of function `f`, of `k` parameters (`k` from 2: in its contag), capturing `a...`. |
| `SELECT d i s` | register, index, register | `d :=` field `i` of the tuple in `s`. |
| `CON d t s` / `DECON d s t` / `CONTAG d s` | registers, tag | Build a constructor value / take the argument of one of tag `t` (tested only under `--checked`) / its tag as an int. |
| `CONN d t n a...` / `FIELD d s t i` | registers, tag, count or index | As the stack bytecode's: `d :=` constructor `t` made of the fields `a...` / field `i` of the constructor value in `s`, of tag `t` (tested only under `--checked`). |
| `NEWEXN d k` / `BUILTINEXN d i` | register, string constant or 0–7 | A fresh exception constructor named `k` / builtin constructor `i`. |
| `MKEXN d c x` / `EXNCON d s` / `EXNARG d s` | registers | An exception value / its constructor / its payload. |
| `SETENV c e v` | register, slot, register | `c.env[e] := v` (patches mutually recursive closures). |
| `JUMP o` | offset | Jump to `o`. |
| `JUMPIF s o` / `JUMPIFNOT s o` | register, offset | Jump if `s` is true / false. |
| `JUMPIFNOTTAG s o t` | register, offset, tag | Jump unless the constructor value in `s` has tag `t`. |
| `SWITCH s n` | register, count | As the stack bytecode's `SWITCH`, on the constructor value in `s`. |
| `SWITCHINT s n b` | register, count, immediate | As the stack bytecode's `SWITCHINT`, on the int or char in `s`. |
| `SWITCHWORD s n b` | register, count, immediate | As the stack bytecode's `SWITCHWORD`, on the word in `s`. |
| `PUSHHANDLER o` / `POPHANDLER` | offset | Install / remove an exception handler. |
| `CATCH d` | register | `d :=` the exception a raise left for the handler this begins. |
| `RAISE s` | register | Raise the exception in `s`. |
| `FORCE d s o` | registers, offset | Where `s` holds no unevaluated suspension, `d :=` its value -- what an indirection holds, else what `s` holds -- and jump to `o`; else on to the `ENTER` after it ([ir.md](ir.md), *Suspensions*). |
| `ENTER f x` | registers | Enter the suspension in `f`, as `CALL` enters a closure, with `x`; `RESULT` takes its value. One under evaluation by the fiber that forces it, or left so by a raise, is a loop, and the exception `Loop` is raised from here; one that another fiber evaluates is waited for, and `RESULT` takes the value its `UPDATE` gave. |
| `BLACKHOLE` / `UPDATE s` | register | The suspension running goes under evaluation, its captures read and no longer followed by the collector / becomes an indirection to `s`, or holds `s` now where it is one already (lazy ML's). |

## Calls through a closure

Both instruction sets call through a closure as eval/apply does (the haskell98
roadmap's D15, decided C on 2026-11-13): the closure says how many parameters
its function takes, and the call tests it.

* **A closure's parameters** are in its header's contag: 0 for one, as every
  closure `CLOSURE` makes, else the number, which the stack bytecode's `ARITY`
  and the register bytecode's `CLOSUREN` give it. The compiler makes one of
  more parameters of a curried function's twin (`Uncurry`, [ir.md](ir.md)),
  and a call of several arguments through a closure, `CALLN`, of a chain of
  calls each of whose result the next applies at once. In both bytecodes
  a closure of more parameters than one holds in field 0 not its
  function `f` but `-2 - f` (`CLOSURE_NARY`, `runtime/value.h`),
  negative as a partial application's -1 is, so that a call of one argument
  tests no parameters: the check of the function index it makes anyway
  sends both to the general path (the haskell98 roadmap's item 24, option
  1); `CALLN` tests the contag and takes the function back as `-2 - w`.
* **A partial application** is a `K_CLOSURE` whose field 0 is the int -1, where
  a closure's is its function: its contag is how many more arguments it
  wants, field 1 the closure it applies (never itself a partial application)
  and the fields after it the arguments it was given, in order.
* **The general path.** A call whose closure has as many parameters as the
  call gives arguments enters its function at once. Any other -- a closure of
  more parameters (a partial application made: the call's value, a tail
  call's frame returning it through `<apply return>`), of fewer (the closure
  called with its first arguments and what it gives with the rest, by
  `<apply K R>`), a partial application (what it holds put before the
  arguments, and the call made again) -- is done in C (`reg_apply` in
  `runtime/register/isa_regs.c`, `stack_apply` in `runtime/stack/isa_stack.c`).
  `<apply return>` (its argument returned) and `<apply K R>` (local 0 the
  closure, 1 to K its arguments, K+1 to K+R the rest) are functions the
  loader adds to a program that has a closure of more parameters than one or
  a call of more arguments (those it has not, after each unit too, as the
  REPL loads them), `<apply K R>` for each K up to the most parameters
  and each R up to one less than the most arguments, so each has its native
  code: the JIT's, and in a program of `rune --native` that made with the
  program's own, since the compiler puts them into it (`VmFuncs`,
  [ir.md](ir.md), *The native back end*).
  No trace shows a frame of theirs, nor does the debugger (`is_apply`,
  `runtime/vm.h`): they are the VM's and not the program's, whose calls go
  through them at one level of the optimiser and not at another.
  The JIT keeps a partial application made, one entered with what it wants,
  one given fewer, and a closure of one over-applied, in compiled code
  (`runtime/register/README.md`), and so does native code (`nat_h_apply`,
  `runtime/register/jit/aot.c`).

## Primitives

Primitive numbers follow the order of `src/isa/prims.sml`. The basis library binds
them with `_prim "name" : ty`. Type errors in primitive arguments are fatal VM
errors (they cannot happen for programs produced by `rune`); SML exceptions are
raised as noted.

| Group | Primitives |
|---|---|
| Polymorphic | `poly_eq` (structural equality; refs/arrays/closures by identity), `ptr_eq` (identity, which the compiler also makes of `poly_eq` where the type is a ref or an array, or one side a nullary constructor), `exn_name` (the constructor name of an exception value), `imm_eq` (the equality of two values never in the heap -- ints, words, chars, nullary constructors of a type that has no other -- by tag and bits, which the compiler makes of `poly_eq` where it knows the type is one of those) |
| System (`runtime/sys/sys.h`, ISO C99 core plus `runtime/sys/sys_posix.c`, `runtime/sys/sys_win.c` or `runtime/sys/sys_none.c`) | `sys_errno sys_error_msg sys_error_name sys_error_of_name` (the last failure, its text and its POSIX name), `time_now time_user time_sys time_sleep` (microseconds; a sleep is the fiber's alone where there are several, as is every wait of `posix_waitpid`, `posix_read` and `posix_write`: [runtime.md](runtime.md), *What fibers wait for outside*), `time_gc_user time_gc_sys` (the processor time the collector has taken, which the VM adds up around every collection, for `Timer.checkCPUTimes` and `checkGCTime`), `date_parts date_seconds date_offset date_format` (broken-down time as a nine-element `int list`: second, minute, hour, day, month 0–11, year − 1900, weekday, day of the year, daylight saving; `date_format` is `strftime` in the C locale, written in the core so that it is the same everywhere, which asks the system only for the name of the local zone), `os_system os_getenv`, the file system (`os_mkdir os_rmdir os_chdir os_getcwd os_remove os_rename os_access os_file_kind os_link_kind os_file_size os_mod_time os_set_time os_read_link os_real_path os_tmp_name os_file_id`), directories (`os_open_dir os_read_dir os_rewind_dir os_close_dir`) and descriptors (`os_desc_kind os_poll`). POSIX itself: `posix_const` gives the value of a named constant (an errno, a signal, a flag of `open`, a bit of a file mode), and the rest are the calls behind `Posix` (`posix_fork posix_exec posix_exece posix_waitpid posix_kill posix_alarm posix_pause posix_exit`, the last ending the process with nothing flushed; where the system has no fork, `posix_fork` starts a second VM and hands it this one's state (`runtime/image.c`); `posix_spawn` starts a program with three descriptors as its standard streams, as fork, dup2 and exec would, without the fork (`Unix.execute`); `posix_lock` is `fcntl` with a `struct flock` (the locks of `Posix.IO`), `posix_pathconf` is `pathconf`/`fpathconf` with the limit named without its `_PC_` prefix, and `posix_utime` sets both times of a file; `posix_tcgetattr`, `posix_tcsetattr` and `posix_tcop` are the calls on a terminal (`Posix.TTY`), the process and user numbers (`posix_getpid posix_getppid posix_getuid posix_geteuid posix_getgid posix_getegid posix_setuid posix_setgid posix_getgroups posix_getlogin posix_getpgrp posix_setsid posix_setpgid`), `posix_uname posix_times posix_environ posix_ctermid posix_ttyname posix_isatty posix_sysconf`, `posix_openf posix_close posix_dup posix_dup2 posix_pipe posix_read posix_write posix_lseek posix_fsync posix_fcntl posix_ftruncate posix_stat posix_chmod posix_chown posix_link posix_symlink posix_mkfifo posix_mkdir posix_umask posix_getpw posix_getgr`). Sockets: `socket_create socket_pair socket_bind socket_connect socket_listen socket_accept socket_send socket_sendto socket_recv socket_recvfrom socket_shutdown socket_name socket_peer socket_getopt socket_setopt`, the addresses (`socket_inet_addr socket_unix_addr socket_addr_family socket_inet_parts socket_unix_path`, which keep an address as the bytes of a `sockaddr`, with `socket_inet6_addr` and `socket_inet6_parts` for the `sockaddr_in6` of IPv6 (`INet6Sock`)), the options that are no `int` (`socket_linger`, a `struct linger`; `socket_query`, `FIONREAD` and `sockatmark`) and the databases (`netdb_host_byname netdb_host_byaddr netdb_hostname netdb_proto_byname netdb_proto_bynumber netdb_serv_byname netdb_serv_byport`). A call that fails gives `~1` (`os_mod_time`, whose time may be before 1970, the smallest `int`), or `""` or `[]`, and leaves the reason in `sys_errno` |
| Windows (`lib/basis/windows.sml`; `runtime/sys/sys_win.c`, `ENOSYS` on every other system) | The registry (`win_reg_open win_reg_close win_reg_delete win_reg_enum win_reg_query win_reg_set`, a key being a number of the system layer, the seven at the roots 0 to 6), the machine (`win_config win_version win_volume`), the shell (`win_find_executable win_shell_execute`), programs started with one command line (`win_spawn`) and waited for with the whole code they end with (`win_wait`), and dynamic data exchange (`win_dde_start win_dde_execute win_dde_stop`) |
| Runtime (`lib/basis/runtime.sml`) | The counters the VM keeps for the program it runs, each reading one field and allocating nothing: `rt_instructions` (what `--count` prints), `rt_bytes` and `rt_objects` (allocated since the start, collected or not), `rt_collections`, `rt_live` (the bytes of objects in the heap) and `rt_heap_size` (the heap's size), and of the collections `rt_minor_collections`, `rt_major_collections` (of the whole heap: full collections and the low-pause collector's cycles) and `rt_promoted` (the bytes minor collections promoted); `rt_collect`, which collects the heap on demand; `rt_share`, which makes the heap's equal immutable objects one and gives the bytes it freed ([runtime.md](runtime.md), *Sharing*); `rt_alone b`, after which, with `true`, no other fiber runs, on this worker or another, until the same with `false`, for the few stores of `Dynamic.reload` that the others are to see as one: the fiber waits for nothing in between ([runtime.md](runtime.md), *Workers*); `repl_printer_add`, `Compiler.addPrettyPrinter`, which does nothing where it is run, since the REPL's compiler makes each application of it a call of `RuneShow.addPrinterAt` with the name of the type ([repl.md](repl.md), *Printers of one's own*); `unsafe_cast`, its argument at any type, which the library alone uses, to keep the printers of every type in one table; and `rt_version`, the version the VM was built as, which `--version` prints and `scripts/gen-version.sh` writes from git into `runtime/version.h` and `build/config.sml` alike; `rt_trace` gives the frames of the call stack, innermost first, leaving out the innermost n of them, each as its function's name and the position it is stopped at (the line table above); `rt_raise_mark` and `rt_raise_trace` the frames a raise that leaves the code a REPL runs unwinds, recorded where the REPL marked its handler ([runtime.md](runtime.md), *Stacks, calls and exceptions*); `rt_debug_hook`, `rt_debug_mode`, `rt_debug_user`, `rt_debug_break` and `rt_debug_step` the REPL's debugger -- the function the VM calls where the program stops, what it stops at, and how a stop ends -- and `rt_debug_frames`, `rt_debug_where`, `rt_debug_live`, `rt_debug_local`, `rt_debug_env` and `rt_debug_exn` what it reads of the stopped frames, `rt_debug_return` the last of `<debug>`'s code, and `rt_debug_program` how many functions the program has ([runtime.md](runtime.md), *The debugger*); `rt_save` writes the whole VM to a file for `runevm-stack --restore`, and `rt_restore` makes this VM become the world in such a file, bytecode and all, so that it does not come back (`runtime/image.c`); `rt_link` appends the unit whose file's bytes it is given to the program and gives `SOME` of the closure of its top level, or `NONE`, `rt_link_error` saying why ([runtime.md](runtime.md), *Loading a program*); `rt_interrupt_catch` makes the user's interrupt raise the exception it is given, `rt_interrupt_mask` defers it, and `rt_interrupt_is` tells that exception from others, for the streams that pass it on ([runtime.md](runtime.md), *Interrupts*); `rt_random_bytes` that many bytes of the system's randomness, of which a front makes the token its engine connects with (`src/front/engine.sml`); and `win_event_new` an event of Windows that a child inherits and watches as its interrupt (`RUNE_INTERRUPT_EVENT`), `win_event_set` setting it, `~1` and false on every other system ([runtime.md](runtime.md), *Interrupts*); and what a runner of tests needs of the system ([plans/unit-testing.md](plans/unit-testing.md), M2): `rt_clock_ns`, a monotonic clock (`Runtime.clock`), `rt_processors`, the processors the process may use at once (`Runtime.processors`; [runtime.md](runtime.md), *The machine*), and `proc_spawn`, `proc_wait` and `proc_kill` (`Subprocess`): a child started in a directory, in a process group of its own (a job on Windows) and under limits (`setrlimit` in the child; a job's limits on Windows), with its signals at their default actions; reaped with what it cost (`wait4`; `GetProcessTimes` and the peak working set on Windows); and its group sent a signal, or its job ended |
| Terminal (`lib/basis/terminal.sml`; `runtime/sys/sys.h`) | The terminal of a line editor ([runtime.md](runtime.md), *The terminal*): `term_size` (the window's columns and rows, as a list, `[]` when the descriptor is no terminal), `term_resizes` (how often the window has changed its size since the first call), `term_enter` (raw mode on the first descriptor, or quiet mode where the last argument is 1, with what to write to the second when it is put back), `term_leave`, and `term_read` (at most n bytes typed, waiting at most the milliseconds given: `SOME ""` for nothing, `NONE` at the end or on failure) |
| Pseudo-terminals (`Pty`; `runtime/sys/sys.h`) | `pty_spawn` takes program, argv, environment, directory, columns and rows, returning `[pid, session, reader, writer]`, or `[]` with `sys_errno`. POSIX gives the child a controlling session; Windows uses ConPTY. `pty_resize` takes the session and dimensions, notifies its foreground program, and returns 0 or ~1. `pty_close` closes the session and its borrowed descriptors, discards unread output and disconnects attached programs; the child is reaped separately. Unsupported layers set ENOSYS. These three appended primitives participate in the ISA fingerprint carried by bytecode and saved images. |
| Shared memory (`Shm`; `runtime/sys/sys.h`) | `shm_map` maps `length` bytes of `fd` from `offset` (writable when true), returning an opaque non-negative token or `~1` with `sys_errno`. `shm_unmap` releases `token`, returning `0` or `~1`. `shm_read` copies `len` bytes from `token` at `off`, raising `Size` or `Subscript` on invalid lengths or bounds. `shm_write` copies bytes into `token` at `off`, returning `0` or `~1`. `shm_load32` performs an atomic acquire 32-bit native-endian load at 4-byte-aligned `off`. `shm_store32` performs an atomic release 32-bit native-endian store at 4-byte-aligned `off`, returning `0` or `~1`. `shm_fence` issues a sequential-consistency memory fence. Unsupported layers (`sys_none`) set `ENOSYS`. |
| Networking (`NetSys`; `runtime/sys/sys.h`, Networking; docs/plans/lib/net.md, Part A) | Each call gives `r >= 0`, or `~e` for the error `e` as `sys_errno` numbers it (`EWOULDBLOCK` given as `EAGAIN`), and leaves `sys_errno` alone. An address is the layer's encoding, the same on every system: a family byte -- 0 none, 4 IPv4, 6 IPv6, 1 a Unix path, 2 a Linux abstract name -- then big-endian fields: for IPv4 the port (2 bytes) and the address (4); for IPv6 the port, the flow information (4), the scope id (4) and the address (16); for a Unix name its length (2) and its bytes; a call that gives one writes it at the start of a byte array of at least 112 bytes (else `Subscript`). Domains are 0 inet, 1 inet6, 2 unix; kinds 0 stream, 1 dgram, 2 raw, 3 seqpacket; the flags of a call 1 peek, 2 out-of-band, 4 do not route, 8 wait for all, 16 do not wait; events 1 read, 2 write, 4 urgent, and seen also 8 hang-up and 16 error. A run of a byte array or a string -- the array, an offset and a length, `Subscript` outside it -- is read or written in place, for the length of a call that allocates nothing; the calls that wait (`net_wait`, `net_poller_wait`, the name lookups, `net_icmp_echo`) hold no pointer into the heap. Sockets: `net_socket` (closed on exec; flags 1 non-blocking), `net_socketpair`, `net_nonblocking`, `net_bind net_listen net_connect net_connect_result` (`~EINPROGRESS` where a connection goes on), `net_accept`, `net_recv`, `net_send net_send_bytes` (`MSG_NOSIGNAL` always), `net_sendv` (a gather of at most 1024 runs), `net_recvfrom net_sendto net_sendto_bytes`, `net_recv_vec net_recvfrom_vec` (at most so many bytes as a string of their own, the second with the source's address; `""` where the call failed and at the end, and `file_errno` says which), `net_recvmsg net_sendmsg` (control records of a type, a length of one byte and a value: 1 the destination or source with its interface, 4 bytes, then the address; 2 the traffic class; 3 the hop limit; 4 the segment size of GRO or GSO, 2 bytes; 5 the datagram was cut; 6 the control data was), `net_recvmmsg net_sendmmsg` (up to 64 datagrams; one at a time where the system has no batches), `net_shutdown net_close net_local net_peer`, `net_sendfile` (`~ENOSYS` where the system has no copy of its own). Options by NetSys's numbers (`NetSys.Opt`, `NET_OPT_*` of `sys.h`): `net_getopt net_setopt`, and `net_setopt_bytes net_getopt_bytes` for records (a membership: the interface, 4 bytes, the group's address and a source's or the family 0; `TCP_INFO`; the peer's credentials). Waiting: `net_wait` on one socket and the pollers (`net_poller_new net_poller_ctl net_poller_wait net_poller_close net_poller_backend`: epoll on Linux, poll elsewhere, WSAPoll on Windows; records of 8 bytes, a token and the events, big-endian); a wait the user's interrupt ends raises it where the mask lets it, and else goes on with the time left. Where the program has several fibers, `net_connect`, `net_accept`, `net_recv`, `net_recv_vec`, `net_send`, `net_send_bytes` and `net_wait` make their fiber wait and no other. Names: `net_resolve` (getaddrinfo) and `net_nameinfo` (getnameinfo) answer a string that begins with a status of 4 bytes -- 0, a code of the resolver's 1 to 9, or `~e` -- `net_interfaces` the machine's interfaces likewise, `net_if_index net_if_name`. `net_icmp_echo` is Windows' `IcmpSendEcho2` and `~ENOSYS` elsewhere; `net_stable_bytes` is the least length of a byte array the collector never moves (its large objects'), `~1` with no nursery. `sys_none` answers `~ENOSYS`. |
| Real, from the C library (ISO C99) | `real_floor_r real_ceil_r real_trunc_r real_round_r` (integral reals; `real_round_r` rounds ties to even in every rounding mode), `real_sign_bit`, `real_copy_sign`, `real_to_bits real_from_bits` (the 64 bits of IEEE 754 binary64 as a `Word64.word`, for `PackReal`), `real_to_single real_single_from_string` (rounding to IEEE 754 binary32 and C `strtof`, for `Real32`), `real_frexp_man real_frexp_exp real_ldexp` (`frexp`, `ldexp`), `real_next_after`, `real_rem` (`fmod`), `real_fmt_e real_fmt_f` (`printf` `%.*e` and `%.*f` of a finite real; `Size` for a precision that is negative or above 100000), `real_shortest` (the `%.*e` text with the fewest digits that reads back as the same real), `real_set_round real_get_round` (0 nearest, 1 downward, 2 upward, 3 toward zero), `real_sinh real_cosh real_tanh` |
| Int (63 bits, the VM's immediate; `Overflow` checked) | `int_add int_sub int_mul int_div int_mod int_quot int_rem int_neg int_abs int_lt int_le int_gt int_ge int_order int_to_string int_from_string int_to_char int_to_real` — `int_div/int_mod` floor, `int_quot/int_rem` truncate, both raise `Div` on zero; `int_to_char` raises `Chr`; `int_order` gives `LESS`, `EQUAL` or `GREATER`, and so do `word_order`, `char_order` and `string_order`, which `compare` of each structure is bound to |
| Int modulo its bits, and its bits (Haskell's `Int`: the haskell2010 roadmap's D21 and D22; SML makes none) | `int_add_wrap int_sub_wrap int_mul_wrap int_neg_wrap int_abs_wrap int_quot_wrap int_div_wrap intinf_to_int_wrap int_andb int_orb int_xorb int_notb int_lsl int_lsr int_asr` — the arithmetic modulo 2^63, the int's bits (2^64 under `RUNE_INT64`), in two's complement, so that none raises `Overflow`: the least int is its own negation and absolute value, and its quotient by `~1`, truncated or floored, is itself; `int_quot_wrap` and `int_div_wrap` raise `Div` on zero; `intinf_to_int_wrap` gives the int of an `IntInf.int`'s low bits (Haskell's `fromInteger`). The bit operations are those of the two's complement bits; a shift's count is an int, and one of the int's width or more, or a negative one (read without a sign), shifts every bit out: `int_lsl` and `int_lsr` give 0 and `int_asr` 0 or `~1` by the sign; `int_lsr` shifts the int's bits read without a sign, zeros filling. Done in the register loop (`fastprim.h`) and by the JIT in line, but for `int_abs_wrap`; appended last, together, they moved both fingerprints once (stack `0x0045a9e1` to `0x00dcee78`, register `0x00ae541f` to `0x0095055d`) |
| Word (63 bits, wrapping) | `word_add word_sub word_mul word_div word_mod word_lt word_le word_gt word_ge word_order word_neg word_andb word_orb word_xorb word_notb word_lsl word_lsr word_to_int word_to_int_x word_from_int word_to_string` — `word_div/word_mod` raise `Div`; `word_to_int` raises `Overflow`; `word_to_string` is uppercase hex |
| `Int64.int` (64 bits on every VM, `Overflow` checked) | `int64_add int64_sub int64_mul int64_div int64_mod int64_quot int64_rem int64_neg int64_abs int64_lt int64_le int64_gt int64_ge int64_order int64_to_string int64_to_int int64_from_int` — as the `int_` ones, at 64 bits; a number is an immediate where it fits 63 bits and a small object where it does not; `int64_to_int` raises `Overflow` for one an int does not hold |
| `Word64.word` (64 bits on every VM, wrapping) | `word64_add word64_sub word64_mul word64_div word64_mod word64_neg word64_lt word64_le word64_gt word64_ge word64_order word64_andb word64_orb word64_xorb word64_notb word64_lsl word64_lsr word64_asr word64_to_int word64_to_int_x word64_from_int word64_to_word word64_from_word word64_from_word_x word64_to_string word64_to_int64 word64_from_int64` — as the `word_` ones, at 64 bits; a shift's count is a word, and `word64_asr` fills with the sign bit; `word64_to_int` and `word64_to_int_x` raise `Overflow` for a number an int does not hold; `word64_from_word` extends a word with zeros and `word64_from_word_x` with its top bit, `word64_to_word` keeps the low 63 bits; `word64_to_int64` and `word64_from_int64` are the same 64 bits at the other type |
| Real (IEEE double) | `real_add real_sub real_mul real_div real_neg real_abs real_lt real_le real_gt real_ge real_eq real_floor real_ceil real_round real_trunc real_to_string real_from_string real_sqrt real_exp real_ln real_sin real_cos real_tan real_atan real_atan2 real_pow real_is_nan` — conversions to int raise `Overflow`/`Domain`; `real_round` is the nearest int, a tie to the even one, in every rounding mode (as `real_round_r`, whose rounding it shares); `real_to_string` prints SML syntax (`~`, `E`) with 12 significant digits |
| Char | `char_ord char_lt char_le char_gt char_ge char_order` |
| String (8-bit) | `string_size string_sub string_concat string_extract string_lt string_le string_gt string_ge string_compare string_order string_from_char string_implode string_explode string_concat_list string_eq` — `string_sub`/`string_extract` raise `Subscript`; `string_compare` returns −1/0/1; `string_eq` is what the compiler makes of `poly_eq` where it knows the type is `string` (performance M5): the lengths, then the bytes |
| Ref / array / vector | `ref_new ref_get ref_set array_new array_length array_sub array_update array_from_list vector_from_list vector_length vector_sub array_to_vector` — `array_new`, `array_from_list` and `vector_from_list` raise `Size` for a length that is negative or above `Array.maxLen` (`Vector.maxLen`, the same: the primitive `rt_max_length`); indexing raises `Subscript`; `array_to_vector` copies an array into a new vector, which `Array.vector` makes so instead of through a list (performance M8; `Vector.tabulate` made its vector so too, until `array_freeze`) |
| Vectors copied in C (`Vector.concat`, `VectorSlice.vector`, `WideString.^`), and UTF-8 decoded into one | `vector_concat vector_concat_list vector_extract utf8_decode` — `vector_concat` gives the elements of two vectors one after the other and `vector_concat_list` those of the vectors of a list, both raising `Size` above `Vector.maxLen` elements; `vector_extract (v, i, n)` gives the `n` elements from index `i`, and raises `Subscript` when `i` or `n` is negative or `i + n` is past the end. `utf8_decode (s, i, n)` gives the code points of the UTF-8 of `s` from byte `i`, at most `n` (and at most `Vector.maxLen`), with the byte after the last and a status: 0 when it stopped at `n` or at the end, 1 when a sequence that is not UTF-8 begins there (the well-formed sequences are those of the Unicode Standard's Table 3-7), 2 when the bytes left begin a sequence that the end cuts short (`WideTextIO`'s reader) |
| Arrays of bytes (`Word8Array`, `CharArray`; a byte an element, C's layout behind the header) | `bytes_new bytes_length bytes_sub bytes_update bytes_blit bytes_blit_string bytes_extract` — `bytes_new` raises `Size` for a length that is negative or above a string's largest; indexing and a run that leaves the array raise `Subscript`; a blit is right where source and destination overlap; `bytes_extract` gives a run as a new string |
| Packed integer storage | `intinf_unpack intinf_pack` convert between little-endian magnitude bytes and arrays of 15- or 30-bit digits; arithmetic remains in SML. Unpack returns enough digits for all input bytes, including high zeros. Pack takes an array, its used length, and the width, and strips high zeros. Both raise `Size` for a result beyond the array/string limit. Invalid widths, counts, or digit values are bytecode errors. |
| IntInf runtime policy | `intinf_gmp_available intinf_max_bits intinf_check_bits` read the current VM capability and finite magnitude budget, including after restoration. |
| IntInf GMP arithmetic | `intinf_binary intinf_divmod intinf_shift intinf_power` use transient GMP objects and signed canonical little-endian magnitude strings. Primitive identities and bytecode fingerprints are identical in GMP-enabled and GMP-free builds; SML owns normalization and public exception rules. Magnitudes remain byte-ordered Rune strings across platform and backend image round trips. |
| IntInf decimal conversion | `intinf_decimal : string -> string` converts a canonical unsigned little-endian magnitude to decimal digits with GMP; the empty magnitude returns `"0"`. SML adds any `~` sign. Magnitude and tracked GMP allocation limits apply. The argument stays rooted through the Rune result allocation, all native buffers are freed before returning, and a VM without the selected GMP backend rejects a direct call. SML selects its independent formatter when GMP is unavailable. Adding this primitive changes the fingerprint in every backend build; bytecode and saved images must be rebuilt together. |
| `IntInf.int` (haskell98 M31: an immediate where the number fits 63 bits, else a `K_TUPLE` of a bool, whether it is negative, and a canonical little-endian magnitude string larger than any immediate's) | `intinf_add intinf_sub intinf_mul intinf_div intinf_mod intinf_quot intinf_rem intinf_neg intinf_lt intinf_le intinf_gt intinf_ge intinf_order intinf_from_int intinf_to_int intinf_is_small intinf_parts intinf_make` — `intinf_div/intinf_mod` floor, `intinf_quot/intinf_rem` truncate, all four raise `Div` on zero; `intinf_to_int` raises `Overflow` for a number an int does not hold; `intinf_parts` gives a number's sign and magnitude (a large one's own pair), and `intinf_make` the number of a sign and a canonical magnitude, an immediate where it fits. Two immediates are worked on in line by `runtime/register/fastprim.h` and the JIT as an `int`'s are; the rest is `runtime/intinf.c`'s, which multiplies and divides a large operand with GMP where the register VM selects it, and otherwise works in 32-bit digits in C memory freed before the primitive returns. The magnitude budget applies to every result; a malformed value is a bytecode error. A register of the type is of no representation (`0`) |
| Arrays of reals (`RealArray`, `RealVector`; the doubles themselves side by side) | `reals_new reals_length reals_sub reals_update reals_blit` — `reals_new` raises `Size` for a length that is negative or above `RealArray.maxLen`; indexing and a run that leaves the array raise `Subscript` |
| Suspensions of a lazy front end ([ir.md](ir.md), *Suspensions*) | `thunk_make` makes a suspension of a fresh closure, the closure itself retagged in place (a copy of one that captures nothing, which may be shared), and is done in the register loop and by the JIT in line; `thunk_force`, `thunk_blackhole` and `thunk_self_update` are what each target makes `FORCE` with `ENTER`, `BLACKHOLE` and `UPDATE` of, and as primitives stop the program; `any_check` gives its argument, and stops the program where it is a suspension or an indirection (`rune --check-casts`); `thunk_selector` marks a selector's suspension that a pattern binding made, or one whose code takes a field of a value of a data type of one constructor, a CAF's of another CAF among them (s, its tuple t, the field i: a state of `THUNK`'s, above), where s is unevaluated and its first capture is t, and does nothing otherwise, which the register loop and the JIT do in line; appended last, it moved both fingerprints (stack `0x0018209c` to `0x0045a9e1`, register `0x00c6cb0f` to `0x00ae541f`) |
| The limits a program catches ([runtime.md](runtime.md), *Limits a program catches*) | `rt_limit_stack` arms the stack's limit with the exception it is given, and `rt_limit_heap` a soft heap limit of the program's own, in bytes live after a full collection, with one: each raised once, at the next call's poll, and the heap's false where its limit is not positive or not below `--heap-limit`. Appended last, with the polls of the loops' jumps back, which raise no limit (`POLL_BACK`), and the tail calls' growth, which raises one (`LIMIT_AT_CALL`), they moved both fingerprints (stack `0x0045a9e1` to `0x00b2fa83`, register `0x00ae541f` to `0x00fe4475`) |
| The longest objects ([runtime.md](runtime.md), *What a program may have*) | `rt_max_length n` gives the longest length the heap makes of an object whose elements take `n` bytes each (1: a string or a byte array; 8: an array, a vector, an array of reals): 70,368,744,177,656 bytes and 8,796,093,022,207 elements on a 64-bit VM, 2,147,418,104 bytes and 268,427,263 elements on a 32-bit one; the Basis's `maxLen` and `maxSize` are what it gives, read when the library is loaded, and the primitives check the same bounds, so that the two agree (the lifting-limits roadmap's D5 B); appended last, after M7's two, it moved both fingerprints (stack `0x00b2fa83` to `0x00b83124`, register `0x00fe4475` to `0x002a62f3`) |
| Raw addresses (rhc's Core alone: the haskell2010 roadmap's D29; [ffi/addresses.md](ffi/addresses.md)) | `address_peek_int address_peek_word64 address_peek_real address_poke_int address_poke_word64 address_poke_real address_peek_bytes address_poke_bytes address_of address_adopt address_call` — an address is a `Word64.word`; a peek or poke takes `foreign`'s type code (1 to 6 the integers of 8 to 32 bits as an `int`, 7, 8 and 11 the 64-bit integers and a pointer as a `Word64.word`, 9 and 10 `float` and `double` as a `real`) and copies with `memcpy` in the target's byte order; `address_peek_bytes` and `address_poke_bytes` copy a string's bytes. An address in the null page (below 4096), past the target's pointers, or whose bytes wrap, a code a primitive does not take, and a negative length are fatal errors; nothing else of an address is checked. `address_of` gives a live pointer identity's address (another identity is a fatal error), `address_adopt` a pointer identity of an address, which `foreign`'s operation 8 prepares a call on, and `address_call` is operation 9 with a pointer argument's word and a pointer result's the address itself, no lease taken and no identity made. The first of them to run marks the VM, and save, restore and fork refuse with `EBUSY` from then on. The elaborator refuses each to every SML unit, `--allow-prim` or not (`Prims.address`), but one a build file annotates `allowAddress` (rhc's door, [build.md](build.md)), so Mid text names them, and that door. Appended last, together, they moved both fingerprints once (stack `0x006f5f61` to `0x0084541f`, register `0x00bbddae` to `0x00eea0d0`) |
| A character written (`TextIO.output1`, `BinIO.output1`; the ir-and-optimization roadmap's M10) | `file_write_char (h, c)` is `file_write` of one character, with no string made: into the same buffer, `false` where the handle is invalid or the write fails (`file_error` and `file_errno` saying why), and stdout flushed first where `h` is 2. Appended last, it moved both fingerprints (stack `0x00c71456` to `0x00caa17d`, register `0x0068a47d` to `0x0047b3ca`) |
| Words packed in bytes (`PackWord<N>Big` and `PackWord<N>Little`, and `PackReal` through them; ir-and-optimization M10) | `bytes_sub_word string_sub_word bytes_update_word` — `bytes_sub_word (a, i, form)` is element `i` of an array of bytes as a `Word64.word`, and `string_sub_word` the same of a string (a `Word8Vector`'s bytes): a form is the element's width `w` in bytes, 1 to 8, plus 16 where its most significant byte comes first, and the element is the bytes `w * i` to `w * i + w - 1`; `bytes_update_word (a, i, form, word)` stores the low `w` bytes of the word there; the three raise `Subscript` where `i` is negative or the array is shorter than `w * (i + 1)`, and another form is a bytecode error. Appended last, together, they moved both fingerprints once (stack `0x00caa17d` to `0x00e15a16`, register `0x0047b3ca` to `0x0078232c`) |
| Vectors made in place (`Vector.tabulate`; ir-and-optimization M10) | `array_freeze` makes an array the vector of its elements where it lies, with no copy: the kind in its header rewritten, the two laid out alike. It is what `Vector.tabulate` makes of the array it has filled, which nothing else holds; the array is never used as an array again. Appended last, it moved both fingerprints (stack `0x00e15a16` to `0x00ecd2c0`, register `0x0078232c` to `0x00940a6b`) |
| Strings joined at once (a chain of `^`; ir-and-optimization M6) | `string_concat3 string_concat4` are `string_concat` of three strings and of four, which Simplify makes of a chain of `^` ([ir.md](ir.md), `concat`): one string, where the chain made one for each `^`; `Size` as it raises it, for the whole. Appended last, they moved both fingerprints (stack `0x00ecd2c0` to `0x00de2469`, register `0x00940a6b` to `0x0030014c`) |
| Cells that fibers share (`Atomic`; the concurrent-runtime roadmap's D46 to D49, M8) | `atomic_get atomic_set atomic_exchange atomic_ticket ticket_value atomic_swap atomic_add` on a ref and `atomic_array_get atomic_array_set atomic_array_exchange atomic_array_ticket atomic_array_swap` on an array's elements, which raise `Subscript` as `array_sub` does. `ref_new`, `array_new` and `array_length` make and measure them: a cell is a ref and an array an array, with no kind of their own. Each reads or writes the word in one step, all of them in one order (`runtime/value.h`, *A field that fibers share*), and stores through the barrier. A ticket is the word a cell held: `atomic_ticket` reads as `atomic_get` does, `ticket_value` is the value again, and `atomic_swap (c, ticket, v)` stores `v` and is `true` where the cell holds the very word of the ticket, else `false`, never `false` where it does. `atomic_add` raises `Overflow` and stores nothing where the sum is no `int`. What the compiler may do around them is in [ir.md](ir.md), *What fibers share*. Appended last, they moved both fingerprints (stack `0x00de2469` to `0x003d190d`, register `0x0030014c` to `0x00a48a35`) |
| What a stream keeps until a run ends (`TextIO`, `BinIO`; concurrent-runtime M14) | `file_buffer (h, bytes, n)` says that the stream on an open file keeps what it has not written in the byte array, its first `!n` bytes: `file_flush`, `file_close` and `file_seek` write them and set `n` to 0, or to how many are left, at the array's start, where the system would not take them, and so does the end of a run, a fork by image and `rt_save` ([runtime.md](runtime.md), *The files*); `rt_uncaught f` that an uncaught exception, its message and trace written, has the VM run `f ()`, once, before the run ends (`RuneExit`: the streams over a program's own writers flushed). Appended last, they moved both fingerprints (stack `0x00de2469` to `0x0052cadd`, register `0x0030014c` to `0x00a19fc1`) |
| Fibers ([runtime.md](runtime.md), *Fibers*; the concurrent-runtime roadmap's D6 to D13, M7) | A fiber's name is a `unit ref` to the program's types, equal to itself alone, its object a suspension's kind in a state of its own. `fiber_spawn (f, e)` makes a fiber that runs `f ()`, ready to run, and gives its name, or raises `e` where the VM has one fiber (the stack VM, 32 bits); `fiber_self ()` is the running one's; `fiber_yield e` goes behind the fibers that are ready, and raises `e` inside a foreign callback; `fiber_local ()` and `fiber_local_set v` are the running fiber's one value of its own, `unit` at first; `fiber_workers ()` is how many workers run fibers; `fiber_stat k` counts them, for tests. The type of the local value is the program's to keep. `fiber_end v` is the last instruction of `<fiber start>`, the function each fiber begins in, which the VM adds to a program that says `fiber_spawn`: a fatal error anywhere else. Appended last, they moved both fingerprints (stack `0x003d190d` to `0x00ef78f8`, register `0x00a48a35` to `0x00b9bfee`) |
| A fiber's waits (`Fiber`; the concurrent-runtime roadmap's D50, M8) | A wait is a `'a ref` to the program's types, equal to itself alone, its object of the fiber's own kind and state; the type is that of the value it is for, which is what makes the two that follow safe. `fiber_wait ()` makes one, the running fiber's present wait from there on, the one before being over; `fiber_wait_park (w, (e, e'))` is the value a `fiber_wait_unpark` gave to `w`, or gives later, the others running until then, a deadlock where none can, and raises `e` where `w` is not the running fiber's present wait and `e'` where it would switch inside a foreign callback; `fiber_wait_unpark (w, v)` gives `v` to `w`, which is over then, and is `false`, nothing done, where it was. They do for one fiber, on a VM that runs no more, what they do for many. Appended last, they moved both fingerprints (stack `0x00ef78f8` to `0x0024cf3e`, register `0x00b9bfee` to `0x00b630b4`). `fiber_park` and `fiber_unpark`, which gave a value to a fiber by its name, went then, since no type can say what such a value is: both fingerprints moved again (stack `0x0024cf3e` to `0x00189c7e`, register `0x00b630b4` to `0x00af3f85`) |
| Waiting for what is outside (the concurrent-runtime roadmap's M11) | `fiber_wait_until (w, t, (e, e'))` is `true` where `w`, the running fiber's present wait, was given a value or is before the clock of `rt_clock_ns` says `t` microseconds: it is taken by the `fiber_wait_park` that follows; `false` where the time came first, and `w` is over. It raises as `fiber_wait_park` does, and where the program has one fiber alone it sleeps. `rt_io_backend ()` names the backend that serves the operations fibers wait for, `""` where none is to be had. `foreign_blocking (call, arguments)` is `foreign`'s operation 9 made by a helper's thread while the fiber waits (*Generic foreign bridge*, below). Appended last, and with the effect of every primitive that may wait, they moved both fingerprints (stack `0x00189c7e` to `0x00321294`, register `0x00af3f85` to `0x006b849f`) |
| An interrupt for a fiber (the concurrent-runtime roadmap's D11, M9) | `fiber_interrupt (f, e)` makes an interrupt wait for the fiber `f`: it is raised, once, where `f` waits -- in `fiber_wait_park`, `fiber_wait_until`, `fiber_yield`, a primitive that waits for what is outside, or for a suspension that another fiber evaluates -- or as `f` next comes to such a wait, and in the fiber that called `rt_interrupt_catch` last at its next poll too; while the mask of `f` holds it (`rt_interrupt_mask`, a fiber's own) it waits. What is raised is the program's exception for interrupts, `e` where `rt_interrupt_catch` has given none. Nothing for a fiber that has ended. Appended last, it moved both fingerprints (stack `0x000900fd` to `0x00e47ae6`, register `0x003c9796` to `0x008db95c`) |
| What a child of `fork` ends by (the concurrent-runtime roadmap's D12 and D52, M9) | `posix_fork f` makes a child that has the calling fiber alone, and calls `f` in it as that fiber's function returns, where it was spawned: its end is the program's there, and what the program does at its end is the library's to know (`lib/basis/runeexit.sml`). `posix_pause` waits, where fibers were spawned, for an interrupt of the calling one, and is called by `PRIMPUSH` for it. The type and the effects moved both fingerprints (stack `0x00e47ae6` to `0x00cf9f93`, register `0x008db95c` to `0x0078de09`) |
| Files that wait as their fiber alone, and the library's locks (the concurrent-runtime roadmap's D51, M14; [runtime.md](runtime.md), *The files* and *The library's locks*) | `file_wait h` waits until what was written to the file has gone, the other fibers running meanwhile: `true`, or `false` where that failed; the library calls it where `file_write`, `file_write_char`, `file_flush` or `file_close` is `false` and `file_errno ()` is 0. `lock_try r`, `lock_take (r, (e, e'))` and `lock_give r` are a lock whose word is the `int ref` `r`, made with 0 and read and written by nothing else. `file_ready (h, k)` says whether a file can be read (`k` 1) or written to (2) without a wait, and for 0 what of that the system can tell; `file_try_read` and `file_try_write` are the read and the write where they need not wait, and so are `posix_try_read` and `posix_try_write` of a descriptor, whatever its mode. `file_buffer` has a fourth argument, how much of its array a stream may fill without looking further, which the VM makes `~1` when a program spawns its first fiber. Appended last, with the effect of the primitives of files, polls, processes, names and datagrams that may wait now, they moved both fingerprints (stack `0x00cf9f93` to `0x007e473b`, register `0x0078de09` to `0x005fee5b`). `files_end b`, appended behind them, is what a program that ends in order calls (`RuneExit.run`; [runtime.md](runtime.md), *The files*): first with `false`, by which the user's interrupt is the calling fiber's from there on, and last with `true`, which waits until what every file has been given by then has gone, and which that interrupt or the program's alarm ends by a raise (stack `0x00e0befc`, register `0x005f96cc`) |
| Receives that make their own string (the concurrent-runtime roadmap's M14; [runtime.md](runtime.md), *What fibers wait for outside*) | `net_recv_vec (s, n, flags)` and `net_recvfrom_vec (s, n, flags)` are `Socket`'s receives of a vector: at most `n` bytes as a string, and with it the source's address, both made once the bytes are there, so that a fiber that waits holds its operation and no buffer. They leave the error in `file_errno`, 0 at the end of a stream. Appended behind `files_end`, they moved both fingerprints (stack `0x0015fb77` to `0x00b7a58f`, register `0x0086858e` to `0x0085a309`) |
| A fiber of one thread (the concurrent-runtime roadmap's D15, M15; [runtime.md](runtime.md), *A fiber of one thread*) | `fiber_bind k` has the calling fiber run on the process's first thread alone (1), on one that no other fiber runs on (2) or on any again (0), and gives what it was bound to; `~1`, `~2` and `~3` say why nothing has changed. Appended behind the receives, it moved both fingerprints (stack `0x00b7a58f` to `0x00dbff48`, register `0x0085a309` to `0x00edb6f3`) |
| I/O and system | `print print_err flush_out input_line input_all exit command_args command_name` — `input_line` returns `string option`; `exit` terminates the process |
| Files | `file_open file_close file_write file_flush file_read_line file_read_all file_error` — handles are ints: 0 stdin, 1 stdout, 2 stderr, others from `file_open (path, mode)` (mode 0 read, 1 write/truncate, 2 append, 3 read and write -- the file made where it is not there and kept where it is; returns `int option`). `file_write` returns `false` when the handle is invalid or the write fails, and flushes stdout before writing to handle 2; it is `false` too, with `file_errno ()` 0, where the bytes are taken and the program's other fibers may run until the system has them: `file_wait h` waits for that, and is the write's answer (`file_flush` and `file_close` likewise; [runtime.md](runtime.md), *The files*); `file_flush` and `file_close` return `false` when the system's flush or close fails (the last of a buffer not written, as on a full device), `true` otherwise, a closed handle or none included; `file_read_line`/`file_read_all` behave like `input_line`/`input_all` (`NONE`/`""` for an invalid handle); `file_read_vec (h, n)` reads at most `n` bytes (`""` at end of file, and where the read fails, which `file_errno ()` tells apart: 0, and the error's number; `Size` for a negative `n`); `file_avail` is what a seekable file has left, `~1` for anything else; `file_error` and `file_errno` are the text and the number of the last failure, of these four and of `file_open`; `file_tell` is the position, in bytes from the start, and `file_seek` a move to one, what waits to be written written first (`~1` for a file without positions, a pipe or a terminal); `file_descriptor` is the descriptor of the system under a handle, which is what an `OS.IO.iodesc` holds and what `os_poll`, `os_desc_kind`, `posix_isatty` and `posix_ttyname` take |

## Tools

* `runevm-stack --disasm file.rbc` prints constants, globals and code;
* `runevm-stack --trace file.rbc` traces every instruction to stderr;
* `runevm-stack --stats file.rbc` prints heap statistics at exit (collections,
  bytes allocated, the heap's size, live, copied, the largest live size, the
  collector's time);
* `runevm-stack --count file.rbc` prints the instructions executed and the bytes and
  objects allocated at exit (also after the `exit` primitive and an uncaught
  exception). The numbers depend on the program and its input only, not on
  the machine or the heap size, so they serve as performance budgets. With
  `--restore` they go on from those the image was saved with;
* `runevm-stack --gc-stress N file.rbc` collects before every Nth allocation. With
  N = 1 every allocation moves every live object, which exposes a primitive
  that keeps a heap pointer in a C variable across an allocation
  (`make test-stress`); with `--gc low-pause --gc-stress-cycles` too, each
  such collection is a minor one that begins a cycle of incremental
  marking where none marks, and every slice marks a few hundred bytes, so
  that the program's stores run while a cycle marks; with `--gc-stress-full`
  too, each such collection is a full one;
* `runevm-stack --caf-tables M file.rbc` says what a full collection does with
  the globals: `auto`, the default, takes a global only where code that may
  still run reads it in a program with suspensions (`UPDATE` or
  `BLACKHOLE`), and as a root in any other; `off` takes every global as a
  root; `on` takes them by the tables in any program, a test of them
  ([runtime.md](runtime.md), *The roots*);
* `runevm-stack --gc-verify file.rbc` checks the heap before and after every
  collection and stops with status 2 where it is not sound ([runtime.md](runtime.md),
  *Watching it*; `make test-heap`);
* `runevm-stack --checked file.rbc` makes `DECON` test the tag it is given and
  stop the program where the value has another. A match that names every
  constructor of a datatype leaves the last untested (decision D14 of
  plans/middle-end.md), so a wrong tag would otherwise go unseen; the test
  suites run so (`bin/rune-suite`, `make check-levels`);
* `runevm --check-bytecode file.rbc` holds what the check of the file's code
  finds of it (each function's deepest stack among it) to what is read of a
  program that is trusted, and stops with status 2 where they differ; a native
  executable, whose own bytecode is trusted, has it checked as a file's is
  (`RUNEVM_OPTIONS=--check-bytecode`; [native.md](native.md), *Executables*);
* `runevm-stack --heap-size N file.rbc` sets the heap's first size in bytes;
* `runevm-stack --stack-size N file.rbc` sets the most bytes the stack (its
  values, frames and handlers together) may grow to, 1 GiB by default: a
  recursion without end ends with `stack overflow` and status 2, not with
  the machine's memory gone (`tests/lang/rt.stack_limit`);
* `runevm-stack --heap-fill P file.rbc` grows the heap after a collection until at
  most P percent of it is in use (1 to 100, 50 by default);
* `runevm-stack --nursery N file.rbc` makes the nursery, where objects are
  made and which a minor collection empties, N bytes at first and at least
  (at least 4096; by default 4 MiB, 1 MiB under `--gc low-pause` with one worker), and
  `--nursery-max N` at most (8 MiB; 0 keeps it at N): after a full collection it is half the heap's room; `--nursery 0` makes none, and every collection a full one
  ([runtime.md](runtime.md), *The heap*);
* `runevm-stack --gc G file.rbc` chooses the collector: `throughput`, the
  default, for the least memory and time, or `low-pause`, for short
  pauses ([runtime.md](runtime.md), *The garbage collector*);
* `runevm-stack --old-space S file.rbc` chooses the old space behind the
  nursery: `copy`, which a full collection copies, `mark`, whose objects
  stay where they are, `immix` or `segfit`, the old spaces of `--gc
  throughput` and `--gc low-pause`, or `compact`, which every full
  collection slides down ([runtime.md](runtime.md), *The garbage
  collector*); `--gc-compact` compacts the old space at every full
  collection, to test it;
* `runevm-stack --gc-log FILE file.rbc` writes a line about every collection
  into FILE: what the program had allocated when it came, what it looked at
  and copied, and how long it took ([runtime.md](runtime.md), *The
  collector's log*);
* `runevm --events FILE file.rbc` writes into FILE, as the program ends, what
  each worker did and when: which fiber it ran, what that waited for, the
  collections, and with several workers their stops ([runtime.md](runtime.md),
  *What is counted, and the events*);
* `runevm-stack --nursery-piece N file.rbc` draws the nursery in pieces of N
  bytes (at least 4096), which one worker otherwise has whole and several draw
  so in any case ([runtime.md](runtime.md), *Watching it*);
* `runevm-stack --emulate-fork file.rbc` makes `posix_fork` what it is on Windows,
  which has no fork: a second `runevm-stack` is started as `runevm-stack --resume` and
  handed the whole state of this one (`runtime/image.c`), its options too but
  `--processors` and those that name a file, and it carries on with
  `fork` returning 0. `tests/lang/rt.fork_image` runs so, under ASan and
  `make test-stress` too;
* `Runtime.restore` does the same from inside a program that is already
  running, so that it becomes another world; an image is therefore checked as
  a `.rbc` is -- its opcodes, its operands, its jump targets, and the places
  the world it holds is stopped at -- before anything of it runs;
* `runevm-stack --restore FILE` carries on the world that `Runtime.save` wrote to
  FILE, which comes back from that call as `Restored` where the world that
  wrote it had `Saved`. It is the same format a fork is handed, which nothing
  in it ties to a machine: an image written by `bin/runevm-stack` is restored by
  `bin/runevm-stack32.exe`. What the system layer holds -- a socket, a directory
  stream, a pipe -- goes to a fork's child and not into a file, so a restored
  world does not have them; the files the program opened come back by name,
  put where they were left (`tests/lang/rt.save_restore`). Its arguments
  (`CommandLine.arguments`) are those it was saved with, unless the command
  line gives others after `FILE` -- or `--`, after which even none are
  others: `runevm --restore FILE -- A B` restores a world whose arguments
  are `A` and `B`, which is how `bin/rune-repl` starts the REPL from its
  boot image ([repl.md](repl.md)); `--` ends `runevm`'s options anywhere.
  The options of the run are those of this command line, as for a `.rbc`,
  and none is the image's; but the heap is no smaller than the image's, and
  of each limit (`--heap-limit`, `--stack-size`, `--equality-work`,
  `--intinf-max-bits`, `--intinf-gmp-memory`) the lower one holds.
  `Runtime.restore` keeps the options of the process, and its limits
  likewise; it runs the image without the native code that `--native` read;
* `runevm --name NAME file.rbc` runs the program as `NAME`, which
  `CommandLine.name` gives rather than the file's: a script that runs a
  `.rbc` as a command of its own gives its own path, as `exec -a` would to
  an executable. With `--restore` it takes the
  place of the name the world was saved with (`tests/lang/rt.args_name`);
* `runevm --processors=N file.rbc` makes `Runtime.processors` say N, from 1 to
  1048576; `--processors=cores` counts the cores the program may use and
  `--processors=threads`, the default, their hardware threads
  ([runtime.md](runtime.md), *The machine*). The environment variable
  `RUNEVM_PROCESSORS` gives the same where the option is not given. The option is
  this process's own: the child of an emulated fork has the variable alone;
* `runevm --workers=N file.rbc` runs the program's fibers on N threads, 1 to
  256 or `processors` for as many as `Runtime.processors` says, and
  `--bind=KIND` holds each to one group of the machine's hardware threads. Of
  those workers `--gc-workers=N` lets N at most do a collection together,
  all of them where it is not given, and `--gc-share=N` has the others come to
  one that copies or marks N bytes or more, 131,072 where it is not given, and
  those that sleep for want of work to one of eight times as many; 0 has
  them come to each, and is for tests. One of the workers that sleep watches while
  another works: after `--watch=N` microseconds (50; 0: none watches) and then
  after twice as long each time, `--watch-most=N` at most (400), it looks for a
  fiber that waits beside one that runs; after `--watch-looks=N` looks (10) at
  which nothing had been done it watches no more. All but `--workers` are
  refused with one worker ([runtime.md](runtime.md), *Workers* and *The
  scheduler's queues*);
* `runevm --slice=N file.rbc` gives a program's fibers turns of N instructions,
  N being 2 or more, or with 0 none that they do not end themselves, so that
  the same program makes the same switches in every run. Without it a clock
  ends them, every 10,000 microseconds or as many as `--quantum=N` says, 0 being
  as `--slice=0` ([runtime.md](runtime.md), *Turns*);
* `runevm --io=BACKEND file.rbc` says what serves the operations that fibers
  wait for: `uring` or `epoll` on Linux, `port` on Windows. Where the system does
  not give the one that is named the run ends with status 2; without the option it is
  the first that it gives, in that order ([runtime.md](runtime.md), *What
  fibers wait for outside*);
* `runevm --help` lists every option, those of the JIT too, which
  [the register VM's page](../runtime/register/README.md) describes;
* `rune --dump-code file.sml` prints the generated code with symbolic labels
  before serialization; `--dump-lambda` prints the intermediate representation.

### Resource limits and images

`--heap-limit N` caps the heap's size, in bytes (at least 4096).
The initial size is reduced to the cap if needed. The collector reclaims dead
objects before reporting `heap limit exceeded`; the fill target can be exceeded
at the cap when the live objects and requested allocation still fit. The
heap and the chunks a collection keeps for the next can both consume memory,
and stacks, code, host allocation overhead and the comparison worklist are
outside this cap. Native programs take the same option
from `RUNEVM_OPTIONS`.

A structural comparison (`poly_eq`, `values_equal` in `runtime/runtime.c`)
walks the two values in step, its worklist growing as they nest in their
first fields; unary chains and list tails are traversed without an entry. It
has no budget: what it follows is immutable and so acyclic, so it ends. Past
its first 2^20 steps it remembers the pairs of objects whose fields it
compares, by union-find (Adams and Dybvig, ICFP 2008), and does not walk a
pair of one class again, on a fixed schedule (20 merges remembered, then 4,000
steps that remember nothing), so that a value whose parts are shared costs about
what its objects cost; the answer is the one a walk of every pair would give.
It reads the user's interrupt every 2^16 steps, and where the program asked
for it (*Interrupts* of [runtime.md](runtime.md)) the primitive raises it.
`--equality-work N` caps a comparison at N steps, and one that passes the cap
fails with status 2 (`equality work limit exceeded`); a worklist or table that
cannot grow fails so too. The worklist and the table live outside
`--heap-limit`. Native programs accept the same option, and the JIT
synchronizes the VM before calling the comparison helper so its error trace
is current. From `-O1` `=` of a datatype is mostly compiled code, which
gives a comparison to this walk after at most 2^20 steps of its own
([ir.md](ir.md), `equality`).

Image version 7 records both limits. Emulated fork inherits them; restore uses
the stricter of saved and explicitly requested process limits. A restore that
cannot fit the saved live heap is refused before allocating that heap. A saved
heap larger than the limit can be reduced when its live data fits.
`Runtime.restore` keeps these restrictions when replacing the running world.
Version 6 images must be recreated with this VM; the `.rbc` format is unchanged.

Image version 8 (the word prototype of `docs/plans/heap-layout.md`, M4) writes
each constant of the program with what the bytecode said it is (an int, a
word, a real, a string, a char) and its 64 bits as the bytecode has them,
beside the value as the VM lays it out: a value that is one word does not
say which it is, and `--disasm` needs to know.

Image format 17 writes 0 for an equality budget where the run gave none,
and a restore reads 0 as none: the restore keeps the smaller of the image's
cap and its own, and none only where both are none. Format 16 wrote 1000000
for none, which cannot be told from that cap given, so a VM of format 17
refuses an image of 16 with a message that says which format it is
(`an image of format 16, which this runevm (format 17) does not read`): it is
saved again by the program that made it. Format 17 keeps `--stack-size` too,
which format 16 did not: 0 for the default, and a restore, or
`Runtime.restore`, keeps the smaller of the image's and the one given to it.

Image format 18 writes with each file the buffer that its stream keeps in the
heap and the count of what waits in it (`file_buffer`), and after the files the
function of `rt_uncaught`, `unit` where there is none: the files of format 17
were C streams, whose buffers no image had.

Image format 19 writes after those the fiber whose stack the image has
(`put_fiber`, `runtime/image.c`): a word of what is so of it -- it has a
name, it is the one that catches the user's interrupt, its wait was given its
value, an interrupt waits for it -- then its object, its local values, its
wait, what that was given, and the function it ends by, each `unit` where
there is none, and after them the numbers of the fibers that were made and of
this one, by which a lock names who has it. An object keeps the fields that the collector does not follow
as the format keeps any (`unscanned_field`), and a suspension that is under
evaluation is by that fiber or by nobody. A restore refuses an image whose
fiber, wait or suspension is not of the shape that the VM relies on.

An image is read as a file from elsewhere is (*What is checked*): a count or a
length that its bytes cannot bear out is refused before memory is taken for
it, its code passes the check of a program's, and beside that

* every object is of a kind that there is and has a length that its kind
  may have (a ref one field, a closure its function at the least), and every
  pointer goes to the beginning of an object, which is looked up in a map of
  a bit for each 8 bytes of the heap, kept while the image is read;
* a closure is of a function of the program, with no more parameters than
  that has locals, and a partial application wants as many arguments as its
  closure still lacks; a suspension that is to be evaluated is of a function
  too; an exception has a constructor, and that a name;
* every frame is of a function, with its locals there, and goes on where a
  call of its code returns to, or the primitive that wrote the image, with
  the stack as deep and as many handlers installed as the code has there,
  each handler going to where that code installed it;
* a constant is of the kind that is written with it, and a file of a mode
  that there is.

What the values are for the code that goes on with them is trusted as a
program's are (*What is trusted*).

`os_getenv` keeps its `string -> string option` type: `NONE` with `sys_errno`
cleared means that the variable is absent, while `NONE` with an error means
that the operating-system conversion or lookup failed. The Basis wrappers
raise `OS.SysErr` in the latter case. On Windows operating-system text uses
WTF-8 and wide APIs; binary registry payloads and file contents remain bytes.


## Generic foreign bridge

`foreign` is one effectful primitive, independent of the number of bound
functions. Its trusted Basis wrapper supplies an operation, opaque resource
identity, extent, metadata and bytes. It returns success, an opaque result
identity, bytes, error text, errno and the native error value. Native
addresses are held by a per-VM registry, never encoded as SML pointers.

Operations 0 through 10 query availability, open a library, resolve a symbol,
allocate storage, read, write, form a view, release, prepare a fixed call,
invoke it, and count resources. Operation 11 reports native pointer bytes,
byte order and stdcall support, including on disabled builds. Operation 12
executes a guarded native destructor with a fixed integral failure predicate;
its auxiliary identity is the owned pointer. Success retires that identity.
Operations 13/14 compare pointer addresses and query identity liveness.
Queries never expose an address or turn an old identity into a new resource.
Operation 18 prepares an outgoing variadic call with the same scalar metadata
as fixed preparation; its auxiliary word is the nonempty fixed argument count.
The runtime rejects unpromoted tail types and nondefault calling conventions
before preparing a distinct `ffi_prep_cif_var` interface.
Operation 19 observes a callback's atomic rejection count and first reason;
auxiliary 1 resets both together after returning their old snapshot. Its
result identity carries the reason code and eight output bytes carry the
count. Only the owning VM thread may inspect or reset a live callback.
Operation 20 opens the program's own namespace as a library identity
(`sys_library_program`); its identity, auxiliary word, metadata and bytes are
zero and empty. Reads, writes and views take a symbol as storage of no known
extent, and preparation (operations 8 and 18) takes a symbol, a native
pointer result or a callback as the function, a callback with its own
signature alone ([the runtime](ffi/runtime.md)).
Operation 21 reads a text through its terminator, the first code unit of
zeros: its auxiliary word is the offset, its metadata the most bytes to look
at and the unit's width, one byte or two. It reads one unit after another and
nothing past the terminator; result identity 0 says that there was none.
Metadata/result words use explicit
little-endian 64-bit encoding; native calling conventions and scalar
representations belong to libffi. Disabled builds preserve the primitive
and report ENOSYS. Existing GMP primitives are unchanged.

`foreign_blocking` invokes a prepared call that was declared to wait and to
enter no callback (`RuneForeign.blocking`), with the arguments and the answer
of operation 9. `foreign` itself is never one that switches fibers: a program
that calls C pays nothing for the other.

The trusted `foreign_callback` primitive roots an SML `string -> string`
wrapper and prepares a scalar libffi closure from ABI and failure-policy
metadata. Ordinary libraries use `RuneForeign.callback`; no bound function
adds a primitive. Callback execution stops at an explicit interpreter RET
delimiter and never reenters `vm_loop` or compiles JIT code. See
[foreign callbacks](ffi/callbacks.md).

rhc's Core alone holds native addresses, through the raw-address family
(*Primitives*, above; [raw addresses](ffi/addresses.md)): `address_of` and
`address_adopt` cross between the registry's identities and addresses, and
`address_call` takes and gives the same strings as operation 9, with
addresses where operation 9 has pointer identities.
