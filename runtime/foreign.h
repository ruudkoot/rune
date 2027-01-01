#ifndef RUNE_FOREIGN_H
#define RUNE_FOREIGN_H
#include <stddef.h>
#include <stdint.h>
#ifndef RUNE_FFI
#define RUNE_FFI 0
#endif

typedef uint64_t ForeignId;
typedef struct Foreign Foreign;
typedef struct {
    void *(*open)(const char *path, size_t length);
    void *(*symbol)(void *library, const char *name, size_t length);
    int (*close)(void *library);
    void (*error)(int *error_number, uint32_t *native_error, char *message, size_t capacity);
    void (*capture)(int *error_number, uint32_t *native_error);
    /* The program's own namespace, a library the hooks above take. */
    void *(*program)(void);
} ForeignSystem;
typedef enum {
    FOREIGN_VOID, FOREIGN_I8, FOREIGN_U8, FOREIGN_I16, FOREIGN_U16,
    FOREIGN_I32, FOREIGN_U32, FOREIGN_I64, FOREIGN_U64,
    FOREIGN_F32, FOREIGN_F64, FOREIGN_POINTER
} ForeignType;
typedef struct {
    ForeignType type;
    union { int64_t integer; uint64_t word; double real; ForeignId pointer; } value;
} ForeignValue;
typedef struct { int error_number; uint32_t native_error; char message[256]; } ForeignError;
typedef enum { FOREIGN_FAIL_NEVER, FOREIGN_FAIL_ZERO, FOREIGN_FAIL_NONZERO, FOREIGN_FAIL_NEGATIVE } ForeignFailure;
/* Hooks are called only on the context's creating thread, within a native
   call. The opaque state is owned until the closure's explicit release.
   Return 0 on success, negative to use the native fallback, or positive for
   a contained exception: later callbacks in this activation bypass SML. */
typedef int (*ForeignCallback)(void *state, const ForeignValue *, size_t, ForeignValue *);
typedef void (*ForeignCallbackFree)(void *state);
typedef struct { size_t index; uint64_t key; ForeignValue value; } ForeignCallbackFailure;
typedef enum { FOREIGN_CALLBACK_NONE, FOREIGN_CALLBACK_WRONG_THREAD,
               FOREIGN_CALLBACK_NO_ACTIVATION, FOREIGN_CALLBACK_DISABLED,
               FOREIGN_CALLBACK_ENTRY_FAILURE } ForeignCallbackFault;

Foreign *foreign_create(const ForeignSystem *system);
/* The calling thread is the context's owner from here on, which its creator
   is at first: of a program of several workers whichever calls, each by the
   lock that it holds until it has done, a callback's whole run included.
   Not while another thread is within a call */
void foreign_owned(Foreign *foreign);
/* No thread's, until the next owns it: the one that did is to be within a call
   that another may be made beside, and what enters from it is no callback of
   the program's */
void foreign_disowned(Foreign *foreign);
int foreign_available(void);
/* Pointer bytes, little-endian flag (bit 8), stdcall availability (bit 9). */
uint64_t foreign_target(void);
/* Version, compiler architecture, CHAR_BIT, char signedness, followed by
   char/short/int/long/longLong/pointer/wchar/float/double/bool size/alignment. */
#define FOREIGN_FACTS_BYTES 24
void foreign_facts(unsigned char facts[FOREIGN_FACTS_BYTES]);
/* Disable entry, unload providers while retained memory/thunks live, then
   release VM roots. Returns -1 before teardown on active use; an unload
   failure leaves a closing context which permits only a destroy retry. */
int foreign_destroy(Foreign *foreign);
/* Terminal process exit only: disable entry without freeing active roots. */
void foreign_abandon(Foreign *foreign);
/* Disabled unproven registrations retained until process termination. */
size_t foreign_quarantined(void);
/* Images preserve the next unused identity, never native capabilities.
   Restoring may only advance this process-wide floor; zero is invalid. */
uint64_t foreign_identity_floor(void);
int foreign_restore_identity_floor(uint64_t floor);
const ForeignError *foreign_error(const Foreign *foreign);
size_t foreign_live(const Foreign *foreign);
int foreign_alive(const Foreign *foreign, ForeignId resource);
/* -1 on invalid/non-pointer resources; otherwise native address equality. */
int foreign_same(Foreign *foreign, ForeignId left, ForeignId right);
ForeignId foreign_library(Foreign *foreign, const char *path, size_t length);
/* The program's own namespace as a library: its symbols are those the
   executable and the libraries of global scope define (sys_library_program). */
ForeignId foreign_program(Foreign *foreign);
/* A symbol is also memory of unknown extent, read and written as a native
   pointer result is: a C variable's storage, bounded by nothing here. */
ForeignId foreign_symbol(Foreign *foreign, ForeignId library, const char *name, size_t length);
ForeignId foreign_memory(Foreign *foreign, size_t length);
int foreign_read(Foreign *foreign, ForeignId memory, size_t offset, void *data, size_t length);
int foreign_write(Foreign *foreign, ForeignId memory, size_t offset, const void *data, size_t length);
/* The bytes from offset to the end of the first code unit (of one byte or two)
   that is zero: 0, or 1 where limit bytes, or the resource, end before one.
   It reads one unit after another and none past the terminator. Of memory of
   no known extent (a pointer, a symbol) the caller promises that it can be
   read up to the terminator or the limit, whichever comes first. */
int foreign_terminated(Foreign *foreign, ForeignId memory, size_t offset, size_t limit, size_t unit, size_t *length);
ForeignId foreign_view(Foreign *foreign, ForeignId memory, size_t offset, size_t length);
/* The function is a symbol, a native pointer or a callback's thunk; the
   prepared call retains it, so it cannot be released while the call lives. */
ForeignId foreign_prepare(Foreign *foreign, ForeignId function, int abi, ForeignType result, const ForeignType *arguments, size_t count);
/* Tail types must already satisfy the C default argument promotions. */
ForeignId foreign_prepare_variadic(Foreign *foreign, ForeignId function, int abi, ForeignType result,
                                  const ForeignType *arguments, size_t count, size_t fixed_count);
ForeignId foreign_callback(Foreign *foreign, int abi, ForeignType result, const ForeignType *arguments, size_t count,
                          ForeignValue failure, const ForeignCallbackFailure *cases, size_t ncases, ForeignCallback callback, ForeignCallbackFree release, void *state);
/* Owner-only atomic snapshot; reset returns the old status and clears it.
   Counts saturate at 2^56-1. Wrong-thread queries set errno, not registry state. */
int foreign_callback_status(Foreign *foreign, ForeignId callback, int reset,
                            uint64_t *rejected, ForeignCallbackFault *first);
int foreign_call(Foreign *foreign, ForeignId call, const ForeignValue *arguments, size_t count, ForeignValue *result, ForeignError *captured);
/* A call that may wait (RuneForeign.blocking), in the parts of a foreign_call:
   begun, which checks and leases what it uses, by the owning thread; made,
   by any thread and once at most, which touches nothing of the registry;
   ended, by the owner again, which frees it. No callback is entered from
   it: on another thread because that is no owner's, on the owner's because
   it is no activation. The arguments are the call's from here on, where it
   is begun, and freed with it. NULL: refused, as foreign_call's -1.
   foreign_call_end of one that was not made takes result NULL */
typedef struct ForeignCall ForeignCall;
ForeignCall *foreign_call_begin(Foreign *foreign, ForeignId call, ForeignValue *arguments, size_t count);
void foreign_call_make(ForeignCall *call);
void foreign_call_end(ForeignCall *call, ForeignValue *result, ForeignError *captured);
/* Atomically guard a native-owned pointer through its annotated destructor.
   A native failure preserves ownership; success also retires the identity. */
int foreign_dispose(Foreign *foreign, ForeignId resource, ForeignId call, const ForeignValue *arguments,
                    size_t count, ForeignFailure failure, ForeignValue *result, ForeignError *captured, int *disposed);
/* Canonical opaque identities cannot be dereferenced as memory. */
ForeignId foreign_alias_handle(Foreign *foreign, ForeignId pointer);
int foreign_consume_handle(Foreign *foreign, ForeignId resource, ForeignId call, const ForeignValue *arguments,
                           size_t count, ForeignFailure failure, ForeignValue *result, ForeignError *captured, int *disposed);
int foreign_release(Foreign *foreign, ForeignId resource);
/* The address family (the haskell2010 roadmap's D29; docs/ffi/addresses.md),
   for rhc's Core alone. foreign_address gives the native address of a live
   pointer resource (memory, a view, a pointer, a symbol, a callback's thunk,
   a handle): 0, or -1. foreign_adopt makes a pointer resource of an
   address, of no known extent, as a pointer a call returned is: one into
   Rune's storage retains it. foreign_call_addresses is foreign_call with a
   pointer argument's word the address itself and a pointer result's the
   address: it takes no lease and makes no resource. */
int foreign_address(Foreign *foreign, ForeignId resource, uint64_t *address);
ForeignId foreign_adopt(Foreign *foreign, uint64_t address);
int foreign_call_addresses(Foreign *foreign, ForeignId call, const ForeignValue *arguments, size_t count,
                           ForeignValue *result, ForeignError *captured);
#endif
