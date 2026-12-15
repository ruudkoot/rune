-- Module Foreign.Marshal, chapter 30 of the Haskell 2010 Report, which
-- prints no code for it: the other modules of Foreign.Marshal re-exported,
-- and base 4.3's unsafeLocalState over rhc's own unsafe_perform_io (the
-- haskell2010 roadmap's M16), as provenance.tsv says. A modified version of
-- the Report and of base, which does not define Haskell 2010: LICENSE says
-- what was changed.

module Foreign.Marshal (
    module Foreign.Marshal.Alloc, module Foreign.Marshal.Array,
    module Foreign.Marshal.Error, module Foreign.Marshal.Utils,
    unsafeLocalState
  ) where

import PreludeRuntime (unsafe_perform_io)
import Foreign.Marshal.Alloc
import Foreign.Marshal.Array
import Foreign.Marshal.Error
import Foreign.Marshal.Utils

-- an action of local allocation and of reads and writes of that storage
-- alone, as a pure value; any other is undefined (30)
unsafeLocalState :: IO a -> a
unsafeLocalState = unsafe_perform_io
