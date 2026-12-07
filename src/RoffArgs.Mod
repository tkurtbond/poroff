MODULE RoffArgs;
(* RoffArgs: the command line and the environment, whole. The runtime's
   Args cuts an argument or a value short to the array it is given, and
   the C tools take any length (a long -F path, a TROFFMACS), so each is
   fetched into a String large enough for it.

   Each tool parses its own options, by its own rules (PLAN.md, Phase
   2.3); only dpost, which the C has call getopt, takes "--", through
   RoffGetopt.

   Halts (AGENTS.md, "Halt codes"): 102, an argument asked for that is
   not there.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Args, RoffStrings;

CONST
  NoSuchArg = 102;

VAR
  count-: INTEGER;  (* argc: the arguments, the program's name (0) too *)

(* Argument i, 0 for the program's name *)
PROCEDURE Get*(i: INTEGER): RoffStrings.String;
  VAR b: RoffStrings.String; size: LONGINT;
BEGIN
  ASSERT((i >= 0) & (i < count), NoSuchArg);
  (* Get fills b and cuts it short; one that fills b to its last place
     may have been cut, so it is fetched again into one twice as large *)
  size := 64;
  LOOP
    NEW(b, size); Args.Get(i, b^);
    IF RoffStrings.Length(b^) < size - 1 THEN EXIT END;
    size := 2 * size
  END;
  RETURN RoffStrings.New(b^)
END Get;

(* The value of the environment variable name, NIL if it is not set *)
PROCEDURE Getenv*(name-: ARRAY OF CHAR): RoffStrings.String;
  VAR b: RoffStrings.String; size: LONGINT; n: RoffStrings.String;
BEGIN
  n := RoffStrings.New(name);
  size := 64;
  LOOP
    NEW(b, size);
    IF ~Args.getEnv(n^, b^) THEN RETURN NIL END;
    IF RoffStrings.Length(b^) < size - 1 THEN EXIT END;
    size := 2 * size
  END;
  RETURN RoffStrings.New(b^)
END Getenv;

BEGIN
  count := Args.argc
END RoffArgs.
