MODULE hunt;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* hunt: the records of a bibliography's database holding a query's
   words, a query a line from standard input, for lookbib and by hand.

   Ported from heirloom-doctools' refer/hunt1.c (main), refer/hunt3.c
   (getq) and refer/tick.c (tick, tock), at 2e9b0c6, under their
   licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE); the search itself is RefHunt's. Their
   header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "hunt1.c	1.6	05/06/02 SMI"
	from OpenSolaris "hunt3.c	1.3	05/06/02 SMI"
	from OpenSolaris "tick.c	1.3	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What hunt does, as the C's:
   - Options come first, each a word of its own: -a (records kept
     unchecked), -r prog (the program that gives a record from its
     tag), -F[c] and -T[c] (how many records written whole, and their
     names: a digit, n or 0 for none, else all), -i query (the one
     query, in place of standard input), -l N (the records read from
     the first list), -g (files newer than the index not searched),
     -CN (N words may be missing), -P (each word's hash on standard
     error), -m (the time each query took). Others are passed over.
     With no database (or an option's value missing), exit 1 and
     nothing said.
   - Each line of standard input is a query, its words the runs of
     letters and digits; a line with none is passed over; a 0X ends
     the input.

   What poroff does differently (PLAN.md, Phase 13.2):
   - -s str, -o str and -t str, which gave refer the last record
     written whole and the records' names in the buffer str, write
     them to standard output at each query's end (#5b); the C writes
     them into its argument, and nothing comes out.
   - -m gives the elapsed time and the processor's in seconds, the
     user's and the system's from pounix's getrusage (#4a, finished by
     #1a, 2026-12-15); the C divides seconds by 60, and clock ticks by
     60, whatever the clock's rate. *)

IMPORT S := RoffStrings, T := RefText, RefHunt, RoffInput, RoffOut, RoffDiag,
  RoffArgs, RoffReals, Clocks, Durations, UnixProcesses, UnixErrors;

VAR
  o: RefHunt.Options;
  k: INTEGER; a, sinput, db: S.String;
  measure, eof, sout, tout: BOOLEAN;
  tagout, soutput, line: T.Buffer;
  words: RefHunt.Words; n, pos: LONGINT;
  in: RoffInput.Reader;
  started: BOOLEAN; elapsed: Durations.Duration;
  user, sys: LONGINT;  (* the processor's time at tick, in microseconds *)

(* The next argument, k moved past it; exit 1 if there is none, as the
   C's argc falls below 2 *)
PROCEDURE Value(VAR k: INTEGER): S.String;
BEGIN
  INC(k);
  IF k >= RoffArgs.count THEN RoffDiag.Exit(1) END;
  RETURN RoffArgs.Get(k)
END Value;

(* The next query's words into words and n, as getq: from -i's string
   once, else a line of standard input; eof set when there is no more *)
PROCEDURE GetQuery;
  VAR c: CHAR;
BEGIN
  n := 0; pos := 0;
  IF sinput # NIL THEN
    RefHunt.GetQuery(sinput^, S.Length(sinput^), TRUE, pos, words, n);
    eof := TRUE
  ELSE
    T.Clear(line);
    LOOP
      IF ~RoffInput.Read(in, c) OR (c = 0X) THEN eof := TRUE; EXIT END;
      IF c = 0AX THEN EXIT END;
      T.Char(line, c)
    END;
    RefHunt.GetQuery(line.s^, line.len, FALSE, pos, words, n)
  END
END GetQuery;

PROCEDURE Seconds(t: LONGREAL);
  VAR s: ARRAY 64 OF CHAR;
BEGIN
  RoffReals.Format(t, "f", 2, FALSE, s);
  RoffOut.String(s)
END Seconds;

(* The processor's time so far, in microseconds, the program's and the
   system's; 0 if getrusage fails, which it doesn't for this process *)
PROCEDURE Times(VAR user, sys: LONGINT);
  VAR err: UnixErrors.Error;
BEGIN
  IF ~UnixProcesses.Times(user, sys, err) THEN user := 0; sys := 0 END
END Times;

(* The time since tick, as tock *)
PROCEDURE Tock;
  VAR e: Durations.Duration; u, s: LONGINT; use, sy: LONGREAL;
BEGIN
  IF ~started THEN RETURN END;
  e := Clocks.Since(elapsed); Times(u, s);
  use := (u - user) / 1.0D6; sy := (s - sys) / 1.0D6;
  RoffOut.String("Elapsed "); Seconds(Durations.ToSeconds(e));
  RoffOut.String(" CPU "); Seconds(use + sy);
  RoffOut.String(" (user "); Seconds(use);
  RoffOut.String(", sys "); Seconds(sy); RoffOut.String(")"); RoffOut.Ln
END Tock;

BEGIN
  RefHunt.Defaults(o); o.lmaster := 500; o.tags := 0;
  measure := FALSE; sinput := NIL; sout := FALSE; tout := FALSE;
  k := 1;
  LOOP
    IF k >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(k);
    IF a[0] # "-" THEN EXIT END;
    CASE a[1] OF
    | "a": o.falseDrops := TRUE
    | "r": o.rprog := Value(k)
    | "F": o.full := RefHunt.SetFrom(a[2])
    | "T": o.tags := RefHunt.SetFrom(a[2])
    | "i": sinput := Value(k)
    | "s", "o": a := Value(k); sout := TRUE
    | "t": a := Value(k); tout := TRUE
    | "l": a := Value(k); o.lmaster := S.Atoi(a^, 0)
    | "g": RefHunt.keepOld := FALSE
    | "C": o.colevel := S.Atoi(a^, 2)
    | "P": o.prfreqs := TRUE
    | "m": measure := TRUE
    ELSE
    END;
    INC(k)
  END;
  IF k >= RoffArgs.count THEN RoffDiag.Exit(1) END;
  db := RoffArgs.Get(k);
  RefHunt.Open(db^);
  IF tout THEN tagout := T.New() ELSE tagout := NIL END;
  IF sout THEN soutput := T.New() ELSE soutput := NIL END;
  line := T.New(); words := NIL; eof := FALSE; started := FALSE;
  in := RoffInput.OpenStdin("standard input");
  WHILE ~eof DO
    GetQuery;
    IF measure THEN
      started := TRUE; elapsed := Clocks.Monotonic(); Times(user, sys)
    END;
    IF n > 0 THEN
      IF soutput # NIL THEN T.Clear(soutput) END;
      RefHunt.Search(o, words, n, tagout, soutput);
      IF soutput # NIL THEN RoffOut.Bytes(soutput.s^, soutput.len) END;
      IF tagout # NIL THEN RoffOut.Bytes(tagout.s^, tagout.len) END;
      IF measure THEN Tock END;
      RoffOut.Flush
    END
  END;
  RoffDiag.Exit(0)
END hunt.
