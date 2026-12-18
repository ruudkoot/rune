-- E10 (D33; results/E10/progs/Cost.hs), for Haskell 2010: the cost of a call: 100000 calls of a pure import (abs) and
-- of an IO import (abs again), against 100000 of Haskell's own abs.
module Main (main) where

import Foreign.C.Types (CInt(..))
import System.Environment (getArgs)

foreign import ccall "abs" c_abs :: CInt -> CInt
foreign import ccall "abs" io_abs :: CInt -> IO CInt

sumC :: Int -> CInt -> CInt
sumC 0 acc = acc
sumC n acc = acc `seq` sumC (n - 1) (acc + c_abs (fromInteger (toInteger (n `mod` 5 - 2))))

sumH :: Int -> CInt -> CInt
sumH 0 acc = acc
sumH n acc = acc `seq` sumH (n - 1) (acc + abs (fromInteger (toInteger (n `mod` 5 - 2))))

loopIO :: Int -> CInt -> IO CInt
loopIO 0 acc = return acc
loopIO n acc = io_abs (fromInteger (toInteger (n `mod` 5 - 2))) >>= \r -> acc `seq` loopIO (n - 1) (acc + r)

main :: IO ()
main = do
  args <- getArgs
  case args of
    ["haskell", n] -> print (sumH (read n) 0)
    ["pure", n] -> print (sumC (read n) 0)
    ["io", n] -> loopIO (read n) 0 >>= print
    _ -> putStrLn "usage: haskell|pure|io N"
