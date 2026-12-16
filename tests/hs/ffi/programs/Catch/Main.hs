-- E10's item 2 (results/E10/progs/Catch.hs), for Haskell 2010: an IOError a callback raises, caught by the Prelude's
-- catch around the foreign call that ran the callback.
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import Foreign.C.Types (CInt(..), CSize(..))
import System.IO.Error (catch)

type Cmp = Ptr CInt -> Ptr CInt -> IO CInt
foreign import ccall "qsort" c_qsort :: Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ()
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)

main :: IO ()
main = do
  arr <- mallocBytes 16
  sequence_ [pokeElemOff arr i (fromInteger (toInteger (4 - i))) | i <- [0 .. 3]]
  calls <- mkCmp (\a b -> ioError (userError "from the comparator"))
  c_qsort arr 4 4 calls `catch` \e -> putStrLn ("caught: " ++ show e)
  ok <- mkCmp (\a b -> do x <- peek a; y <- peek b; return (signum (x - y)))
  c_qsort arr 4 4 ok
  mapM (peekElemOff arr) [0 .. 3] >>= print
