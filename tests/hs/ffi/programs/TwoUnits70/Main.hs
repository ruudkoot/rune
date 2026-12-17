-- E10 (D32; results/E10/progs/TwoUnits70.hs), for Haskell 2010: TwoUnits' question asked 70 times: a wrapper made by
-- Wrap's unit, raising, called by qsort from Main's unit. Each exception must come back to Main's caller, and callbacks
-- must still work after.
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import Foreign.C.Types (CInt(..), CSize(..))
import System.IO.Error (catch)
import Wrap

foreign import ccall "qsort" c_qsort :: Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ()

attempt :: Ptr CInt -> FunPtr Cmp -> Int -> IO Bool
attempt arr cmp i = (c_qsort arr 4 4 cmp >> return False) `catch` \_ -> return True

main :: IO ()
main = do
  arr <- mallocBytes 16
  sequence_ [pokeElemOff arr i (fromInteger (toInteger (4 - i))) | i <- [0 .. 3]]
  bad <- mkCmp (\_ _ -> ioError (userError "raised in Wrap's comparator"))
  rs <- mapM (attempt arr bad) [1 .. 70]
  putStrLn ("raised to the caller in " ++ show (length (filter id rs)) ++ " of 70 calls")
  ok <- mkCmp (\a b -> do x <- peek a; y <- peek b; return (signum (x - y)))
  c_qsort arr 4 4 ok
  mapM (peekElemOff arr) [0 .. 3] >>= print
