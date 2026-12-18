-- E10's item 4 (D31; results/E10/progs/Later.hs), for Haskell 2010: callbacks C makes when no foreign call of the
-- program is active: an on_exit handler (after main), and a signal handler (while Haskell code runs). Rune's contract
-- (docs/ffi/callbacks.md) rejects both entries and returns the declared failure value without running Haskell.
module Main (main) where

import Foreign.Ptr
import Foreign.C.Types (CInt(..))
import System.IO (hFlush, stdout)

type OnExit = CInt -> Ptr () -> IO ()
type Handler = CInt -> IO ()
foreign import ccall "on_exit" c_on_exit :: FunPtr OnExit -> Ptr () -> IO CInt
foreign import ccall "wrapper" mkOnExit :: OnExit -> IO (FunPtr OnExit)
foreign import ccall "signal" c_signal :: CInt -> FunPtr Handler -> IO (FunPtr Handler)
foreign import ccall "wrapper" mkHandler :: Handler -> IO (FunPtr Handler)
foreign import ccall "alarm" c_alarm :: CInt -> IO CInt

spin :: Int -> Int -> Int
spin 0 acc = acc
spin n acc | acc < 0 = 0
           | otherwise = spin (n - 1) (acc + n `mod` 7)

main :: IO ()
main = do
  h <- mkOnExit (\status _ -> putStrLn ("WRONG? on_exit ran the Haskell handler, status " ++ show status) >> hFlush stdout)
  r <- c_on_exit h nullPtr
  putStrLn ("on_exit registered: " ++ show r)
  s <- mkHandler (\n -> putStrLn ("WRONG? SIGALRM ran the Haskell handler " ++ show n) >> hFlush stdout)
  _ <- c_signal 14 s
  _ <- c_alarm 1
  putStrLn ("spinning: " ++ show (spin 20000000 0))
  putStrLn "main returns"
  hFlush stdout
