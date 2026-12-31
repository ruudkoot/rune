# Foreign-interface acceptance subjects

`fixture.h`/`fixture.c` are an independent native subject: exact scalar
extrema, aggregate arguments/results, overlapping buffers, owned strings,
allocation failures, error values overwritten during cleanup, retained
callbacks, nested native calls, default variadic promotions and stdcall.
`oracle.c` calls it directly and optionally through libffi. The subject
contains no Rune runtime code. Later SML bindings must match these results.

`namespace.c` joins every subject library with a C variable and a function
pointer C returns: `calls.sml` reads and writes the variable through its
symbol and calls the pointer, and resolves `abs` in the program's own
namespace; `callbacks.sml` calls a callback directly and through the pointer
C returns for it (the haskell2010 roadmap's G02, G06, G07). `escape.sml`,
compiled with `--allow-prim`, roots a closure that raises with no trusted
wrapper: the runtime checks expect it to end as an uncaught exception "in a
foreign callback", printing nothing (G09). `stdio.sml` holds C's output by
stdio and the program's to the order they were printed in, a callback that
prints in the middle of a C function that does among them (`rf_cb_say`), on
every VM, compiled by the JIT and in native code.

`address.mid` and `address-null.mid` are Mid, as rhc writes it, since the
elaborator refuses the raw-address family to SML (D29,
[raw addresses](../../docs/ffi/addresses.md)): each carries the SML it was
printed from. `address.mid` peeks and pokes an allocation's address at each
type code, calls by address (a callback by its thunk's address, a function
pointer C returns, `abs` by its symbol's address), and expects
`Runtime.save` refused once an address primitive ran; `address-null.mid`
peeks in the null page, which the runtime checks expect to stop the program
with status 2, printing nothing.

`win32_oracle.c` checks actual Windows creation-time callbacks, synchronous
nested sends, UTF-16 titles, resource/timer cleanup and destruction on both
Windows widths. It creates a hidden window; it does not replace interactive
GUI acceptance. `contracts.sml` is an independent finite state model for
the common message/paint contract and elaborates all public signatures.

Run `make test-ffi-contracts` for portable M0 checks and
`make test-ffi-windows` for the native Windows reference programs.
Every child has a bounded timeout and a private output directory. Source
validation checks vendored SDL hashes; `sdk` additionally validates an
installed original SDK selected by `RUNEFFI_WINDOWS_SDK`.
The dated `evidence/` records commands, identities and unresolved checks.
Successful native reference programs establish expected behavior, not a
passing Rune bridge or completed GUI milestone.

`make test-ffi-header-layout` checks selected original SDL/SDK type layouts,
nested field offsets, constants and Win32 macro expressions against native
C. Configure the pinned SDK/MSVC include roots as documented in
`ffi/win32/README.md` to enable its Windows cases. `make test-ffi-real32`
compares binary32 conversion against six independent native C targets.
