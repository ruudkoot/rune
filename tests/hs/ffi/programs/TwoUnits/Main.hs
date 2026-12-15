-- E10 (D32; results/E10/progs/TwoUnits.hs), for Haskell 2010: a callback's exception kept by the trampoline of Wrap's
-- unit and looked for by the call of Main's: the pending-exception cell must be one for the program (CoreToMid's shared
-- globals), not one per unit.
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import Foreign.C.Types (CInt(..), CSize(..))
import Wrap

foreign import ccall "qsort" c_qsort :: Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ()

main :: IO ()
main = do
  arr <- mallocBytes 16
  sequence_ [pokeElemOff arr i (fromInteger (toInteger (4 - i))) | i <- [0 .. 3]]
  cmp <- mkCmp (\a b -> error "boom in Wrap's callback")
  putStrLn "before qsort"
  c_qsort arr 4 4 cmp
  putStrLn "WRONG: after qsort (the callback's exception was lost)"
