-- Report 8.4.2: a newtype is marshallable only where its constructor is visible; Age exports its type abstractly,
-- so Main may not marshal it, though Age's own module may.
module Main (main) where

import Age (Age, age)

foreign import ccall "stdlib.h labs" c_labs :: Age -> Age

main :: IO ()
main = print (age (c_labs (age (-3))))
