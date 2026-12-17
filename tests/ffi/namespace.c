/* A C variable read and written through its symbol, and a function pointer
   native code returns, for the runtime's namespace and function operations
   (haskell2010 M15: G06, G07); fixture.h remains unmodified. */
#include "fixture.h"
RF_EXPORT int32_t rf_global = 41;
RF_EXPORT int32_t rf_global_bump(void) { return ++rf_global; }
static int32_t negate(int32_t value) { return -value; }
typedef int32_t (*rf_unary)(int32_t);
RF_EXPORT rf_unary rf_negation(void) { return negate; }
