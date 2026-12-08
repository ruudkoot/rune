-- Report 5 and 4.5.5 (R160): as `main = return ()`, main's type IO t first fixes the monad of `return 1`, and Rule 2
-- then defaults the literal's `Num` to Integer, so the program runs and its result is discarded.
main = return 1
