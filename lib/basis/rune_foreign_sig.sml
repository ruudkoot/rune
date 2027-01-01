(* The trusted generic bridge used by ordinary foreign-support libraries.
   Native addresses stay outside the SML heap; resource handles are opaque.

   Area: The runtime

   Status: extension *)
signature RUNE_FOREIGN =
sig
  (* A process-local library, symbol, allocation, view or prepared call. *)
  eqtype resource
  (* Fixed scalar ABI types. Target C aliases are resolved above this layer. *)
  datatype scalar = Void | SInt8 | UInt8 | SInt16 | UInt16 | SInt32 | UInt32
    | SInt64 | UInt64 | Float32 | Float64 | Pointer
  (* Checked scalar arguments; addresses use resource identities. *)
  datatype argument = Signed of Int64.int | Unsigned of Word64.word
    | Real of real | Address of resource option
  (* A callback's default or argument-dependent native failure result. *)
  datatype callbackFailure = Default of argument | ByArgument of
    {index : int, cases : (Word64.word * argument) list, default : argument}
  (* A rejected entry's reason: another OS thread, no owning native call,
     disabled entry, or failure to enter the bounded interpreter. *)
  datatype callbackFault = WrongThread | NoActivation | EntryDisabled | EntryFailure
  (* An integral destructor result's annotated failure condition. *)
  datatype failure = NoFailure | Zero | Nonzero | Negative
  (* Captured immediately after native execution, before cleanup. *)
  type error = {number : int, native : Word32.word, message : string}
  (* A successful native invocation's raw result and captured error. *)
  type result = {bytes : string, pointer : resource option, error : error}
  (* A bridge, availability, lifetime, bounds or native loader failure. *)
  exception Error of error
  (* `available ()` reports whether this runtime has libffi support. *)
  val available : unit -> bool
  (* `target ()` reports C pointer bytes, byte order and x86 Windows stdcall.

     These are native ABI facts; SML's word size is independent of them.
     Target facts remain available when dynamic calls are disabled. *)
  val target : unit -> {pointerBytes : int, littleEndian : bool, stdcall : bool}
  (* `abiFacts ()` measures the runtime compiler's scalar C representation.

     Architecture, character width/signedness and scalar sizes/alignments
     distinguish LP64, LLP64 and ILP32 profiles before libraries are opened.
     Names are char, short, int, long, longLong, pointer, wchar, float, double
     and bool. This query is available without libffi and creates no resources. *)
  val abiFacts : unit -> {architecture : string, charBits : int, charSigned : bool,
    scalars : {name : string, size : int, alignment : int} list}
  (* `openLibrary name` opens a native library lazily requested by a caller.

     Raises: `Error` for unavailable support or a loader failure. *)
  val openLibrary : string -> resource
  (* `openProgram ()` opens the running program's own namespace as a library.

     Its symbols are those of the executable and of the libraries it loaded
     at start-up. On POSIX the libraries `openLibrary` opened are not part of
     it, since they are opened with local scope; on Windows every module
     loaded when a name is resolved is, in load order after the executable.
     A function a C library keeps in its static part, as glibc keeps
     `atexit`, is in no namespace a loader sees.

     Raises: `Error` for unavailable support, or where the system has no
     dynamic loader. *)
  val openProgram : unit -> resource
  (* `symbol (library, name)` resolves one symbol and retains its library.

     A symbol is a function to `prepare`, or the storage of a C variable,
     which `read`, `write` and `view` take with no extent known, as a pointer
     native code returned.

     Raises: `Error` for missing symbols or invalid resources. *)
  val symbol : resource * string -> resource
  (* `allocate length` makes zeroed foreign-owned storage of that byte size.

     Raises: `Error` for unavailable support or allocation failure. *)
  val allocate : Word64.word -> resource
  (* `read (memory, offset, length)` copies bytes into an immutable string.

     Allocations and views have checked bounds. A pointer returned by native
     code inherits known allocation bounds when possible; other returned
     pointers, and symbols, require the calling library to establish the
     readable extent.

     Raises: `Error` for stale resources or out-of-bounds runs. *)
  val read : resource * Word64.word * int -> string
  (* `terminated (memory, offset, limit, unitBytes)` copies bytes up to and with the first zero code unit.

     A code unit is one byte or two. The answer is `NONE` where `limit`
     bytes, or the known extent of the memory, end before one. The search
     reads one unit after another and nothing past the terminator. Of a
     returned pointer or a symbol, whose extent nothing here knows, the
     caller promises that it can be read up to the terminator or to the
     limit, whichever comes first.

     Raises: `Error` for stale resources, an offset out of bounds, a negative
     limit or another unit width. *)
  val terminated : resource * Word64.word * int * int -> string option
  (* `write (memory, offset, bytes)` copies bytes into foreign storage.

     Raises: `Error` for stale resources or out-of-bounds runs. *)
  val write : resource * Word64.word * string -> unit
  (* `view (memory, offset, length)` shares a checked foreign-memory range.

     Raises: `Error` for invalid runs. The parent remains retained. *)
  val view : resource * Word64.word * Word64.word -> resource
  (* `prepare {symbol, abi, result, arguments}` prepares a fixed call.

     The function is a symbol, a pointer native code returned, or a
     callback, which is called by its own signature alone. The prepared call
     retains it. ABI 0 is the target default; ABI 1 is Windows x86 stdcall.

     Raises: `Error` for unsupported interfaces, invalid resources, or a
     callback prepared with another signature than its own. *)
  val prepare : {symbol : resource, abi : int, result : scalar, arguments : scalar list} -> resource
  (* `prepareVariadic {symbol, abi, result, arguments, fixedCount}` prepares an outgoing C variadic call.

     The complete argument list includes its nonempty fixed prefix. Tail
     types and values must already have C default argument promotions:
     float becomes double, and narrow integers become int or unsigned int.
     Unpromoted tail types and nondefault ABIs are rejected. Reuse the
     prepared resource for this exact signature; a different tail requires
     another resource, explicitly released after use. Variadic callbacks
     and automatic format-string interpretation are unsupported.

     Raises: `Error` for invalid counts, unpromoted types or unavailable support. *)
  val prepareVariadic : {symbol : resource, abi : int, result : scalar,
    arguments : scalar list, fixedCount : int} -> resource
  (* `blocking call` is the prepared call `call`, declared to be one that may wait.

     `invoke` and `invokeDeferred` of it make the call on another thread of
     the process where the program has more than one fiber: the fiber that
     asked waits for its end, and the others run. A call that is not
     declared so runs on the thread of the fiber, and until it returns no
     other runs there: with one worker (`Fiber.workers`) all of them wait, and
     with several the others that call foreign code, which is done one at a
     time. That is right for one that is short, which costs less so, and
     needed for one that calls back.

     A fiber that is bound to a thread (`Fiber.bound`) makes the call on that
     one, declared or not.

     A callback entered from such a call gives its failure value, whichever
     thread runs it, and `callbackStatus` counts it. The errors captured are
     those of the thread that made the call. Until the call returns nothing
     ends it, the user's interrupt neither, and the storage it was given
     stays allocated, though another fiber can write to it. `dispose` and
     `consumeHandle` make the call as if it were not declared.

     It is the resource that `prepare` made, by another name: releasing one
     releases both.

     Raises: `Error` for a resource that is not a prepared call. *)
  val blocking : resource -> resource
  (* `callback {abi, result, arguments, function, failure}` roots a closure.

     Entry is synchronous on the creating VM thread while a native call is
     active. Nested foreign calls are permitted; callbacks use a bounded
     interpreter delimiter even when their caller uses JIT or native code.
     Pointer arguments borrow identities valid for this callback only.
     Result ranges and pointer liveness are checked inside the exception boundary.
     The native caller must unregister the closure before `release`.
     An escaping SML exception returns the annotated failure value, then
     `invoke` or `dispose` raises it after native control returns safely.
     Foreign-thread entry returns the failure value without executing SML.

     Raises: `Error` for unavailable callbacks or invalid scalar policies. *)
  val callback : {abi : int, result : scalar, arguments : scalar list,
    function : argument list -> argument, failure : callbackFailure} -> resource
  (* `callbackStatus {callback, reset}` observes rejected native entries.

     The owning VM thread receives an atomic snapshot of the count and the
     first reason since creation or reset. A reset returns the old snapshot
     and clears both fields together; concurrent entries belong to either
     snapshot. The count saturates at 2^56-1. User callback exceptions and
     deliberate suppression after an earlier exception are not rejections.
     Inspection does not raise or consume saved callback exceptions, change
     native failure results, or replace a call's captured native errors.

     Raises: `Error` for unavailable support, stale or non-callback resources. *)
  val callbackStatus : {callback : resource, reset : bool} ->
    {rejected : Word64.word, first : callbackFault option}
  (* `invokeDeferred (call, arguments)` returns saved callback exceptions.

     The raw result, captured error and pointer identity are available before
     the caller propagates the original exception. Ownership adapters must
     release owned native results on this path before raising it. Each call
     has its own exception activation; nested calls cannot consume an outer
     pending exception. Later callbacks in a failed activation return their
     annotated failure value without executing SML.

     Raises: `Error` for unavailable support or invalid calls/arguments. *)
  val invokeDeferred : resource * argument list -> {result : result, callbackException : exn option}
  (* `invoke (call, arguments)` executes one prepared call.

     Signed, unsigned and real results use eight little-endian bytes.
     Pointer results are opaque resources, with `NONE` for native null.
     Captured errors are interpreted by the calling library's policy.
     An escaping callback exception is propagated after native return. An
     unexposed pointer registry identity is then released; native allocation
     ownership is unknown here. Owned result adapters use `invokeDeferred`
     to run their annotated cleanup before propagating the exception.

     Raises: `Error` for unavailable support or invalid calls/arguments. *)
  val invoke : resource * argument list -> result
  (* `dispose {resource, call, arguments, failure}` runs a native destructor.

     The resource must be a native-owned pointer with no active uses or live
     dependents. Reentry cannot access or destroy it while destruction runs.
     Success retires its identity; a native failure preserves it for retry.
     The returned raw status and captured error survive either outcome.

     Raises: `Error` before native entry for invalid ownership or busy state. *)
  val dispose : {resource : resource, call : resource, arguments : argument list,
    failure : failure} -> {disposed : bool, result : result}
  (* `aliasHandle pointer` adopts a canonical opaque native handle identity.

     Native return values and callback-borrowed pointers can be adopted.
     Equal live native addresses share one identity. Handles retain their
     library and cannot be read, written or viewed as foreign storage.

     Raises: `Error` for stale pointers or aliases of Rune-owned memory. *)
  val aliasHandle : resource -> resource
  (* `consumeHandle {resource, call, arguments, failure}` destroys a handle.

     An active native caller may retain a handle while a nested callback
     destroys it. Nested native handle uses remain valid during destruction;
     recursive destruction fails. Native success retires all pointer aliases
     together, including uses suspended in outer calls. A native failure
     preserves ownership. Ordinary memory disposal retains its strict guards.

     Raises: `Error` for invalid ownership or recursive destruction. *)
  val consumeHandle : {resource : resource, call : resource, arguments : argument list,
    failure : failure} -> {disposed : bool, result : result}
  (* `sameAddress (left, right)` compares native pointer identities safely.

     This does not read storage. Allocations, views, symbols and returned
     pointers may be compared, including a pointer undergoing destruction.

     Raises: `Error` for stale or non-pointer resources. *)
  val sameAddress : resource * resource -> bool
  (* `isLive resource` checks its registry identity and refreshes its tombstone.

     A retired or previously released resource returns false. This never
     treats an old identity as a new allocation at the same native address. *)
  val isLive : resource -> bool
  (* `release resource` releases it after all dependents have been released.

     Its SML tombstone survives images; stale values cannot become live.

     Raises: `Error` for a second release, active use or live dependents. *)
  val release : resource -> unit
  (* `live ()` counts native resources owned by this VM. *)
  val live : unit -> Word64.word
end
