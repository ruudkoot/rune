-- Module Foreign.Marshal.Error, chapter 33 of the Haskell 2010 Report,
-- which prints no code for it: base 4.3's (the haskell2010 roadmap's M16),
-- as provenance.tsv says. A modified version of the Report and of base,
-- which does not define Haskell 2010: LICENSE says what was changed.
--
-- The errors are the Prelude's userError, raised by ioError. The family
-- that reads C's errno is Foreign.C.Error's (26), not this module's.

module Foreign.Marshal.Error (
    throwIf, throwIf_, throwIfNeg, throwIfNeg_, throwIfNull, void
  ) where

import Foreign.Ptr (Ptr, nullPtr)

-- the action's result, or a userError of msgfct's text where pred holds of it
throwIf :: (a -> Bool)  -- the error's condition on the action's result
        -> (a -> String) -- the error's text from that result
        -> IO a         -- the action
        -> IO a
throwIf pred msgfct act  =
  do
    res <- act
    (if pred res then ioError . userError . msgfct else return) res

throwIf_                 :: (a -> Bool) -> (a -> String) -> IO a -> IO ()
throwIf_ pred msgfct act  = void $ throwIf pred msgfct act

throwIfNeg :: (Ord a, Num a) => (a -> String) -> IO a -> IO a
throwIfNeg  = throwIf (< 0)

throwIfNeg_ :: (Ord a, Num a) => (a -> String) -> IO a -> IO ()
throwIfNeg_  = throwIf_ (< 0)

throwIfNull :: String -> IO (Ptr a) -> IO (Ptr a)
throwIfNull  = throwIf (== nullPtr) . const

-- the action's result discarded
void     :: IO a -> IO ()
void act  = act >> return ()
