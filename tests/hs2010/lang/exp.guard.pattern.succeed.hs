-- rows: exp.guard.pattern exp.guard.pattern.fail exp.guard.scope exp.guards.syntax syn10.guard.1 syn10.guards.1 syn10.gdpat.1 syn10.gdrhs.1 dec.guards.rhs tr.dec.fun.guards
-- Report 2010 3.13: `pat <- infixexp` succeeds where the value matches the pattern and binds its variables in the
-- guards after it and in the body; one that fails fails its guarded expression, the next tried, then the next
-- clause; in a function's equations, an alternative's guards and a guard of several qualifiers (n >= 1).
module Main (main) where

lookupBoth :: Eq k => k -> k -> [(k, v)] -> Maybe (v, v)
lookupBoth a b env
  | Just x <- lookup a env, Just y <- lookup b env = Just (x, y)
  | otherwise = Nothing

nested :: [Int] -> Int
nested xs
  | (y:ys) <- xs, (z:_) <- ys = y + z
  | [y] <- xs = y
nested _ = -1

describe :: Maybe Int -> String
describe m = case m of
  Just k | (q, 0) <- k `divMod` 2 -> "half " ++ show q
         | k > 100 -> "large odd"
  Just k -> "odd " ++ show k
  Nothing -> "none"

-- a constructor operator's pattern, a literal's and a lazy one (which always matches)
shapes :: [Int] -> Maybe Int -> String
shapes xs m
  | 0 : rest <- xs = "zero then " ++ show (length rest)
  | ~(Just k) <- m, null xs = "lazy " ++ show (k `seq` 1 :: Int)
  | otherwise = "other"

main :: IO ()
main = do
  print (lookupBoth 1 2 [(1, "a"), (2, "b")])
  print (lookupBoth 1 3 [(1, "a"), (2, "b")])
  print (map nested [[1, 2, 3], [5], []])
  mapM_ (putStrLn . describe) [Just 8, Just 101, Just 7, Nothing]
  mapM_ putStrLn [shapes [0, 1, 2] Nothing, shapes [] (Just 4), shapes [1] Nothing]
