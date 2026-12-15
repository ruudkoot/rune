-- E10's item 2 (results/E10/progs/Nested.hs), for Haskell 2010: a callback that forces a suspension not yet evaluated,
-- whose own evaluation makes a nested foreign call (and a nested callback).
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import Foreign.C.Types (CInt(..), CSize(..))

type Cmp = Ptr CInt -> Ptr CInt -> IO CInt
foreign import ccall "bsearch" c_bsearch :: Ptr CInt -> Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> Ptr CInt
foreign import ccall "qsort" c_qsort :: Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ()
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)

plain :: Cmp
plain a b = do x <- peek a; y <- peek b; return (signum (x - y))

main :: IO ()
main = do
  key <- mallocBytes 4
  poke key 2
  arr <- mallocBytes 12
  sequence_ [pokeElemOff arr i (fromInteger (toInteger (2 - i))) | i <- [0, 1, 2]]
  inner <- mkCmp plain
  let found = c_bsearch key arr 3 4 inner     -- forced inside qsort's comparator
  outer <- mkCmp (\a b -> found `seq` plain a b)
  c_qsort arr 3 4 outer
  mapM (peekElemOff arr) [0, 1, 2] >>= print
  print (found == nullPtr)
