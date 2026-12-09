-- rows: N1 deviation
-- Report 8.5.1 and 8.4.3: a wrapper's function pointer that C keeps and calls after the call it was given to has
-- returned, here glibc's on_exit after main. The Report does not say whether such a call may run Haskell; rhc
-- refuses it silently (the haskell2010 roadmap's D31, B: Rune's callbacks run only during a foreign call of the
-- program, on its thread), a deviation on the ground "ambiguous" (tests/hs2010/deviations.tsv): the handler never runs.
module Main (main) where

import Foreign.Ptr (Ptr, FunPtr)
import System.IO (hFlush, stdout)

type OnExit = Int -> Ptr Int -> IO ()

foreign import ccall "wrapper" mkOnExit :: OnExit -> IO (FunPtr OnExit)
foreign import ccall "stdlib.h on_exit" c_on_exit :: FunPtr OnExit -> Ptr Int -> IO Int
foreign import ccall "stdlib.h malloc" c_malloc :: Int -> IO (Ptr Int)

main :: IO ()
main = do
  h <- mkOnExit (\_ _ -> putStrLn "the handler ran after main" >> hFlush stdout)
  p <- c_malloc 8
  _ <- c_on_exit h p
  putStrLn "main returns"
  hFlush stdout
