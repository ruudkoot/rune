-- Report 2010 2.4 and 8.3: `foreign` is a reservedid, no variable, where Haskell 98 has it one (R62;
-- tests/hs/accept/lex.reserved.notspecial).
module Main (main) where

foreign :: Int -> Int
foreign x = x + 1

main :: IO ()
main = print (foreign 41)
