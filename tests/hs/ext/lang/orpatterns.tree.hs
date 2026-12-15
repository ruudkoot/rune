-- OrPatterns under Sestoft's order (--match=sestoft): clauses with
-- or-patterns among those the tree takes apart, each such clause matched in
-- the Report's order where the tree reaches it, an or-pattern's
-- alternatives tried in order, the first that matches taken. Judged from
-- GHC 9.12's or_patterns.rst, as GHC 9.4.7 has it not.
module Main (main) where

data C = R | G | B | K

h :: C -> Maybe Int -> Int
h (R; G) (Just 0) = 1
h K Nothing = 2
h (B; K) (Just _) = 3
h _ (Nothing; Just 1) = 4
h _ _ = 5

main :: IO ()
main = print [h R (Just 0), h G (Just 1), h K Nothing, h B (Just 9), h K (Just 2), h R Nothing, h G (Just 2), h B Nothing]
