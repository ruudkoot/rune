module M where
data R = R { x :: Int }
f :: R -> Int
f R{..} = x
