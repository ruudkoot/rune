-- E10's item 2 (results/E10/progs/Loop.hs), for Haskell 2010: a callback that forces a suspension already under
-- evaluation (form C's blackhole, D12 of 98). r is a pure bsearch whose comparator forces r: Haskell's answer is
-- bottom, <<loop>>.
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import Foreign.C.Types (CInt(..), CSize(..))
import Foreign.Marshal (unsafeLocalState)

type Cmp = Ptr CInt -> Ptr CInt -> IO CInt
foreign import ccall "bsearch" c_bsearch :: Ptr CInt -> Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> Ptr CInt
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)

main :: IO ()
main = do
  key <- mallocBytes 4
  poke key 3
  arr <- mallocBytes 12
  sequence_ [pokeElemOff arr i (fromInteger (toInteger i)) | i <- [0, 1, 2]]
  -- a comparator that forces an unrelated pure call first: allowed
  let other = c_bsearch key arr 3 4 plainCmp
      plainCmp = unsafeLocalState (mkCmp (\a b -> do x <- peek a; y <- peek b; return (signum (x - y))))
  print (other == nullPtr)
  let r = c_bsearch key arr 3 4 cmp
      cmp = unsafeLocalState (mkCmp (\a b -> r `seq` return 0))
  print (r == nullPtr)
  putStrLn "WRONG: no loop"
