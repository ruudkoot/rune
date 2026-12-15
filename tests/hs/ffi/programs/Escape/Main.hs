-- E10 (D31; results/E10/progs/Escape.hs), for Haskell 2010: whether a callback's exception goes through the
-- trampoline's protocol (kept, the call returns, raised again) or escapes the callback past qsort's C frames. An escape
-- leaves the VM's callback depth raised, and past 64 nested scopes the VM refuses entry (runtime/callback.c:12): the
-- comparator would then not run, and no exception would come.
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import Foreign.C.Types (CInt(..), CSize(..))
import System.IO.Error (catch)

type Cmp = Ptr CInt -> Ptr CInt -> IO CInt
foreign import ccall "qsort" c_qsort :: Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ()
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)

attempt :: Ptr CInt -> FunPtr Cmp -> Int -> IO Bool
attempt arr cmp i = (c_qsort arr 4 4 cmp >> return False) `catch` \_ -> return True

main :: IO ()
main = do
  arr <- mallocBytes 16
  sequence_ [pokeElemOff arr i (fromInteger (toInteger (4 - i))) | i <- [0 .. 3]]
  bad <- mkCmp (\_ _ -> ioError (userError "raised in the comparator"))
  rs <- mapM (attempt arr bad) [1 .. 70]
  putStrLn ("raised to the caller in " ++ show (length (filter id rs)) ++ " of 70 calls")
  ok <- mkCmp (\a b -> do x <- peek a; y <- peek b; return (signum (x - y)))
  c_qsort arr 4 4 ok
  mapM (peekElemOff arr) [0 .. 3] >>= print
