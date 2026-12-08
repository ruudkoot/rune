-- rows: exp.case.guard.fallthrough
-- Report 2010 3.13: a guarded expression whose guards all succeed has its body evaluated in the environment of the
-- pattern and the alternative's `where`, extended with the guards' bindings, a pattern guard's and a `let`'s, one
-- shadowing the pattern's; when no guarded expression of an alternative succeeds, the next alternative is tried, the
-- `where` no obstacle.
module Main (main) where

classify :: [(String, Int)] -> String -> String
classify env key = case lookup key env of
  Just v | Just w <- lookup (key ++ "'") env, let s = v + w, s > limit
           -> key ++ " sums to " ++ show s ++ " over " ++ show limit
         | let d = v * 2, d > limit -> key ++ " doubles to " ++ show d
    where limit = 10
  Just v -> key ++ " is " ++ show v
  Nothing -> key ++ " is missing"

-- the guard's `v` shadows the pattern's in the body
rename :: Maybe Int -> String
rename m = case m of
  Just v | Just v <- lookup v names -> v
  _ -> "unnamed"
  where names = [(1, "one"), (2, "two")]

main :: IO ()
main = do
  mapM_ (putStrLn . classify env) ["a", "b", "c", "d"]
  print (map rename [Just 1, Just 3, Nothing])
  where env = [("a", 4), ("a'", 9), ("b", 6), ("c", 2), ("c'", 1)]
