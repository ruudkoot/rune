-- rows: exp.guard.lefttoright pat.guard.after
-- Report 2010 3.13: a guard's qualifiers are tried left to right and the first that fails fails the guard, so a
-- qualifier after a failed one is never evaluated; and a guard is evaluated only after the arguments matched. The
-- last line is a bottom: the second qualifier forced.
module Main (main) where

order :: Int -> String
order n
  | n > 0, error "second qualifier forced" = "no"
  | otherwise = "unreached"

after :: [Int] -> Int -> String
after [] _ = "empty"
after (_ : _) n
  | Just m <- lookup n [(1, "one")] = m
after _ _ = "fell through"

main :: IO ()
main = do
  print (order (-1))
  putStrLn (after [] undefined)
  putStrLn (after [0] 1)
  putStrLn (after [0] 2)
  putStrLn (order 1)
