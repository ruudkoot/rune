-- E10's item 2 (results/E10/progs/Boom.hs), for Haskell 2010: an exception a callback raises, kept while C runs and
-- raised again once qsort returns (RuneForeign's protocol, in Mid).
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import Foreign.C.Types (CInt(..), CSize(..))

type Cmp = Ptr CInt -> Ptr CInt -> IO CInt
foreign import ccall "qsort" c_qsort :: Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ()
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)

main :: IO ()
main = do
  arr <- mallocBytes 16
  sequence_ [pokeElemOff arr i (fromInteger (toInteger (4 - i))) | i <- [0 .. 3]]
  cmp <- mkCmp (\a b -> do x <- peek a; if x == 3 then error "boom in the comparator" else return 0)
  putStrLn "before qsort"
  c_qsort arr 4 4 cmp
  putStrLn "WRONG: after qsort"
