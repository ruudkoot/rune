-- 8.5.1's impent: `static`, a header ending in `.h`, `&` and a C identifier, each optional and in that order, or
-- `dynamic`, or `wrapper`; anything else is refused, as is a variable that is no C identifier where the entity omits
-- the name.
module Main (main) where

foreign import ccall "stdlib.h abs extra" e1 :: Int -> Int
foreign import ccall "1abs" e2 :: Int -> Int
foreign import ccall "&" e3 :: Int
foreign import ccall "abs stdlib.h" e4 :: Int -> Int
foreign import ccall "ab\233s" e5 :: Int -> Int

main :: IO ()
main = print (e1 1 + e2 2 + e3 + e4 4 + e5 5)
