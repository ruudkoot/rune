-- E10 (D32; results/E10/progs/Wrap.hs), for Haskell 2010: a wrapper made in a module of its own, so that in a compile a
-- unit at a time its trampoline is in this unit's Mid, and the call that runs it in Main's.
module Wrap (Cmp, mkCmp) where

import Foreign.Ptr
import Foreign.C.Types (CInt(..))

type Cmp = Ptr CInt -> Ptr CInt -> IO CInt
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)
