-- Report 5 and 4.5.5 (R160): `mapM_ return []` is at `m ()` under `Monad m` twice over, mapM_'s and return's; main's
-- type IO t, taken before Rule 2, makes both IO, and the program runs.
main = mapM_ return []
