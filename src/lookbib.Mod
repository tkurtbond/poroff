MODULE lookbib;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* lookbib: the records of a bibliographic database holding the words
   of each line of standard input, found by hunt.

   Ported from heirloom-doctools' refer/lookbib.c, at 2e9b0c6, under
   its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "lookbib.c	1.6	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)lookbib.c	1.3 (gritter) 10/22/05

   What lookbib does, as the C's:
   - lookbib database: with any other number of arguments, a usage on
     standard error, and status 1. If neither database.ia nor database
     is there, perror's message and "Neither index file ... nor
     reference file ... found", and status 1.
   - On a terminal it asks "Instructions? ", and gives them for an
     answer beginning y.
   - Before each line of standard input it prompts "> " on standard
     error; a line of three bytes or fewer, its newline counted (and
     only up to a 0X), is passed over; any other is made lower case
     (ASCII letters) and given to a hunt of its own, reftools' hunt,
     run with the database as its argument, which writes the records
     found to standard output. At the end, "EOT" on standard error,
     and status 0.

   What poroff does differently (PLAN.md, Phase 13.2):
   - hunt is run with the database as its one argument, as it is,
     where the C has a shell read "REFDIR/hunt database", so a name
     with a blank or a shell's special character is taken as it is.
   - A line is read whole, where the C takes more than BUFSIZ bytes
     as several lines (#4b of Phase 13.1).
   - hunt that can't be run is "lookbib: ", hunt's path and the
     system's message, where the C's shell says it can't find hunt in
     its own words; lookbib goes on to the next line, as the C's does
     (chunk 2's #4b). *)

IMPORT S := RoffStrings, RoffInput, RoffDiag, RoffArgs, RoffData,
  UnixErrors, UnixFiles, UnixProcesses, UnixTerminals;

VAR
  db, hunt, line: S.String;
  info: UnixFiles.Info;
  err: UnixErrors.Error;
  in: RoffInput.Reader;
  len, n, i: LONGINT;

PROCEDURE Message(s-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String(s); RoffDiag.End
END Message;

PROCEDURE Instruct;
BEGIN
  Message(0AX);
  Message("Type keywords (such as author and date) after the > prompt."); Message(0AX);
  Message("References with those keywords are printed if they exist;"); Message(0AX);
  Message(09X); Message("if nothing matches you are given another prompt."); Message(0AX);
  Message("To quit lookbib, press CTRL-d after the > prompt."); Message(0AX);
  Message(0AX)
END Instruct;

(* line[0, n) given to a hunt of its own, as the C's popen and fputs,
   and waited for *)
PROCEDURE Hunt(VAR line: ARRAY OF CHAR; n: LONGINT);
  VAR cmd: UnixProcesses.Command; p: UnixProcesses.Process;
    err: UnixErrors.Error; pos, w: LONGINT;
BEGIN
  cmd := UnixProcesses.NewCommand(hunt^);
  UnixProcesses.Add(cmd, db^);
  UnixProcesses.SetInput(cmd, UnixProcesses.pipe);
  IF ~UnixProcesses.Start(cmd, p, err) THEN
    UnixErrors.SetSystem(err, err.code, hunt^);
    (* as the C's shell, which says so, and lookbib goes on (#4b) *)
    RoffDiag.Start; RoffDiag.String("lookbib: "); RoffDiag.String(err.text);
    RoffDiag.Ln; RoffDiag.End;
    RETURN
  END;
  pos := 0;
  (* a hunt that stops reading is left to end, as the C's pclose *)
  WHILE (pos < n) & UnixFiles.Write(p.in, line, pos, n - pos, w, err) & (w > 0) DO
    INC(pos, w)
  END;
  UnixProcesses.CloseInput(p);
  IF UnixProcesses.Wait(p, err) THEN END;
  UnixProcesses.Close(p)
END Hunt;

BEGIN
  IF RoffArgs.count # 2 THEN
    Message("Usage:  lookbib database"); Message(0AX);
    Message(09X); Message("finds citations specified on standard input"); Message(0AX);
    RoffDiag.Exit(1)
  END;
  db := RoffArgs.Get(1);
  line := S.Concat(db^, ".ia");
  IF ~UnixFiles.Status(line^, info, err) & ~UnixFiles.Status(db^, info, err) THEN
    UnixErrors.SetSystem(err, err.code, db^);	(* perror(argv[1]) *)
    RoffDiag.Start; RoffDiag.String(err.text); RoffDiag.Ln;
    RoffDiag.Char(09X); RoffDiag.String("Neither index file "); RoffDiag.String(db^);
    RoffDiag.String(".ia nor reference file "); RoffDiag.String(db^);
    RoffDiag.String(" found"); RoffDiag.Ln; RoffDiag.End;
    RoffDiag.Exit(1)
  END;
  hunt := S.Concat(RoffData.refDir^, "/hunt");
  in := RoffInput.OpenStdin("standard input");
  line := NIL;
  IF UnixTerminals.IsTerminal(0) THEN
    Message("Instructions? ");
    IF RoffInput.ReadLine(in, line, len) & (line[0] = "y") THEN Instruct END
  END;
  LOOP
    Message("> ");
    IF ~RoffInput.ReadLine(in, line, len) THEN EXIT END;
    n := 0;
    WHILE (n < len) & (line[n] # 0X) DO INC(n) END;
    IF n > 3 THEN
      FOR i := 0 TO n - 1 DO
        IF (line[i] >= "A") & (line[i] <= "Z") THEN
          line[i] := CHR(ORD(line[i]) - ORD("A") + ORD("a"))
        END
      END;
      Hunt(line^, n)
    END
  END;
  Message("EOT"); Message(0AX);
  RoffDiag.Exit(0)
END lookbib.
