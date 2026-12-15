-- The haskell2010 roadmap's M16 (D30's (i)): Foreign.StablePtr, a table of values in Haskell. A StablePtr goes
-- through C and back: an argument and the result of an import (8.4.2's basic type StablePtr a), memmove's of no
-- bytes; bsearch's key, a Haskell function its comparator, a wrapper's, applies; and through memory, Storable's.
-- A value is held unevaluated; the table grows past its first slots; deRefStablePtr and freeStablePtr of one freed,
-- which 36.1 leaves undefined, raise an IOError.
module Main (main) where

import Data.Int (Int32)
import Data.Word (Word64)
import Foreign.Ptr
import Foreign.StablePtr
import Foreign.Storable
import Foreign.Marshal.Alloc (mallocBytes, free)
import System.IO.Error (catch, ioeGetErrorString)

foreign import ccall "memmove" c_same :: StablePtr a -> StablePtr a -> Word64 -> IO (StablePtr a)

type Cmp = StablePtr (Int32 -> Ordering) -> Ptr Int32 -> IO Int32
foreign import ccall "bsearch" c_bsearch
  :: StablePtr (Int32 -> Ordering) -> Ptr Int32 -> Word64 -> Word64 -> FunPtr Cmp -> IO (Ptr Int32)
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)

raises :: String -> IO () -> IO ()
raises what act = catch (act >> putStrLn ("WRONG: " ++ what)) (\e -> putStrLn (what ++ ": " ++ ioeGetErrorString e))

main :: IO ()
main = do
  s <- newStablePtr "a Haskell string, through memmove"
  s' <- c_same s s 0
  deRefStablePtr s' >>= putStrLn
  print (s == s', castStablePtrToPtr s /= nullPtr, castPtrToStablePtr (castStablePtrToPtr s) == s)

  let xs = [2, 3, 5, 7, 11, 13, 17, 19] :: [Int32]
  arr <- mallocBytes (4 * length xs)
  sequence_ [pokeElemOff arr i x | (i, x) <- zip [0 ..] xs]
  cmp <- mkCmp (\k e -> do f <- deRefStablePtr k
                           x <- peek e
                           return (case f x of LT -> -1; EQ -> 0; GT -> 1))
  let search n = do key <- newStablePtr (compare n)
                    r <- c_bsearch key arr (fromIntegral (length xs)) 4 cmp
                    freeStablePtr key
                    return (if r == nullPtr then Nothing else Just (minusPtr r arr `div` 4))
  mapM search [7, 8, 19, 2] >>= print

  cell <- mallocBytes 8
  t <- newStablePtr [1 :: Integer ..]
  poke cell t
  t' <- peek cell
  deRefStablePtr t' >>= print . take 3
  print (sizeOf t, alignment t, t == t')
  free cell

  u <- newStablePtr (error "WRONG: a value forced" :: Int)
  freeStablePtr u
  putStrLn "an unevaluated value held and freed"

  ps <- mapM newStablePtr [1 .. 40 :: Int]
  mapM deRefStablePtr ps >>= print . sum
  mapM_ freeStablePtr ps
  q <- newStablePtr 'q'
  deRefStablePtr q >>= print

  freeStablePtr t
  raises "deRefStablePtr of one freed" (deRefStablePtr t >>= print . take 1)
  raises "freeStablePtr of one freed" (freeStablePtr t)
  raises "deRefStablePtr of nullPtr's" (deRefStablePtr (castPtrToStablePtr nullPtr :: StablePtr Int) >>= print)
