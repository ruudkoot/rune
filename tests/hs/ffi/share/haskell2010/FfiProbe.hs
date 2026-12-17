-- The FFI's tests' probe of Rune's foreign layer (tests/hs/ffi), which no
-- module of the library gives: the number of the process's live identities,
-- read before and after what takes one (alloca's blocks, a wrapper) to see
-- that it is released. Laid over share/rhc by the runner as a module of the
-- library, so that its primitive is bound by its signature alone; every
-- other name the programs use is the library's Foreign.*.

module FfiProbe (liveResources) where

import PreludeBuiltin (primElided)    -- the reader's binding of a primitive (src/rhc/library.sml, I5 to I7)

-- Core's primitive (CorePrimFfi)
ffi_live :: IO Int

-- the number of the process's live identities of Rune's foreign layer
liveResources :: IO Int
liveResources = ffi_live
