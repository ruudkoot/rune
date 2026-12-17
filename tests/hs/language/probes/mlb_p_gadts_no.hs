{-# LANGUAGE GADTs, NoMonoLocalBinds #-}
module M where
f :: Int -> ((Int, Char), (Int, Bool))
f x = let g y = (x, y) in (g (toEnum 97), g True)
