-- rows: ffi.import.pure
-- Report 8.4.2: an external function is strict in all its arguments, and a pure import's call is a value, made when
-- it is demanded and shared (8.4.3): an argument's error comes before the call, when the call is demanded, and not
-- before.
module Main (main) where

foreign import ccall "stdlib.h labs" c_labs :: Int -> Int

main :: IO ()
main = do
  let unused = c_labs (error "never demanded")
      twice = c_labs (-5)
  print (length [unused])
  print (twice + twice)
  print (c_labs (c_labs (-4)))
  print (c_labs (error "the argument, forced by the call"))
