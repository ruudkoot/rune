-- rows: tr.case.b.guards.h2010 tr.case.s.guards tr.dec.pat.guards.h2010 N24
-- Report 2010 3.17.3: rule (c), an alternative of guard sequences, each falling to the next and the last to `e'`
-- bound once as `y`; rule (s), a guard of several qualifiers as nested cases, each falling to a copy of `e'` (N24);
-- and 4.4.3.2, a pattern binding's guards. Each guarded form beside its translation, which agree on every argument.
module Main (main) where

guarded :: Maybe Int -> String
guarded v = case v of
  Just n | n > 10, even n -> "big even"
         | Just m <- lookup n table, let s = m ++ "!" -> s
         | n < 0 -> neg
    where neg = "negative"
  _ -> "other"

translated :: Maybe Int -> String
translated v = case "other" of
  y -> case v of
         Just n -> let neg = "negative" in
                   case () of
                     () | n > 10 -> case () of { () | even n -> "big even"; _ -> two n neg y }
                     _ -> two n neg y
         _ -> y
  where
    two n neg y = case () of
      () | Just m <- lookup n table -> case () of { () | let s = m ++ "!" -> s; _ -> three n neg y }
      _ -> three n neg y
    three n neg y = case () of { () | n < 0 -> neg; _ -> y }

table :: [(Int, String)]
table = [(1, "one"), (12, "twelve")]

config :: [(String, (Int, Int))]
config = [("range", (3, 9))]

-- a pattern binding's guards, and their translation
(lo, hi)
  | Just (a, b) <- lookup key config, a <= b = (a, b)
  | otherwise = (0, 0)
  where key = "range"

(lo', hi')
  | Just (a, b) <- lookup "none" config = (a, b)
  | let z = -1 = (z, z)

(lo2, hi2) = let key = "range" in
  case () of
    () | Just (a, b) <- lookup key config, a <= b -> (a, b)
       | otherwise -> (0, 0)
    _ -> error "Unmatched pattern"

main :: IO ()
main = do
  let vs = [Just 12, Just 11, Just 1, Just (-5), Just 3, Nothing]
  print (map guarded vs)
  print (map guarded vs == map translated vs)
  print ((lo, hi), (lo', hi'), (lo, hi) == (lo2, hi2))
