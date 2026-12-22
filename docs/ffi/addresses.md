# Raw addresses for rhc's Core: design and safety review (D29)

**Status: reviewed. The owner took the five proposals at the end of this
page as they stand on 2026-12-06 ("d29 questions as proposed, go"), and
the family was built on them, on the haskell2010 campaign's branch
`h10i-v`: the eleven primitives, their C, the image refusal, the null page,
the heap guard, the elaborator's refusal and the annotation `allowAddress`
(*What was built*, near the end). The interpreter's door itself, the file
of rhc's that takes the annotation, `src/rhc/address.sml`, was built by
rhc's M16a.** The owner
took D29's A on 2026-11-24 ([the haskell2010 roadmap](../plans/language/haskell2010.md),
D29 and M16): a Haskell 2010 `Ptr` is a raw address, reached through a
trusted address-level primitive family for rhc's Core alone. That changes the
rule of the [runeffi roadmap](../plans/runeffi.md), *Layout, memory and
errors*: "Native addresses are held outside the SML heap, rather than cast to
SML integers", which [the runtime](runtime.md) states as "SML contains
identities and liveness tombstones, never native addresses". This page is
the design the decision asks for and the safety review it leaves to the
owner: what the family is, which programs can reach it, what can go wrong,
and what checks remain. It was written by the haskell2010 campaign's agent V
on 2026-11-24, after M15's Rune changes (G02, G06, G07, G09); the family is
built only after the `int` primitives of D21 and D22 land, so that each
moves the instruction set's fingerprint once. Questions for the owner are at
the end. A claim marked [inferred] was reasoned, not run.

## What changes and what does not

- **SML keeps its identities.** `RuneForeign`, the Basis and every library
  under `lib/` see foreign resources as registry identities and nothing
  else; `foreign` and `foreign_callback` keep their contract.
- **rhc's Core is the one exception.** A `Ptr a`, a `FunPtr a` and the
  address of a C variable are, in an rhc program, a 64-bit word: Mid's
  `Word64.word`, an immediate below 2^63 and a `K_BOX` past it
  (`runtime/value.h`), so a tagged AArch64 pointer survives too. On a 32-bit
  target an address is zero-extended, and a word that does not fit
  `uintptr_t` is refused.
- **What it buys** (the roadmap's G13 to G17): `Eq` and `Ord` on addresses,
  `plusPtr` by any offset, `minusPtr`, `alignPtr`, `IntPtr` and `WordPtr`
  without loss, `Storable (Ptr a)` as bytes, no registry growth for pointers
  C returns (E10 measured 1,036 live identities at the end of `Gaps.hs`), and
  a callback's pointer arguments usable after it returns. All of it but the
  memory accesses is Haskell over `Word64` arithmetic, with no primitive.

## What the identities guard today

E10 showed that the identities protect nothing C made: a pointer C returns
has the extent `SIZE_MAX`, and a read 1 GB past `getenv`'s result is a
segmentation fault, status 139 (`FarPeek.hs`). They guard Rune's own
allocations, a released resource and the dependencies between resources.

They are no boundary against a program that means to pass them, and this
review adds a probe that shows it: an ordinary SML program, compiled with no
flag, over `RuneForeign` alone (`identity-bypass.sml`; see *Evidence*). A
signature that declares an integer where C returns a pointer gives the
program the address: `strchr` prepared to return `UInt64` gives a Rune
allocation's address. A signature that declares an integer where C takes a
pointer uses an address the program computed: `memset` and `memcpy`
prepared over `UInt64` write into that allocation and read the eight bytes
past its end, which `RuneForeign.read` refuses. So any SML program can
already read and write any address of the process, and the family gives rhc
no power an SML program or a `.rbc` lacks. What it changes is which honest
mistakes are caught, where raw addresses live, and who is allowed to hold
them; the review is about those.

## The family

Eleven primitives in one group of `src/isa/prims.sml`, appended after the
`int` primitives of D21 and D22. The type codes are `ForeignType`'s
(`runtime/foreign.h`): 1 to 8 the signed and unsigned integers of 8 to 64
bits, 9 `float`, 10 `double`, 11 a pointer. Every peek and poke copies with
`memcpy`, in the target's byte order, so neither alignment nor C's aliasing
rule binds.

| Primitive | Type | What it does |
|---|---|---|
| `address_peek_int` | `int * Word64.word -> int` | an integer of codes 1 to 6 at an address, sign- or zero-extended |
| `address_peek_word64` | `int * Word64.word -> Word64.word` | the 64 bits of code 7 or 8, or a pointer (code 11) zero-extended |
| `address_peek_real` | `int * Word64.word -> real` | a `float` widened (9) or a `double` (10) |
| `address_poke_int` | `int * Word64.word * int -> unit` | the low bits of an integer, codes 1 to 6 |
| `address_poke_word64` | `int * Word64.word * Word64.word -> unit` | codes 7, 8 and 11: a pointer is 4 bytes on a 32-bit target |
| `address_poke_real` | `int * Word64.word * real -> unit` | a `float` narrowed as C converts (9) or a `double` (10) |
| `address_peek_bytes` | `Word64.word * int -> string` | so many bytes, copied into a string |
| `address_poke_bytes` | `Word64.word * string -> unit` | a string's bytes, copied out |
| `address_of` | `Word64.word -> Word64.word` | the native address of a live registry identity of a pointer kind: an allocation, a view, a returned pointer, a symbol (G06), a callback's thunk, a handle; any other identity, a stale one or one being destroyed is a fatal error, since rhc's library holds only identities it made |
| `address_adopt` | `Word64.word -> Word64.word` | a pointer identity of an address, of no known extent: what `prepare` takes to call a function pointer (G07); one into a Rune allocation retains it, as a returned pointer does; 0, which every operation refuses, where the registry gives none (no memory, a build without foreign calls) |
| `address_call` | `Word64.word * string -> bool * Word64.word * string * string * int * Word32.word` | `foreign`'s operation 9, with a pointer argument's eight bytes an address and a pointer result's word the address, where operation 9 puts an identity, no identity made for either |

The integers are split by Mid's types so that a negative `CInt` is an
immediate `int`, never a boxed word. `address_call` keeps everything else
of operation 9: the call's activation, a callback's kept exception raised
after native return, the errno captured at once, the argument types and
ranges checked. Its C is `call_checked` with an address mode
(`runtime/foreign.c`, `foreign_call_addresses`): `argument` takes the word
as the pointer, no lease is taken, and the result reserves no identity.

Every primitive's effects are `anything` (`src/isa/isa.sml`), as
`foreign`'s are, so that no pass of Mid moves, merges, duplicates or drops
one; a weaker class for the peeks is a later optimisation, measured as E10
measured `Opt.hs`. The family stays off cheap eagerness's whitelist
(`lib/language/haskell/coresimplify_cheap.sml`), so a peek under
`p /= nullPtr` is never speculated.

**What rhc builds on it (M16).** `Ptr` a newtype of a `Word64` in Core, and
`nullPtr` zero; `castPtr`, `plusPtr`, `minusPtr`, `alignPtr`, `Eq`, `Ord`,
`IntPtr` and `WordPtr` in Haskell. `Storable` over the six scalar
primitives, its code fixed per instance and per target profile
(Foreign.C.Types, G27). `malloc`, `free` and `realloc` C's, through
`address_call` (G19, G20); `alloca` too, or Rune's allocation and
`address_of`. A C string through `strlen` and `address_peek_bytes`. An `&`
import: the symbol's identity, kept for the run, and `address_of`. A
`wrapper`: the callback's identity and `address_of`, with a table in rhc's
runtime from the address back to the identity for `freeHaskellFunPtr`. A
`dynamic` call: `address_adopt`, `prepare` and `address_call`, the
prepared call cached per address or released after it. A callback's pointer
arguments: the trampoline takes each borrowed identity's `address_of`
before the closure runs (a variant of `foreign_callback` that passes
addresses would save the registry's work, and is not proposed). StablePtr a
table in Haskell, and `castStablePtrToPtr` its index as an address, which
the Report says C must not dereference (D30).

## Which programs can reach it

| Path | How it names the family | The proposal |
|---|---|---|
| rhc's compiled code | the Mid text of rhc's FFI family names the primitives, as E10's family names `foreign` | allowed: the one client the decision names |
| Haskell source compiled by rhc | only through the 2010 library's Foreign.* and `foreign import`: a signature with no binding declares a primitive in rhc's library alone (`src/rhc/library.sml`, I5), so a program's module cannot name one | allowed: this is the Report's model, `peek` on any `Ptr`, the same as GHC's |
| rhc's Core interpreter (D33's (ii)) | SML: `bin/rhc --language=haskell2010 Main.hs` runs `CoreInterp`, which M16 gives the family over its own calls | one door, below |
| SML programs and libraries | `_prim "address_..."` | refused by the elaborator, `--allow-prim` or not; a program's unit annotated `allowAddress` let through, for the interpreter's door (both built) |
| Mid text (`tests/ir`, `MidText`) | by name | allowed: Mid is the compiler's representation, not a language programs are written in |
| bytecode written otherwise (rasm, an edited `.rbc`) | by index | not refused, and the review says so: Rune trusts the bytecode it loads, checking types (`vm_fatal`) and never intent, and the probe shows that `foreign` already reaches any address; a load-time refusal would be a check one edited byte removes |

**The elaborator's wall.** The group is marked by its heading in
`src/isa/prims.sml` (`PrimIsa.addressGroup`), which `make isa` makes
`Prims.address`, and `Elaborate` refuses `_prim` of any of its primitives in
every SML unit, `--allow-prim` or not: "primitive 'address_peek_int' takes a
raw address, which only rhc's Core names" (`tests/errors/err.prim_address`).
So today only Mid text names the family: what rhc writes, and
`tests/ffi/address.mid`. The interpreter's door needs one SML unit let
through, and is what brings the exception: a build annotation
`allowAddress`, as `allowPrim` is (`docs/build.md`, *Annotations*), built.
The driver gives it to the units of a program's build file that it
annotates and to no other (`src/driver/main.sml`, `addressUnit`): a
library's units are never a program's, so the Basis Library and the
libraries under `lib/` cannot take it. It is in the unit's cache key, so
that a unit compiled with it is not taken for one without it
(`tests/runner/scenarios.sml`, `address`, `address-allowed`,
`address-cache`). The editor's analysis (`lib/compiler/api`) does not read
it, and marks the family as refused in the door's file too. AGENTS.md
has the rule beside the one that keeps `_prim` out of libraries, written
at the owner's word (2026-12-07). Like `allowPrim`, the
annotation is a wall against accident and drift, not against a build that
asks for it.

**The interpreter's door** (built: the annotation, and in rhc's M16a the
file and `CoreInterp`'s use of it). `CoreInterp` is in
`lib/language/haskell`, a
library, which may not name a primitive. Proposed: one file of rhc's program
build, `src/rhc/address.sml`, the one unit of the tree annotated
`allowAddress`, defines the operations, and the driver hands them to
`CoreInterp` as a record, which runs the family's Core primitives through
it. Every other SML program is outside it, and the interpreter's address
operations are the compiled code's primitives, so one program gives one
output under both. The alternatives are worse: a Basis structure
`RuneAddress` is visible to every SML program that names it, since "the
prefix is how a reader tells them apart and not a wall"
(`lib/basis/library.build`); a library under `lib/` with a friends-only
header could hold the `_prim`, but only by an exception to AGENTS.md's rule.
As built, the record is `RhcAddress.door`, of the type `CorePrimFfi.door`:
the eleven primitives with `foreign` and `foreign_callback`, Rune's
`RuneForeign` types, which `rhc.build` annotates `allowAddress` and
`RhcMain`'s `interpret` gives `CorePrimFfi.openDoor` before `CoreInterp`
runs. `CoreInterp` runs the family's Core primitives through
`CorePrimFfi`'s interpreter half, which calls the record; without it, as in
a library's use of `CoreInterp`, a primitive of the family raises an
IOError that names the door.

## What can go wrong

1. **A read or write at a wrong address**: arithmetic past a block, a use
   after `free`, a pointer from C misused. Today C's pointers are unchecked
   already, Rune's own allocations are bounds-checked, and a released
   identity is refused. With the family none of it is checked for an
   address, as in C and in GHC: a peek of a freed block reads what is
   there, a poke corrupts C's heap and glibc aborts later. The Report makes
   each undefined (chapters 35 and 37). What remains: the null page refused
   (below), and rhc's library computing addresses only by the Report's
   operations.
2. **A write into Rune's own memory**: the SML heap, a value stack, the
   registry, the JIT's code. This is the worst case, a crash far from its
   cause, in the collector or the interpreter. No primitive of the family
   yields a heap address, and C is never given one (call arenas copy,
   [the runtime](runtime.md)), so a pointer into the heap is one a program
   made up from an integer, as in C [inferred: from `foreign.c` and
   `foreign_prim.h`, no address of the heap leaves the VM]. Built as a
   debugging aid, not on by default: under `--gc-verify` and in the
   sanitiser builds, an access that overlaps a chunk of the heap (the old
   space's, the nursery's, the large objects', the pool's), the value stack
   or the frames is a fatal error naming it (`heap_overlap`,
   `runtime/gc/check.c`; `tests/runtime/heap_test.c`); its cost per access
   is a walk of the collector's chunks, to be measured before it is made a
   default. The registry and the JIT's code are not in it.
3. **An image with addresses in it.** Today `Runtime.save`, restore and
   fork refuse with `EBUSY` while foreign resources live, and identities in
   a saved heap come back stale. A raw address in the heap is a word the
   save cannot see, and would come back as a wrong address in another
   process. rhc has no image API (G29), but nothing would stop one later.
   Built with the family: the first address primitive to run sets
   `VM.addresses_used`, and save, restore and fork (`vm_save`, `vm_become`,
   `vm_fork` in `runtime/image.c`, `p_posix_fork` in `runtime/prims.c`)
   refuse with `EBUSY` from then on, as for live resources, though every
   resource be released.
4. **The optimiser**: a peek moved past a poke or a call, merged with
   another, dropped, or speculated where a test guards it. The family's
   effects are `anything` and it is off cheap eagerness's whitelist (above);
   a test in the manner of `Opt.hs` holds pokes, peeks and calls in order at
   `-O0`, `-O1`, `-O2`, `--no-cheap-eagerness` and on the stack target.
5. **A Rune resource outliving the address taken of it**: an allocation
   released while `alloca`'s pointer is still used, a callback released
   while C keeps its thunk. Haskell's use of a released identity is refused
   today; of its address it is undefined, as the Report has it (`alloca`'s
   pointer is valid inside the action; a `FunPtr` after `freeHaskellFunPtr`).
   rhc's library brackets both; the VM cannot help.
6. **A width or code wrong in rhc** (a `CInt` poked with code 7 writes four
   bytes too many). The codes are fixed per `Storable` instance and per
   target profile in the library, and M16's tests read and write each type
   on x86-64 and under `make test-ffi-portability` on Linux x86, AArch64
   and big-endian PowerPC64, where `char` is unsigned.
7. **32-bit targets**: an address word that does not fit `uintptr_t` is
   refused (a fatal error) rather than truncated; a pointer poke writes four
   bytes.
8. **Tagged pointers** (AArch64's top byte): kept whole, boxed past 2^63;
   arithmetic on them is the program's, as in C.
9. **Threads**: none. rhc is single-threaded, and callbacks stay on the
   owning thread during a call (D31); raw addresses change nothing there.
10. **Callback pointer arguments after return** (G17): the address stays
    usable, where the borrowed identity was retired. Memory of C's stack
    used after its frame returned is undefined, as in C.
11. **Drift**: SML code that wants addresses copying rhc's door. The
    annotation, and AGENTS.md's rule (the owner's, 2026-12-07), make it
    visible in review; nothing makes it impossible, as nothing makes
    `--allow-prim` impossible.

## What checks remain

| Check | Identities today | The family |
|---|---|---|
| an argument's tag (every primitive; `vm_fatal` on a bytecode type error) | yes | yes |
| type codes, lengths, an address plus a length that wraps | yes | yes, a fatal error |
| null | identity 0 is no resource | an access in the first page (below 4096) is a fatal error naming the address, not a signal (built); an access of no bytes is none |
| an address that does not fit the target's pointer | not representable | a fatal error |
| bounds of Rune's allocations | yes | not for an address; the identity operations keep them |
| a released resource | refused | not for an address |
| a library retained while pointers into it live | yes | not for an address; rhc never closes a library |
| leases: no release during a call that uses it | yes | for the identities rhc still holds (calls, callbacks, symbols) |
| callbacks: owning thread, during a call, 64 deep, the trampoline, the delimiter (G09) | yes | unchanged |
| errno captured at once after the call | yes | unchanged |
| save, restore, fork with live resources | refused | refused, and after any address primitive (built) |
| a signature that lies | not caught (the probe) | not caught |
| the VM's own memory: the heap's chunks, the value stack, the frames | not reachable | under `--gc-verify` and in the sanitiser builds, an access that overlaps it is a fatal error naming it (built); otherwise not caught |

## What was built

On branch `h10i-v`, after R's `int` primitives of D21 and D22 (M11a,
merged into haskell2010 with master as M31a), on the answers the
owner took to the five questions below (2026-12-06).

- **The descriptions.** The eleven primitives in one group appended last to
  `src/isa/prims.sml` (`PrimIsa.addressGroup`), their effects `anything`;
  `make isa` gives their numbers, `docs/bytecode.md`'s row *Raw addresses*,
  and `Prims.address` (`src/isa/isagen.sml`), which the elaborator asks.
  The fingerprints moved once, for the family: the stack VM's from
  `006f5f61` to `0084541f` and the register VM's from `00bbddae` to
  `00eea0d0`.
- **The wall and its door.** `Elaborate` refuses `_prim` of any of the
  family in every SML unit, `--allow-prim` or not
  (`tests/errors/err.prim_address`), but one of a program's build that its
  build file annotates `allowAddress`, which is in the unit's cache key
  (`Elaborate.allowAddress`; `src/driver/main.sml`, `addressUnit`;
  `lib/compiler/driver/buildfile.sml`). No unit of the tree takes it yet:
  rhc's door is M16's.
- **The C.** `runtime/address_prim.h`, included by `runtime/prims.c` after
  `foreign_prim.h`: the peeks and pokes by `memcpy`, the null page, the
  width and the wrap checked by `address_at`, `address_of` and
  `address_adopt` over `foreign_address` and `foreign_adopt`
  (`runtime/foreign.c`), and `address_call` over `foreign_call_addresses`,
  `call_checked` in a raw mode in which a pointer argument's word is the
  address, a pointer result's address is the reply's word, and no lease or
  identity is made. `p_foreign`'s context, wire decoding and reply became
  helpers of `foreign_prim.h` that `address_call` shares, so the two give
  one reply. A build without foreign calls answers `ENOSYS` for the three
  new functions (`tests/runtime/foreign_disabled.c`).
- **The guard.** `heap_overlap` (`runtime/gc/check.c`), which
  `address_at` asks under `--gc-verify` and in a build with AddressSanitizer
  (GCC's `__SANITIZE_ADDRESS__`, clang's `__has_feature`): an access that
  overlaps a chunk of the heap, the value stack or the frames is a fatal
  error naming it.
- **Images.** `VM.addresses_used`, appended last to `VM` so that no field
  moves, is set by the first primitive of the family to run; `vm_save`,
  `vm_become`, `vm_fork` and `posix_fork` refuse with `EBUSY` from then on.
- **Callbacks.** `address_call` can run a callback, so each engine reloads
  its instruction count after it as after `foreign`: the stack and register
  templates (`src/isa/stack.sml`, `src/isa/regs.sml`), and the
  JIT (`runtime/register/jit/emit.c`); native code keeps no count.
- **Tests.** `tests/ffi/address.mid`, Mid text as rhc writes it with the
  SML it was printed from in its header, peeks and pokes an allocation's
  address at each type code, calls by address (a callback by its thunk's
  address, a function pointer C returns adopted, `abs` by its symbol's
  address, a pointer result), and expects `Runtime.save` refused once every
  resource is released; `tests/ffi/address-null.mid` stops at a peek in the
  null page with status 2 and nothing printed. `tests/ffi/check.sml` runs
  both on the stack and register VMs under `--gc-stress 7 --gc-verify`,
  both JIT tiers, native executables, the sanitiser VMs and the Windows builds, and
  `tests/ffi/cross-check.sml` on Linux x86, AArch64 and big-endian
  PowerPC64. `tests/runtime/foreign_test.c` checks `foreign_address`,
  `foreign_adopt` and a call by address directly, and
  `tests/runtime/heap_test.c` the guard's answer for an object of the
  nursery, of the old space, a large object, the value stack and C's
  memory. `tests/runner/scenarios.sml`'s build cases `address`,
  `address-allowed` and `address-cache` refuse the family to a unit with
  `allowPrim` alone, let it through with `allowAddress`, and keep the two
  apart in the cache.
- **The size.** 391 lines of the runtime's C added and 79 taken away,
  `address_prim.h` 204 of them and `p_foreign`'s helpers most of the
  rest, and 75 of the compiler's SML, against G13's estimate of 200 and
  100; the tests and the generated files beside.
- **What did not move.** SML's budgets (`make perf-check`); `make
  bootstrap` and `make check-cross` pass; and the compiler built by this
  branch's compiler from M31a's tree (`448fe6a39`) is byte for byte the
  M31a compiler but for the version string and the fingerprints, so the
  output for a program that names none of the family is unchanged.

rhc's side, the Core primitives over the family, Foreign.* and the
interpreter's door (its file, annotated `allowAddress`, and `CoreInterp`'s
use of it), is the haskell2010 roadmap's M16: its first part, M16a, built
the primitives, the door, `Foreign.Ptr`, `Foreign.Storable` and
`Foreign.Marshal.Alloc` ([rhc.md](../rhc.md), *Pointers and memory*).

## For the owner

The owner's answers, taken on 2026-12-06 as part of the family: "d29
questions as proposed, go", each proposal below as it stands, and each
built with the family.

1. **The interpreter's door** (built: the annotation, and the file in
   rhc's M16a): one file of rhc's own build, annotated `allowAddress`, handed to
   `CoreInterp` (proposed); or a Basis structure; or a library under `lib/`
   with an exception to AGENTS.md. Taken: the proposal. AGENTS.md's rule
   that no library takes the annotation was written at the owner's word
   (2026-12-07).
2. **The null page** (built: a fatal error): a fatal error (proposed), an
   exception rhc's program can catch, or C's signal. Taken: the proposal.
3. **Images** (built: refused): refuse save, restore and fork once an
   address primitive ran (proposed, with the family), or leave it until rhc
   has an image API. Taken: the proposal.
4. **The heap guard** (built: `--gc-verify` and the sanitiser builds): in
   `--gc-verify` and the sanitiser builds only (proposed), always, or not
   at all. Taken: the proposal.
5. **The set** (built: eleven): eleven primitives typed by Mid's
   representations (proposed), or two over raw 64-bit words with the
   conversions in Haskell, which allocates for every negative integer read.
   Taken: the proposal.

## Evidence

- The roadmap's D29 and M16, and E10's `gaps.tsv`, G13 to G18
  (`~/.cache/claude-rune-drafts/haskell2010/results/E10/`).
- `identity-bypass.sml` (`~/.cache/claude-rune-drafts/haskell2010/impl/v/probes/`):
  compiled with `bin/rune` and no flag, run on this tree's `runevm` and on
  `57c10f1a1`'s, with the same output (`identity-bypass.out`): libc's
  `strchr`, `memset` and `memcpy` prepared over integers give an
  allocation's address, write five bytes into it through that address, and
  copy the eight bytes past its end that `RuneForeign.read` refuses.
