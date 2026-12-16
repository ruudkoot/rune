-- MultiWayIf's guards are a function's (3.13): pattern guards, `let` and
-- booleans (PatternGuards on, which 98 mode lacks), each guard's bindings in
-- scope in its expression alone, and where no guard holds the `if` is
-- bottom. GHC's testsuite's DsMultiWayIf, its last line forced without
-- Control.Exception, which neither library has: the lines before it
-- printed, the program ends with status 1. GHC 9.4.7 stops so too, at the
-- same line, its message its own.
module Main (main) where

table :: [(Int, String)]
table = [(1, "one"), (100, "hundred")]

f :: [(Int, String)] -> Int -> String
f t x = if | l <- length t, l > 2, l < 5 -> "length is 3 or 4"
           | Just y <- lookup x t -> y
           | False -> "impossible"
           | null t -> "empty"
           | let n = show x, length n > 2 -> "long " ++ n

main :: IO ()
main = do
  print $ [ f table 1   == "one"
          , f table 100 == "hundred"
          , f [] 1      == "empty"
          , f [undefined, undefined, undefined] (undefined :: Int) ==
              "length is 3 or 4"
          , f ((0, "zero") : table) 100 == "length is 3 or 4"
          , f table 999 == "long 999"
          ]
  putStrLn (f table 99)
