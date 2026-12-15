-- MultiWayIf: `if | g1 -> e1 | g2 -> e2` takes the first guard that holds.
-- Its guards open a layout context at the first `|`, whose lines at that
-- column continue it with no semicolon, and which a line further left or a
-- token it cannot take ends; or they are in braces, with no semicolons
-- either, and any indentation. GHC's testsuite's ParserMultiWayIf and
-- T10807, with braces, `do` and `where` round them; with PatternGuards,
-- which 98 mode lacks, for T10807's guards of two qualifiers. GHC 9.4.7
-- prints the same.
module Main (main) where

x :: Int
x  = 10
x1 = if | x < 10 -> "< 10" | otherwise -> ""
x2 = if | x < 10 -> "< 10"
        | otherwise -> ""
x4 = if | True -> "yes"
x5 = if | True -> if | False -> 1 | True -> 2

x6 = if | x < 10 -> if | True -> "yes"
                       | False -> "no"
        | otherwise -> "maybe"

x7 = (if | True -> 0)

-- the guard's lines at the `|`'s column, with no semicolon between them
f1 x = if | even x
           , x /= 0
           -> True
          | otherwise
           -> False

f2 x = if | even x
          , x /= 0
          -> True
          | otherwise
          -> False

-- the `|` of the case's alternative is left of the `if`'s, which it ends
f3 x = case x of
         x' | even x'   -> if | even x' -> 1 | otherwise -> error "should be unreachable"
            | otherwise -> 3

f4 x = case x of
         x' | even x'   -> if
             | even x' -> 1
             | otherwise -> error "should be unreachable"
            | otherwise -> 3

sign :: Int -> String
sign n = if { | n < 0 -> "negative" | n == 0 -> "zero"
  | otherwise -> "positive" }

describe :: Int -> String
describe n = label ++ "!"
  where
    label = if | n > 100 -> big
               | n > 10 -> "medium"
               | otherwise -> "small"
    big = "big"

main :: IO ()
main = do
  print (x1, x2, x4)
  print $ x5 == 2 && x6 == "maybe" && x7 == 0
  print (map f1 [0, 1, 2], map f2 [0, 1, 2])
  print (f3 1, f3 2, f4 1, f4 2)
  let y = if | x > 5 -> "more"
             | otherwise -> "less"
  putStrLn y
  mapM_ (putStrLn . sign) [-1, 0, 1]
  putStrLn (unwords (map describe [5, 50, 500]))
  if | x > 0 -> putStrLn "a statement"
     | otherwise -> return ()
  putStrLn "done"
