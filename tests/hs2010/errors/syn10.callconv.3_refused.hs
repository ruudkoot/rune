-- rows: ffi.callconv.unknown deviation
-- Report 2010 10.5 gives callconv -> system-specific calling conventions, and 8.4.1 leaves the set open ("individual
-- implementations may elect to support additional calling conventions") and every convention but ccall optional. rhc
-- refuses one it does not implement, here GHC's capi: a deviation conceded by the Report.
module Main (main) where

foreign import capi "stdlib.h abs" c_abs :: Int -> Int

main :: IO ()
main = print (c_abs (-1))
