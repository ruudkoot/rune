-- Haskell 98 has no foreign declaration: in 98 mode `foreign import` stays a parse error at `import` (E3's foreign1;
-- M3's check holds 98 still).
module Main (main) where

foreign import ccall "abs" c_abs :: Int -> Int

main :: IO ()
main = print (c_abs (-1))
