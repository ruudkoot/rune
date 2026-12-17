{-# LANGUAGE
      BangPatterns
    , TupleSections
  #-}
{-# LANGUAGE LambdaCase #-}
module M where
f :: Int -> (Bool, Int)
f = (True,)
g :: Int -> Int
g = \case { _ -> 0 }
