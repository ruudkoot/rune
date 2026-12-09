-- 8.5.2 and D27's (i): stdcall, x86 Windows' convention, is refused at compile time on every other target.
module Main (main) where

foreign import stdcall "abs" std_abs :: Int -> Int

main :: IO ()
main = print (std_abs (-5))
