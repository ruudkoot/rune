-- rows: lib.foreignmarshalerror.throwifnegu lib.foreignmarshalerror.throwifnull lib.foreignmarshalerror.throwifu lib.foreignmarshalerror.void
-- Report 2010 33: Foreign.Marshal.Error, base 4.3's (the haskell2010 roadmap's M16). throwIf and its kin run their
-- action once and give its result, or raise a userError of the text made from the result where the condition
-- holds: throwIfNeg below 0 at several types, throwIfNull at nullPtr, and the forms ending in _ discarding the
-- result; void runs its action and discards its result. GHC 9.4.7 prints the same.
module Main (main) where

import Foreign.Ptr (Ptr, nullPtr, plusPtr)
import Foreign.Marshal.Error
import System.IO.Error (catch, ioeGetErrorString, isUserError)

report :: Show a => IO a -> IO ()
report act =
  (act >>= print) `catch` (\e -> putStrLn ("userError " ++ show (isUserError e) ++ ": " ++ ioeGetErrorString e))

-- an action that says it runs
noisy :: a -> IO a
noisy x = putStrLn "running" >> return x

main :: IO ()
main = do
  report (throwIf even (\n -> "even: " ++ show n) (noisy (3 :: Int)))
  report (throwIf even (\n -> "even: " ++ show n) (noisy (4 :: Int)))
  report (throwIf_ null (const "empty") (return ""))
  report (throwIf_ null (const "empty") (return "x"))
  report (throwIfNeg (\n -> "negative: " ++ show n) (return (0 :: Int)))
  report (throwIfNeg (\n -> "negative: " ++ show n) (return (-1 :: Integer)))
  report (throwIfNeg (\n -> "negative: " ++ show n) (return (-0.5 :: Double)))
  report (throwIfNeg_ (\n -> "negative: " ++ show n) (noisy (5 :: Int)))
  report (throwIfNeg_ (\n -> "negative: " ++ show n) (noisy (-5 :: Int)))
  report (throwIfNull "null pointer" (return (nullPtr `plusPtr` 16 :: Ptr Int)))
  report (throwIfNull "null pointer" (return (nullPtr :: Ptr Int)))
  report (void (noisy 'x'))
