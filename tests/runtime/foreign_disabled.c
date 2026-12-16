#include "foreign.h"
#include <errno.h>
#include <stdio.h>
int main(void) {
    Foreign *f = foreign_create(NULL);
    if (!f || foreign_available() || foreign_live(f) != 0) return 1;
    if (foreign_library(f, "missing", 7) != 0 || foreign_error(f)->error_number != ENOSYS) return 1;
    if (foreign_program(f) != 0 || foreign_error(f)->error_number != ENOSYS) return 1;
    if (foreign_memory(f, 1) != 0 || foreign_error(f)->error_number != ENOSYS) return 1;
    if (foreign_prepare_variadic(f, 0, 0, FOREIGN_VOID, NULL, 0, 0) != 0 || foreign_error(f)->error_number != ENOSYS) return 1;
    uint64_t address = 0; ForeignValue result;
    ForeignError captured;
    if (foreign_address(f, 1, &address) != -1 || foreign_error(f)->error_number != ENOSYS) return 1;
    if (foreign_adopt(f, 4096) != 0 || foreign_error(f)->error_number != ENOSYS) return 1;
    if (foreign_call_addresses(f, 1, NULL, 0, &result, &captured) != -1 || foreign_error(f)->error_number != ENOSYS) return 1;
    uint64_t rejected; ForeignCallbackFault first;
    if (foreign_callback_status(f, 0, 0, &rejected, &first) != -1 || foreign_error(f)->error_number != ENOSYS) return 1;
    if (foreign_restore_identity_floor(27) || foreign_identity_floor() != 27) return 1;
    if (foreign_restore_identity_floor(1) || foreign_identity_floor() != 27) return 1;
    if (foreign_restore_identity_floor(0) != -1 || foreign_identity_floor() != 27) return 1;
    foreign_destroy(f);
    puts("PASS foreign disabled C: no libffi dependency");
    return 0;
}
